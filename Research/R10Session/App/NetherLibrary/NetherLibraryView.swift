import SwiftUI
import UniformTypeIdentifiers
import UIKit
import ImageIO

@MainActor struct PLNetherLibraryView: View {
    @StateObject private var store = LibraryStore()
    var body: some View { LibraryRoot().environmentObject(store) }
}
private func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(uiColor: UIColor { t in let c = t.userInterfaceStyle == .dark ? dark : light; return UIColor(red:CGFloat((c>>16)&255)/255,green:CGFloat((c>>8)&255)/255,blue:CGFloat(c&255)/255,alpha:1) })
}
private let bg = adaptive(0xf8f7f3,0x181f1b), surface = adaptive(0xfffefa,0x242d27), ink = adaptive(0x24362d,0xecf0e9), muted = adaptive(0x758078,0xa1ada2), line = adaptive(0xe6e5de,0x38433a), accent = adaptive(0x245746,0xa5c9ad), soft = adaptive(0xe6eee8,0x31453a), gold = adaptive(0xab8753,0xd8b27a)
private func tr(_ lang:String,_ ru:String,_ vi:String)->String {lang == "vi" ? vi : ru}
private func symbol(_ k:NodeKind)->String { switch k {case .person:return "person.2";case .field:return "book";case .section:return "folder";case .problem:return "brain.head.profile";case .disorder:return "cross.case";case .technique:return "hand.raised";case .exercise:return "figure.mind.and.body";case .protocol_guide:return "list.clipboard";case .method:return "book.closed";case .instrument:return "checklist";default:return "doc.text"} }
private func kindLabel(_ k:NodeKind,_ lang:String)->String { let labels:[NodeKind:(String,String)] = [.field:("Область","Lĩnh vực"),.person:("Учёный","Nhà khoa học"),.section:("Раздел","Chuyên mục"),.article:("Статья","Bài viết"),.theory:("Теория","Lý thuyết"),.concept:("Понятие","Khái niệm"),.work:("Труд","Công trình"),.method:("Метод","Phương pháp"),.instrument:("Методика","Công cụ đo"),.research_direction:("Направление","Hướng nghiên cứu"),.problem:("Проблема","Vấn đề tâm lý"),.disorder:("Расстройство","Rối loạn"),.technique:("Техника","Kỹ thuật"),.exercise:("Упражнение","Bài tập"),.protocol_guide:("Руководство","Quy trình hỗ trợ")]; let v=labels[k] ?? (k.rawValue,k.rawValue); return tr(lang,v.0,v.1) }
private enum MainTab: String, CaseIterable {case general, fields, people, practice; var icon:String { switch self {case .general:return "magnifyingglass";case .fields:return "book";case .people:return "person.2";case .practice:return "heart.text.square"} }; var kind:NodeKind? { self == .fields ? .field : self == .people ? .person : nil }; func label(_ lang:String)->String { switch self {case .general:return tr(lang,"Поиск","Tra cứu");case .fields:return tr(lang,"Области","Lĩnh vực");case .people:return tr(lang,"Учёные","Nhà khoa học");case .practice:return tr(lang,"Практика","Thực hành")} } }
private enum PracticeCategory: String, CaseIterable {
    case problems, disorders, methods, exercises, assessment, counseling
    var kinds: Set<NodeKind> { switch self { case .problems:return [.problem];case .disorders:return [.disorder];case .methods:return [.method,.technique];case .exercises:return [.exercise];case .assessment:return [.instrument];case .counseling:return [.protocol_guide] } }
    var icon: String { switch self {case .problems:return "brain.head.profile";case .disorders:return "cross.case";case .methods:return "hand.raised";case .exercises:return "figure.mind.and.body";case .assessment:return "checklist";case .counseling:return "bubble.left.and.bubble.right"} }
    func title(_ lang:String)->String { switch self {case .problems:return tr(lang,"Психологические проблемы","Vấn đề tâm lý");case .disorders:return tr(lang,"Психические расстройства","Rối loạn tâm thần");case .methods:return tr(lang,"Методы и техники","Phương pháp & kỹ thuật");case .exercises:return tr(lang,"Упражнения","Bài tập");case .assessment:return tr(lang,"Психодиагностика","Đánh giá tâm lý");case .counseling:return tr(lang,"Консультирование","Tư vấn tâm lý")} }
}
private struct SearchBox: View {
    @Binding var query:String; let hint:String; var submit:()->Void = {}; var autoFocus = false
    @FocusState private var focused: Bool
    var body: some View { HStack(spacing:10){Image(systemName:"magnifyingglass").foregroundStyle(muted);TextField(hint,text:$query).focused($focused).submitLabel(.search).onSubmit(submit).autocorrectionDisabled();if !query.isEmpty {Button{query=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(muted)}.accessibilityLabel("Clear search")}}.font(.subheadline).padding(12).background(surface,in:RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).strokeBorder(line)).onAppear{if autoFocus {focused=true}} }
}
private struct IconButton: View {let icon:String;let label:String;var active=false;let action:()->Void; var body:some View{Button(action:action){Image(systemName:icon).font(.system(size:17)).frame(width:42,height:42).background(active ? soft:surface,in:RoundedRectangle(cornerRadius:12)).overlay(RoundedRectangle(cornerRadius:12).strokeBorder(line))}.foregroundStyle(accent).accessibilityLabel(label)} }
// Same persistent language preference as Settings; no navigation or data mutation.
private struct LanguageSwitch: View {
    @Binding var language: String
    var body: some View {
        HStack(spacing: 0) {
            segment("RU", value: "ru", spoken: "Русский")
            segment("VI", value: "vi", spoken: "Tiếng Việt")
        }
        .background(surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(line).allowsHitTesting(false))
        .fixedSize(horizontal: true, vertical: false)
    }
    private func segment(_ title: String, value: String, spoken: String) -> some View {
        Button { language = value } label: {
            Text(title)
                .font(.caption.weight(language == value ? .bold : .medium))
                .lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(language == value ? accent : muted)
                .frame(width: 44, height: 44)
                .background(language == value ? soft : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(spoken))
        .accessibilityAddTraits(language == value ? .isSelected : [])
    }
}
private struct EmptyViewMessage: View {let icon:String;let title:String;var detail:String="";var body:some View{VStack(spacing:10){Image(systemName:icon).font(.largeTitle).foregroundStyle(muted);Text(title).font(.headline);if !detail.isEmpty{Text(detail).font(.subheadline).foregroundStyle(muted)}}.multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.vertical,36)} }
private struct Heading: View {let text:String;var body:some View{Text(text).font(.system(.largeTitle,design:.serif)).foregroundStyle(ink).frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)} }
private struct NodePicture: View {
    let node: Node
    var height: CGFloat = 110
    @AppStorage("pl.netherlibrary.language") private var lang = "ru"
    private var initials: String {
        let words = node.title(lang).split(whereSeparator: { $0.isWhitespace })
        return [words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first }.map(String.init).joined().uppercased()
    }
    var body: some View {
        GeometryReader { geo in
            ZStack {
                soft
                if let picture = node.image, let d = picture.data,
                   let src = CGImageSourceCreateWithData(d as CFData, nil),
                   let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways:true, kCGImageSourceThumbnailMaxPixelSize:640, kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) {
                    Image(uiImage: UIImage(cgImage: cg)).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                        .accessibilityLabel(picture.credit)
                } else if node.type == .person && !initials.isEmpty {
                    Text(initials).font(.system(size: height * 0.30, weight: .light, design: .serif))
                        .foregroundStyle(accent).accessibilityHidden(true)
                } else {
                    Image(systemName: symbol(node.type)).font(.system(size: 36, weight: .light)).foregroundStyle(accent)
                }
            }
        }.frame(height: height).clipped()
    }
}
private struct NodeRow: View {let n:Node;let lang:String;var context:String="";var action:()->Void;var body:some View{Button(action:action){HStack(spacing:11){Image(systemName:symbol(n.type)).font(.system(size:16)).frame(width:37,height:37).background(soft,in:RoundedRectangle(cornerRadius:10)).foregroundStyle(accent);VStack(alignment:.leading,spacing:4){Text(n.title(lang)).font(.subheadline.weight(.semibold)).foregroundStyle(ink);Text(context.isEmpty ? (n.subtitle(lang).isEmpty ? kindLabel(n.type,lang) : n.subtitle(lang)):context).font(.caption).foregroundStyle(muted).lineLimit(2)};Spacer(minLength:4);Image(systemName:"chevron.right").font(.caption).foregroundStyle(muted)}.frame(maxWidth:.infinity,alignment:.leading).padding(12).background(surface,in:RoundedRectangle(cornerRadius:13)).overlay(RoundedRectangle(cornerRadius:13).strokeBorder(line))}.buttonStyle(.plain)} }
private struct NodeTile: View {
    let n: Node
    let lang: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                NodePicture(node: n, height: n.type == .person ? 132 : 105)
                VStack(alignment: .leading, spacing: 5) {
                    Text(n.title(lang))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ink)
                        .lineLimit(2, reservesSpace: true)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    Text(n.subtitle(lang).isEmpty ? " " : n.subtitle(lang))
                        .font(.caption)
                        .foregroundStyle(muted)
                        .lineLimit(2, reservesSpace: true)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    Text(n.years ?? " ")
                        .font(.caption2)
                        .foregroundStyle(muted)
                        .lineLimit(1, reservesSpace: true)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(line))
        .accessibilityLabel(Text([n.title(lang), n.subtitle(lang), n.years ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")))
    }
}
struct LibraryRoot: View {
    @EnvironmentObject private var store:LibraryStore
    @AppStorage("pl.netherlibrary.language") private var lang="ru"
    @State private var practiceCategory:PracticeCategory?; @State private var tab:MainTab = .general; @State private var paths:[MainTab:[String]] = [:]; @State private var queries:[MainTab:String] = [:]; @State private var settings=false; @State private var error:String?
    private var path:[String]{paths[tab,default:[]]}
    private var query:Binding<String>{Binding(get:{queries[tab,default:""]},set:{queries[tab]=$0})}
    private func open(_ n:Node){paths[tab,default:[]].append(n.id)}
    private func record(){do{try store.updateUser{$0.record(query.wrappedValue)}}catch{self.error=error.localizedDescription}}
    private func breadcrumb(_ n:Node)->String{let titles=n.parentIds.compactMap{store.snapshot.nodes[$0]?.title(lang)};return titles.joined(separator:" › ")}
    var body:some View{VStack(spacing:0){if let id=path.last,let n=store.snapshot.nodes[id]{DetailPage(node:n,crumb:path.dropLast().compactMap{store.snapshot.nodes[$0]?.title(lang)}.joined(separator:" › "),back:{_ = paths[tab]?.popLast()},settings:{settings=true},open:open,global:{q in paths[.general]=[];queries[.general]=q;tab = .general}).id(id)}else{rootPage};Divider().overlay(line);HStack(spacing:0){ForEach(MainTab.allCases,id:\.self){t in Button{if tab==t{paths[t]=[];if t == .practice {practiceCategory=nil;queries[t]=""}}else{tab=t}}label:{VStack(spacing:4){Image(systemName:t.icon).font(.system(size:20)).frame(width:48,height:30).background(tab==t ? soft:Color.clear,in:RoundedRectangle(cornerRadius:12));Text(t.label(lang)).font(.caption2.weight(tab==t ? .semibold:.regular))}.foregroundStyle(tab==t ? accent:muted).frame(maxWidth:.infinity).padding(.vertical,7)}.accessibilityAddTraits(tab==t ? .isSelected:[])}}.background(surface)}.background(bg).foregroundStyle(ink).sheet(isPresented:$settings){SettingsPage()}.alert(tr(lang,"Ошибка","Lỗi"),isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("OK"){error=nil}}message:{Text(error ?? "")}.onChange(of:store.snapshot){_ in for t in MainTab.allCases {if paths[t,default:[]].contains(where:{store.snapshot.nodes[$0]==nil}){paths[t]=[]}}} }
    private var rootPage:some View{VStack(spacing:0){VStack(alignment:.leading,spacing:10){HStack(spacing:8){Text("NETHERLIBRARY").font(.caption.weight(.bold)).tracking(2).foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.6);Spacer(minLength:0);LanguageSwitch(language:$lang);IconButton(icon:"gearshape",label:tr(lang,"Настройки","Cài đặt")){settings=true}};Heading(text:tab == .general ? tr(lang,"Библиотека","Thư viện") : tab.label(lang));SearchBox(query:query,hint:tab == .practice ? tr(lang,"Проблемы, методы, упражнения…","Vấn đề, phương pháp, bài tập…") : tr(lang,"Поиск…","Tra cứu…"),submit:{if tab == .general{record()}})}.padding(.horizontal,20).padding(.bottom,12);ScrollView{VStack(alignment:.leading,spacing:10){if let blocked=store.blocked{EmptyViewMessage(icon:"exclamationmark.triangle",title:tr(lang,"Библиотека недоступна","Kho dữ liệu không đọc được"),detail:blocked)}else if tab == .practice { practiceContent }else if tab == .general && query.wrappedValue.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{HStack{Text(tr(lang,"История поиска","Lịch sử tra cứu")).font(.headline);Spacer();if !store.user.history.isEmpty{Button(tr(lang,"Очистить","Xóa")){do{try store.updateUser{$0.history=[]}}catch{self.error=error.localizedDescription}}.font(.caption).foregroundStyle(accent)}};if store.user.history.isEmpty{EmptyViewMessage(icon:"clock",title:tr(lang,"История пуста","Chưa có lịch sử"))};ForEach(store.user.history,id:\.self){h in Button{query.wrappedValue=h;record()}label:{HStack{Image(systemName:"clock.arrow.circlepath").foregroundStyle(muted);Text(h);Spacer();Image(systemName:"arrow.up.left").foregroundStyle(muted)}.padding(12).background(surface,in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)}}else{let results=store.index.search(query.wrappedValue,type:tab.kind,language:lang,limit:tab != .general && query.wrappedValue.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? Int.max : 200);if results.isEmpty{EmptyViewMessage(icon:tab.icon,title:tr(lang,"Ничего не найдено","Không có kết quả"),detail:store.snapshot.nodes.isEmpty ? tr(lang,"Импортируйте пакет знаний в настройках.","Nhập gói kiến thức trong Cài đặt."):"")}else if tab != .general && query.wrappedValue.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{LazyVGrid(columns:[GridItem(.adaptive(minimum:145),spacing:11,alignment:.top)],spacing:11){ForEach(results){n in NodeTile(n:n,lang:lang){open(n)}}}}else{Text(tr(lang,"Результаты","Kết quả")+" · \(results.count)").font(.caption).foregroundStyle(muted);ForEach(results){n in NodeRow(n:n,lang:lang,context:breadcrumb(n)){if tab == .general{record()};open(n)}}}}}.padding(.horizontal,20).padding(.bottom,20)}.scrollDismissesKeyboard(.interactively)} }
    private var practiceContent: some View {
        let q = query.wrappedValue.trimmingCharacters(in:.whitespacesAndNewlines)
        return VStack(alignment:.leading,spacing:12) {
            if let category=practiceCategory {
                Button { practiceCategory=nil;query.wrappedValue="" } label: { Label(tr(lang,"Все категории","Tất cả nhóm"),systemImage:"chevron.left") }.font(.subheadline).foregroundStyle(accent)
                Text(category.title(lang)).font(.headline)
            }
            if practiceCategory == nil && q.isEmpty {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:145),spacing:11)],spacing:11) {
                    ForEach(PracticeCategory.allCases,id:\.self) { category in
                        Button { practiceCategory=category } label: {
                            VStack(alignment:.leading,spacing:8) {
                                Image(systemName:category.icon).font(.system(size:25)).foregroundStyle(accent)
                                Text(category.title(lang)).font(.subheadline.weight(.semibold)).foregroundStyle(ink).fixedSize(horizontal:false,vertical:true)
                                Text("\(store.index.practiceIDs(kinds:category.kinds,includeDescendants:false).count) " + tr(lang,"материалов","mục")).font(.caption).foregroundStyle(muted)
                            }.frame(maxWidth:.infinity,minHeight:105,alignment:.topLeading).padding(12).background(surface,in:RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).strokeBorder(line))
                        }.buttonStyle(.plain)
                    }
                }
            } else {
                let ids=store.index.practiceIDs(kinds:practiceCategory?.kinds,includeDescendants:!q.isEmpty)
                let results=store.index.search(q,language:lang,limit:q.isEmpty ? Int.max:200,allowedIDs:ids)
                if results.isEmpty { EmptyViewMessage(icon:"heart.text.square",title:tr(lang,"Нет материалов","Chưa có nội dung"),detail:tr(lang,"Импортируйте проверенные материалы в настройках.","Nhập kiến thức đã kiểm chứng trong Cài đặt.")) }
                ForEach(results) { n in NodeRow(n:n,lang:lang,context:breadcrumb(n)){open(n)} }
            }
            Text(tr(lang,"Справочник для специалиста. Не заменяет оценку состояния, клиническую диагностику или экстренную помощь.","Tài liệu tham khảo chuyên môn, không thay thế đánh giá, chẩn đoán lâm sàng hoặc hỗ trợ khẩn cấp.")).font(.caption).foregroundStyle(muted).padding(.vertical,8)
        }
    }

}
// Presentation only: keep stored citation fields and URLs untouched.
private struct ReferencePresentation {
    let locator: String
    let links: [URL]

