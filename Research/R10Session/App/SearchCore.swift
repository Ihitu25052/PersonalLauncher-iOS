import Foundation

struct Question: Codable, Identifiable, Equatable {
    let id: Int
    let question: String
    let answer: String

    var body: String {
        question.replacingOccurrences(of: "^\\s*\\d+\\.\\s*", with: "", options: .regularExpression)
    }
    var heading: String {
        let lines = body.components(separatedBy: .newlines)
        let stem = lines.prefix { line in
            line.range(of: "^\\s*[A-HАВСЕНКМОРТХ][).]\\s*", options: .regularExpression) == nil
        }.joined(separator: "\n")
        return stem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? body : stem
    }
    // Raw answer is always displayed. Decode letter codes only when every option is unambiguous.
    var decodedOptions: [String] {
        let code = SearchEngine.canonicalLetters(answer.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !code.isEmpty, code.count <= 8, code.allSatisfy({ "ABCDEFGH".contains($0) }) else { return [] }
        let pattern = try! NSRegularExpression(pattern: "(?m)^\\s*([A-HАВСЕН])(?:[).])\\s*([^\\n]+)")
        let ns = body as NSString
        let matches = pattern.matches(in: body, range: NSRange(location: 0, length: ns.length))
        var options: [String: String] = [:]
        for (i, m) in matches.enumerated() {
            let key = SearchEngine.canonicalLetters(ns.substring(with: m.range(at: 1)))
            if options[key] != nil { return [] }
            let end = i+1 < matches.count ? matches[i+1].range.location : ns.length
            let start = m.range.location
            let full = ns.substring(with: NSRange(location: start, length: end-start)).trimmingCharacters(in: .whitespacesAndNewlines)
            options[key] = full
        }
        guard code.allSatisfy({ options[String($0)] != nil }) else { return [] }
        return code.compactMap { options[String($0)] }
    }
}

struct SearchEngine {
    struct Entry {
        let question: Question
        let stem: String
        let body: String
        let answer: String
        let stemWords: Set<String>
        let bodyWords: Set<String>
        let answerWords: Set<String>
    }
    let questions: [Question]
    private let entries: [Entry]
    private static let stop: Set<String> = ["в", "на", "и", "а", "о", "об", "по", "к", "с", "со", "из", "для", "от", "до", "у", "что", "это", "как", "какой", "какая", "какие", "какое", "который", "которые", "является", "выберите", "выберете", "выберте", "правильный", "ответ", "вариант", "варианты", "ответа"]
    init(_ questions: [Question]) {
        self.questions = questions
        self.entries = questions.map { q in
            let s = Self.normalize(q.heading), b = Self.normalize(q.body), a = Self.normalize(q.answer)
            return Entry(question:q, stem:s, body:b, answer:a, stemWords:Set(s.split(separator:" ").map(String.init)), bodyWords:Set(b.split(separator:" ").map(String.init)), answerWords:Set(a.split(separator:" ").map(String.init)))
        }
    }
    static func canonicalLetters(_ s: String) -> String {
        let mapping: [Character: Character] = ["А":"A","В":"B","С":"C","Е":"E","Н":"H"]
        return String(s.uppercased().map { mapping[$0] ?? $0 })
    }
    static func normalize(_ s: String) -> String {
        let lowered = s.lowercased().replacingOccurrences(of:"ё",with:"е")
        return lowered.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator:" ")
    }
    static func root(_ s: String) -> String {
        // Conservative suffix matching for Russian inflections, not a linguistic dictionary.
        let endings = ["иями","ями","ами","остью","ениями","ениями","ение","ению","ений","ого","ему","ому","ыми","ими","ыми","ая","яя","ое","ее","ые","ие","ый","ий","ой","ую","юю","ах","ях","ов","ев","ам","ям","ом","ем","ой","ей","ую","ю","а","я","ы","и","е","у","о","ь"]
        for e in endings where s.hasSuffix(e) && s.count-e.count >= 4 { return String(s.dropLast(e.count)) }
        return s
    }
    private static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        var prev = Array(0...y.count)
        for (i,c) in x.enumerated() {
            var row = [i+1]
            for (j,d) in y.enumerated() { row.append(min(row[j]+1,prev[j+1]+1,prev[j]+(c == d ? 0 : 1))) }
            prev = row
        }
        return prev[y.count]
    }
    private static func quality(_ token: String, _ words: Set<String>, fuzzy: Bool) -> Double {
        if words.contains(token) { return 1 }
        guard token.count >= 3 else { return 0 }
        if words.contains(where: { $0.hasPrefix(token) }) { return 0.86 }
        let r = root(token)
        if r.count >= 4 && words.contains(where: { root($0) == r }) { return 0.79 }
        if fuzzy && token.count >= 5 {
            let maxDistance = token.count >= 9 ? 2 : 1
            if words.contains(where: { abs($0.count-token.count) <= maxDistance && distance(token,$0) <= maxDistance }) { return 0.57 }
        }
        return 0
    }
    func search(_ raw: String, fuzzy: Bool = true, limit: Int = 120) -> [Question] {
        let q = Self.normalize(raw)
        if q.isEmpty { return questions }
        if let n = Int(q), q.allSatisfy(\.isNumber) { return questions.filter { $0.id == n } }
        let all = q.split(separator:" ").map(String.init)
        let filtered = all.filter { !Self.stop.contains($0) }
        let tokens = Array(Set(filtered.isEmpty ? all : filtered)).sorted()
        // First score lexical matches. Only use edit distance if no strong match exists or query is short.
        func rank(_ allowFuzzy: Bool) -> [(Question, Double)] {
            var found: [(Question, Double)] = []
            for e in entries {
                var matched = 0, strong = 0
                var score = 0.0
                for t in tokens {
                    let s = Self.quality(t,e.stemWords,fuzzy:allowFuzzy)
                    let b = Self.quality(t,e.bodyWords,fuzzy:allowFuzzy)
                    let a = Self.quality(t,e.answerWords,fuzzy:allowFuzzy)
                    let v = max(s*1.0,b*0.72,a*0.68)
                    if v > 0 { matched += 1; score += v; if max(s,b,a) >= 0.79 { strong += 1 } }
                }
                let coverage = Double(matched)/Double(tokens.count)
                guard matched > 0, coverage >= (tokens.count <= 3 ? 1.0 : 0.60) else { continue }
                if tokens.contains("не") && !e.bodyWords.contains("не") && !e.answerWords.contains("не") { score -= 2 }
                if tokens.contains("исключите") && !e.bodyWords.contains("исключите") { score -= 2 }
                var total = score/Double(tokens.count)*100 + coverage*35 + Double(strong)/Double(tokens.count)*12
                if e.stem == q || e.body == q { total += 220 }
                else if e.stem.contains(q) { total += 100 }
                else if e.body.contains(q) { total += 70 }
                else if e.answer.contains(q) { total += 45 }
                found.append((e.question,total))
            }
            return found.sorted { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 > $1.1 }
        }
        let exact = rank(false)
        let result = fuzzy && (exact.isEmpty || (tokens.count > 1 && exact.first!.1 < 125)) ? rank(true) : exact
        return result.prefix(limit).map(\.0)
    }
}