    init(_ source: Source) {
        var urls: [URL] = []
        func webURL(_ value: String) -> URL? {
            guard let url = URL(string: value),
                  let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  let host = url.host, !host.isEmpty else { return nil }
            return url
        }
        if let value = source.url, let url = webURL(value) { urls.append(url) }
        let original = source.locator ?? ""
        var formatted = original
        // Replace embedded web addresses with numbered links, preserving surrounding locator text.
        if let regex = try? NSRegularExpression(pattern: #"https?://[^\s<>"«»]+"#, options: .caseInsensitive) {
            var replacements: [(NSRange, String)] = []
            for match in regex.matches(in: original, range: NSRange(original.startIndex..., in: original)) {
                guard let range = Range(match.range, in: original) else { continue }
                let raw = String(original[range])
                // Strip sentence punctuation, not characters inside the address.
                var address = raw
                while let last = address.last, ".,;".contains(last) { address.removeLast() }
                guard let url = webURL(address) else { continue }
                if !urls.contains(url) { urls.append(url) }
                guard let index = urls.firstIndex(of: url) else { continue }
                replacements.append((match.range, "[↗\(index + 1)]" + String(raw.dropFirst(address.count))))
            }
            let mutable = NSMutableString(string: original)
            for (range, value) in replacements.reversed() { mutable.replaceCharacters(in: range, with: value) }
            formatted = mutable as String
        }
        locator = formatted
        links = urls
    }
}

private struct ReferenceCard: View {
    let source: Source
    let number: Int
    let lang: String

    var body: some View {
        let presentation = ReferencePresentation(source)
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("[\(number)]").font(.caption.weight(.semibold)).foregroundStyle(accent)
                Text(source.author).font(.subheadline.weight(.semibold)).foregroundStyle(ink)
                Spacer(minLength: 0)
            }
            Text(source.title).font(.subheadline).foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
            if let year = source.year, !year.isEmpty {
                Text(year).font(.caption).foregroundStyle(muted)
            }
            if !presentation.locator.isEmpty {
                Text(presentation.locator).font(.caption).foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let doi = source.doi, !doi.isEmpty {
                Text("DOI: \(doi)").font(.caption2).foregroundStyle(muted)
                    .textSelection(.enabled)
            }
            ForEach(presentation.links.indices, id: \.self) { i in
                Link(destination: presentation.links[i]) {
                    Label(tr(lang, "Открыть источник", "Mở nguồn") + (presentation.links.count > 1 || presentation.locator.contains("[↗") ? " [↗\(i + 1)]" : "") + " (online)", systemImage: "arrow.up.right.square")
                        .font(.caption.weight(.medium)).frame(minHeight: 44, alignment: .leading)
                }.foregroundStyle(accent)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(surface, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(line))
    }
}

private struct DetailPage: View {
    @EnvironmentObject private var store:LibraryStore;@AppStorage("pl.netherlibrary.language") private var lang="ru"
    let node:Node;let crumb:String;let back:()->Void;let settings:()->Void;let open:(Node)->Void;let global:(String)->Void
    @State private var q="";@State private var drawer=false;@State private var error:String?;@State private var noteSheet=false;@State private var note="";@State private var hitIndex=0
    private var blocks:[ContentBlock]{node.blocks}
    private var hits:[Int]{q.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? [] : blocks.indices.filter{localized(blocks[$0].text,lang).range(of:q,options:[.caseInsensitive,.diacriticInsensitive]) != nil}}
    private var hint:String{node.type.isContainer ? tr(lang,"Поиск в разделе…","Tìm trong mục…"):tr(lang,"Найти в статье…","Tìm trong bài…")}
    private func nextHit(_ proxy: ScrollViewProxy) {
        guard !hits.isEmpty else { return }
        let i = hits[hitIndex % hits.count]
        hitIndex = (hitIndex + 1) % hits.count
        withAnimation { proxy.scrollTo(i, anchor: .center) }
    }
    private func hitControls(_ proxy: ScrollViewProxy) -> some View {
        HStack {
            Text("\(hits.count) " + tr(lang, "фрагм.", "đoạn")).foregroundStyle(muted)
            Spacer()
            Button { nextHit(proxy) } label: {
                Label(tr(lang, "Далее", "Kết quả tiếp"), systemImage: "chevron.down")
            }.disabled(hits.isEmpty)
        }.font(.caption).foregroundStyle(accent)
    }
    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button(action: back) {
                        ViewThatFits(in: .horizontal) {
                            Label(tr(lang, "Назад", "Quay lại"), systemImage: "chevron.left")
                                .fixedSize(horizontal: true, vertical: false)
                            Image(systemName: "chevron.left")
                        }
                        .font(.subheadline)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(accent)
                        .accessibilityLabel(tr(lang, "Назад", "Quay lại"))
                    // Always available, even when SwiftUI scroll preferences fail or content is short.
                    IconButton(icon: "magnifyingglass", label: hint, active: drawer || !q.isEmpty) { drawer.toggle() }
                    LanguageSwitch(language: $lang)
                    IconButton(icon: "gearshape", label: tr(lang, "Настройки", "Cài đặt"), action: settings)
                }.padding(.horizontal, 20).padding(.vertical, 6)
                if drawer {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            SearchBox(query: $q, hint: hint, autoFocus: true)
                            IconButton(icon: "xmark", label: tr(lang, "Закрыть поиск", "Đóng tìm kiếm")) { drawer = false }
                        }
                        if !node.type.isContainer { hitControls(proxy) }
                    }.padding(.horizontal, 20).padding(.bottom, 10)
                    Divider().overlay(line)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 13) {
                        if !crumb.isEmpty { Text(crumb).font(.caption2).foregroundStyle(muted) }
                        Heading(text: node.title(lang))
                        if !node.subtitle(lang).isEmpty { Text(node.subtitle(lang)).font(.subheadline).foregroundStyle(muted) }
                        SearchBox(query: $q, hint: hint).disabled(drawer)
                        if node.type.isContainer {
                            containerContent
                        } else {
                            if !q.isEmpty && !drawer { hitControls(proxy) }
                            articleContent
                        }
                        if !node.type.isContainer || q.isEmpty {
                            references
                            related
                            HStack {
                                Button {
                                    do { try store.updateUser { if $0.bookmarks.contains(node.id) { $0.bookmarks.remove(node.id) } else { $0.bookmarks.insert(node.id) } } }
                                    catch { self.error = error.localizedDescription }
                                } label: {
                                    Label(tr(lang, "Закладка", "Đánh dấu"), systemImage: store.user.bookmarks.contains(node.id) ? "bookmark.fill" : "bookmark")
                                }
                                Spacer()
                                Button { note = store.user.notes[node.id, default: ""]; noteSheet = true } label: {
                                    Label(tr(lang, "Заметка", "Ghi chú"), systemImage: "square.and.pencil")
                                }
                            }.font(.caption).foregroundStyle(accent).padding(.vertical, 12)
                        }
                    }.padding(.horizontal, 20).padding(.bottom, 24)
                }.scrollDismissesKeyboard(.interactively)
            }
        }.onChange(of: q) { _ in hitIndex = 0 }
        .onChange(of: lang) { _ in hitIndex = 0 }
        .sheet(isPresented: $noteSheet) {
            NavigationStack {
                TextEditor(text: $note).padding().navigationTitle(tr(lang, "Заметка", "Ghi chú"))
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button(tr(lang, "Отмена", "Hủy")) { noteSheet = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button(tr(lang, "Сохранить", "Lưu")) {
                                do { try store.updateUser { $0.notes[node.id] = note }; noteSheet = false }
                                catch { self.error = error.localizedDescription }
                            }
                        }
                    }
            }
        }.alert(tr(lang, "Ошибка", "Lỗi"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }
    @ViewBuilder private var pictureCredit: some View {
        if let picture = node.image {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr(lang, "Изображение", "Ảnh") + ": " + picture.credit + " · " + picture.license)
                    .font(.caption2).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
                if let raw = picture.sourceURL, let url = URL(string: raw), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                    Link(destination: url) {
                        Label(tr(lang, "Источник изображения", "Nguồn ảnh"), systemImage: "arrow.up.right.square")
                            .font(.caption2).foregroundStyle(accent)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var containerContent:some View{VStack(alignment:.leading,spacing:12){if q.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{if node.type != .section{HStack(alignment:.top){NodePicture(node:node,height:95).frame(width:88).clipShape(RoundedRectangle(cornerRadius:11));VStack(alignment:.leading,spacing:6){if let y=node.years{Text(y).font(.caption.weight(.semibold))};Text(localized(node.summary,lang)).font(.subheadline).foregroundStyle(muted)}}.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(surface,in:RoundedRectangle(cornerRadius:15));pictureCredit}else if !node.summary.isEmpty{Text(localized(node.summary,lang)).font(.subheadline).foregroundStyle(muted)};articleContent};if node.type.requiresV2 && !q.isEmpty && store.index.search(q,scope:node.id,language:lang,includeScope:true).contains(where:{$0.id==node.id}) { articleContent; references };let entries=q.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? store.index.children(node.id,language:lang):store.index.search(q,scope:node.id,language:lang);Text(q.isEmpty ? tr(lang,"Содержание","Nội dung"):tr(lang,"Результаты","Kết quả")+" · \(entries.count)").font(.headline);ForEach(entries){n in NodeRow(n:n,lang:lang,context:n.parentIds.compactMap{store.snapshot.nodes[$0]?.title(lang)}.joined(separator:" › ")){open(n)}};if entries.isEmpty{EmptyViewMessage(icon:"magnifyingglass",title:tr(lang,"Ничего не найдено","Không có kết quả"));if !q.isEmpty{Button(tr(lang,"Искать во всей библиотеке","Tìm trong toàn bộ thư viện")){global(q)}.font(.subheadline).foregroundStyle(accent)}}} }
    private func highlighted(_ string:String)->Text{guard !q.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return Text(string)};var result=Text("");var tail=string[...];while let r=tail.range(of:q,options:[.caseInsensitive,.diacriticInsensitive]),!r.isEmpty{result=result+Text(String(tail[..<r.lowerBound]))+Text(String(tail[r])).bold().foregroundColor(gold);tail=tail[r.upperBound...]};return result+Text(String(tail))}
    private var referenceIDs: [String] {
        Set(node.sourceRefs + node.blocks.flatMap(\.sourceRefs) + node.relations.flatMap(\.sourceRefs))
            .filter { store.snapshot.sources[$0] != nil }.sorted()
    }
    private func referenceLabels(_ ids: [String]) -> String {
        let wanted = Set(ids)
        return referenceIDs.enumerated().compactMap { wanted.contains($0.element) ? "[\($0.offset + 1)]" : nil }.joined(separator: " ")
    }
    private var articleContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !node.type.isContainer && !node.summary.isEmpty {
                Text(localized(node.summary, lang)).font(.subheadline).foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(blocks.indices, id: \.self) { i in
                let b = blocks[i]
                let boxed = b.kind == .callout || b.kind == .quote
                let refs = referenceLabels(b.sourceRefs)
                VStack(alignment: .leading, spacing: 6) {
                    highlighted(localized(b.text, lang))
                        .font(b.kind == .heading ? .system(.title2, design: .serif) : .system(.body, design: .serif))
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(boxed ? 12 : 0)
                        .background(boxed ? soft : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                    if b.claim == .proposal || b.claim == .interpretation || !refs.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            if b.claim == .proposal || b.claim == .interpretation {
                                Text(b.claim == .proposal ? tr(lang, "Гипотеза / предложение", "Giả thuyết / đề xuất") : tr(lang, "Интерпретация", "Diễn giải"))
                                    .font(.caption2).foregroundStyle(gold)
                            }
                            if !refs.isEmpty {
                                Text(tr(lang, "Источники", "Nguồn") + " " + refs)
                                    .font(.caption2).foregroundStyle(muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }.id(i)
            }
        }
    }
    private var references: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !referenceIDs.isEmpty {
                Text(tr(lang, "Источники", "Nguồn tham khảo")).font(.headline).padding(.bottom, 2)
                ForEach(Array(referenceIDs.enumerated()), id: \.element) { index, id in
                    if let source = store.snapshot.sources[id] {
                        ReferenceCard(source: source, number: index + 1, lang: lang)
                    }
                }
            }
        }.padding(.top, referenceIDs.isEmpty ? 0 : 6)
    }
    private var related: some View {
        let ids = store.index.relatedIDs(for: node)
        return VStack(alignment: .leading, spacing: 8) {
            if !ids.isEmpty {
                Text(tr(lang, "Связанные материалы", "Nội dung liên quan")).font(.headline).padding(.bottom, 2)
                ForEach(ids.sorted(), id: \.self) { id in
                    if let n = store.snapshot.nodes[id] { NodeRow(n: n, lang: lang) { open(n) } }
                }
            }
        }.padding(.top, ids.isEmpty ? 0 : 6)
    }
}

private struct JSONFile: FileDocument {
    static var readableContentTypes:[UTType]{[.json]}; var data:Data
    init(_ data:Data){self.data=data}
    init(configuration:ReadConfiguration)throws{guard let bytes=configuration.file.regularFileContents else{throw LibraryError("Empty file")};data=bytes}
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{FileWrapper(regularFileWithContents:data)}
}
private struct SettingsPage:View {
    @EnvironmentObject private var store:LibraryStore;@Environment(\.dismiss) private var dismiss
    @AppStorage("pl.netherlibrary.language") private var lang="ru";@AppStorage("pl.netherlibrary.theme") private var theme="system"
    @State private var importing=false;@State private var restoring=false;@State private var exporting=false;@State private var document:JSONFile?;@State private var prepared:PreparedImport?;@State private var expected=LibrarySnapshot();@State private var restoreCandidate:Backup?;@State private var message:String?;@State private var confirmImport=false;@State private var confirmRestore=false
    var body:some View{NavigationStack{Form{Section(tr(lang,"Интерфейс","Giao diện")){Picker(tr(lang,"Язык","Ngôn ngữ"),selection:$lang){Text("Русский").tag("ru");Text("Tiếng Việt").tag("vi")};Picker(tr(lang,"Тема","Giao diện"),selection:$theme){Text(tr(lang,"Системная","Hệ thống")).tag("system");Text(tr(lang,"Светлая","Sáng")).tag("light");Text(tr(lang,"Тёмная","Tối")).tag("dark")}};Section(tr(lang,"Библиотека","Kho kiến thức")){LabeledContent(tr(lang,"Материалы","Mục kiến thức"),value:"\(store.snapshot.nodes.count)");LabeledContent(tr(lang,"Источники","Nguồn"),value:"\(store.snapshot.sources.count)");Button{restoring=false;importing=true}label:{Label(tr(lang,"Импорт пакета JSON","Nhập gói JSON"),systemImage:"square.and.arrow.down")}.disabled(store.blocked != nil);Button{do{document=JSONFile(try store.export());exporting=true}catch{message=error.localizedDescription}}label:{Label(tr(lang,"Экспорт резервной копии","Xuất bản sao lưu"),systemImage:"square.and.arrow.up")}.disabled(store.blocked != nil);Button{restoring=true;importing=true}label:{Label(tr(lang,"Восстановить из файла","Khôi phục từ file"),systemImage:"arrow.counterclockwise")};Button{do{restoreCandidate=try store.readPrevious();confirmRestore=true}catch{message=error.localizedDescription}}label:{Label(tr(lang,"Предыдущая локальная копия","Bản sao cục bộ trước"),systemImage:"clock.arrow.circlepath")};if let blocked=store.blocked{Text(blocked).foregroundStyle(.red)}};Section(tr(lang,"О приложении","Về ứng dụng")){Text("NetherLibrary 0.2.3 · Schema 1–2");Text(tr(lang,"Автономно. Импорт не требует новой IPA. Источники проверяются вне приложения.","Offline. Nhập dữ liệu không cần IPA mới. Nguồn học thuật được kiểm chứng bên ngoài app.")).font(.footnote).foregroundStyle(.secondary)}}.navigationTitle(tr(lang,"Настройки","Cài đặt")).toolbar{ToolbarItem(placement:.confirmationAction){Button(tr(lang,"Готово","Xong")){dismiss()}}}.fileImporter(isPresented:$importing,allowedContentTypes:[.json]){result in do{let url=try result.get();let data=try LibraryStore.read(url,limit:restoring ? LibraryEngine.snapshotLimit:LibraryEngine.packageLimit);if restoring{restoreCandidate=try LibraryEngine.decodeBackup(data);confirmRestore=true}else{expected=store.snapshot;prepared=try store.prepare(data);confirmImport=true}}catch{message=error.localizedDescription}}.fileExporter(isPresented:$exporting,document:document,contentType:.json,defaultFilename:"NetherLibrary-backup"){result in if case .failure(let e)=result{message=e.localizedDescription}}.confirmationDialog(tr(lang,"Импорт пакета","Xác nhận nhập gói"),isPresented:$confirmImport,titleVisibility:.visible){Button(tr(lang,"Импортировать","Nhập dữ liệu")){if let p=prepared{do{try store.commit(p,expected:expected);message=tr(lang,"Импорт завершён","Đã nhập dữ liệu")}catch{message=error.localizedDescription}};prepared=nil};Button(tr(lang,"Отмена","Hủy"),role:.cancel){prepared=nil}}message:{if let r=prepared?.report{Text(tr(lang,"Материалы: новые / обновлены / без изменений / устаревшие","Mục: mới / sửa / không đổi / cũ hơn")+": \(r.added) / \(r.updated) / \(r.unchanged) / \(r.stale)\n"+tr(lang,"Источники: новые / обновлены / без изменений / устаревшие","Nguồn: mới / sửa / không đổi / cũ hơn")+": \(r.sourcesAdded) / \(r.sourcesUpdated) / \(r.sourcesUnchanged) / \(r.sourcesStale)")}}.confirmationDialog(tr(lang,"Заменить библиотеку?","Thay thế toàn bộ thư viện?"),isPresented:$confirmRestore,titleVisibility:.visible){Button(tr(lang,"Восстановить","Khôi phục"),role:.destructive){if let b=restoreCandidate{do{try store.restore(b);message=tr(lang,"Восстановлено","Đã khôi phục")}catch{message=error.localizedDescription}};restoreCandidate=nil};Button(tr(lang,"Отмена","Hủy"),role:.cancel){restoreCandidate=nil}}message:{Text(tr(lang,"Заменяет материалы, историю, закладки и заметки. Предыдущий файл сохраняется локально. Экспортируйте текущую копию заранее.","Thay thế kiến thức, lịch sử, đánh dấu và ghi chú. File trước được giữ cục bộ. Nên xuất backup hiện tại trước."))}.alert(tr(lang,"Сообщение","Thông báo"),isPresented:Binding(get:{message != nil},set:{if !$0{message=nil}})){Button("OK"){message=nil}}message:{Text(message ?? "")}} }
}
