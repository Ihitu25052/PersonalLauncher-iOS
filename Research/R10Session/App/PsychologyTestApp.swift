import SwiftUI
import UIKit
import Translation
import AVFoundation


private struct AppLanguage: Identifiable, Hashable {
    let id: String
    let name: String
    var locale: Locale.Language? { id == "auto" ? nil : Locale.Language(identifier: id) }
    static let automatic = AppLanguage(id: "auto", name: "Detect language")
    static let russian = AppLanguage(id: "ru", name: "Russian")
    static let vietnamese = AppLanguage(id: "vi", name: "Vietnamese")
    static let all = [russian, vietnamese, .init(id: "en", name: "English"), .init(id: "zh-Hans", name: "Chinese (Simplified)"), .init(id: "zh-Hant", name: "Chinese (Traditional)"), .init(id: "fr", name: "French"), .init(id: "de", name: "German"), .init(id: "es", name: "Spanish"), .init(id: "it", name: "Italian"), .init(id: "ja", name: "Japanese"), .init(id: "ko", name: "Korean"), .init(id: "ar", name: "Arabic"), .init(id: "nl", name: "Dutch"), .init(id: "pl", name: "Polish"), .init(id: "pt-BR", name: "Portuguese"), .init(id: "th", name: "Thai"), .init(id: "tr", name: "Turkish"), .init(id: "id", name: "Indonesian"), .init(id: "uk", name: "Ukrainian"), .init(id: "hi", name: "Hindi")]
}

private struct SearchRequest: Equatable {
    let text: String
    let ready: Bool
    let generation: UUID
    let study: Bool
}
private struct TranslateRequest {
    let id = UUID()
    let text: String
    let source: AppLanguage
    let target: AppLanguage
}

struct ContentView: View {
    @Environment(\.plSessionVisible) private var plVisible
    @State private var engine: SearchEngine?
    @State private var library: QuestionLibrary?
    @State private var defaultLibrary: QuestionLibrary?
    @State private var selectedPack: UUID?
    @State private var generation = UUID()
    @State private var showLibrary = false
    private let store = TranslateLibraryStore.local()
    @State private var databaseError: String?
    @State private var query = ""
    @State private var study = false
    @State private var results: [Question] = []
    @State private var visibleCount = 40
    @State private var searching = false
    @State private var source = AppLanguage.russian
    @State private var target = AppLanguage.vietnamese
    @State private var configuration: TranslationSession.Configuration?
    @State private var request: TranslateRequest?
    @State private var translated = ""
    @State private var translationError: String?
    @State private var translating = false
    @State private var speech = AVSpeechSynthesizer()
    @FocusState private var focused: Bool
    private let blue = Color(red: 0.19, green: 0.43, blue: 0.86)
    private var cleanText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        languageMenu(source, options: [.automatic] + AppLanguage.all) { source = $0 }
                        Button {
                            guard source.id != "auto" else { return }
                            let oldSource = source; source = target; target = oldSource
                            if !study && !translated.isEmpty { query = translated }
                        } label: { Image(systemName: "arrow.left.arrow.right").font(.headline).padding(9) }
                            .disabled(source.id == "auto").accessibilityLabel("Swap languages")
                        languageMenu(target, options: AppLanguage.all) { target = $0 }
                    }
                    inputCard
                    Button {
                        study.toggle()
                        focused = false
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: study ? "checkmark.square.fill" : "square")
                                .font(.system(size: 17)).foregroundStyle(study ? blue : Color.secondary)
                            Text("Tra cứu học tập").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                        }.contentShape(Rectangle()).padding(.vertical, 5)
                    }.buttonStyle(.plain)
                        .accessibilityLabel("Tra cứu học tập")
                        .accessibilityValue(study ? "On" : "Off")
                        .accessibilityAddTraits(study ? .isSelected : [])
                    if study {
                        HStack {
                            Menu {
                                Button("Tất cả bộ đề") { selectedPack = nil }
                                ForEach(library?.packs ?? []) { pack in
                                    Button(pack.name) { selectedPack = pack.id }
                                }
                            } label: {
                                Label(library?.packs.first(where: { $0.id == selectedPack })?.name ?? "Tất cả bộ đề", systemImage: "folder")
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button { focused = false; showLibrary = true } label: {
                                Label("Quản lý", systemImage: "tray.full")
                            }
                        }.font(.subheadline)
                        studyResults
                    } else { translationCard }
                }.padding(.horizontal, 16).padding(.vertical, 8)
            }.scrollDismissesKeyboard(.interactively)
                .navigationTitle("Translate")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        if focused { Button("Done") { focused = false } }
                    }
                }
        }
        .onChange(of: plVisible) { _, visible in
            if !visible { focused = false; showLibrary = false }
        }
        .translationTask(configuration) { session in
            await performTranslation(session)
        }
        .onChange(of: query) { _, _ in resetTranslation(); if study { results = []; searching = !cleanText.isEmpty } }
        .onChange(of: source) { _, _ in resetTranslation() }
        .onChange(of: target) { _, _ in resetTranslation() }
        .onChange(of: study) { _, enabled in
            resetTranslation()
            results = []
            searching = enabled && !cleanText.isEmpty
        }
        .sheet(isPresented: $showLibrary) {
            LibraryManagerView(library: $library, selection: $selectedPack, defaults: defaultLibrary,
                               store: store, loadError: databaseError, commit: commitLibrary)
        }
        .task {
            guard library == nil else { return }
            do {
                // The CI build ships without questions.json; a saved or imported library must still work.
                if defaultLibrary == nil, let url = Bundle.main.url(forResource: "questions", withExtension: "json") {
                    defaultLibrary = try QuestionLibrary.defaults(from: TranslateLibraryStore.readLimited(url))
                }
                guard let loaded = try store.load(defaults: defaultLibrary) else {
                    databaseError = "Bản cài này chưa có bộ câu hỏi. Hãy mở Quản lý để nhập JSON."
                    return
                }
                library = loaded
                databaseError = nil
                invalidateIndex()
            } catch { databaseError = "Không tải được dữ liệu: \(error.localizedDescription). Hãy mở Quản lý để khôi phục." }
        }
        .onChange(of: selectedPack) { _, _ in invalidateIndex() }
        .task(id: generation) {
            guard let library else { return }
            let token = generation
            let questions = library.searchableQuestions(packID: selectedPack)
            let loaded = await Task.detached(priority: .userInitiated) { SearchEngine(questions) }.value
            guard !Task.isCancelled, generation == token else { return }
            engine = loaded
        }
        .task(id: SearchRequest(text: query, ready: engine != nil, generation: generation, study: study)) {
            guard study, let engine else { return }
            let input = cleanText
            let token = generation
            guard !input.isEmpty else { results = []; searching = false; return }
            searching = true
            do { try await Task.sleep(nanoseconds: 120_000_000) } catch { return }
            let found = await Task.detached(priority: .userInitiated) { engine.search(input, fuzzy: true, limit: engine.questions.count) }.value
            guard !Task.isCancelled, study, input == cleanText, token == generation else { return }
            results = found; visibleCount = 40; searching = false
        }
    }

    private func invalidateIndex() {
        engine = nil; results = []; visibleCount = 40
        searching = study && !cleanText.isEmpty
        generation = UUID()
    }
    private func commitLibrary(_ value: QuestionLibrary) throws {
        try store.save(value, fallback: defaultLibrary)
        library = value
        if let selectedPack, !value.packs.contains(where: { $0.id == selectedPack }) { self.selectedPack = nil }
        databaseError = nil
        invalidateIndex()
    }

    private func languageMenu(_ value: AppLanguage, options: [AppLanguage], select: @escaping (AppLanguage) -> Void) -> some View {
        Menu {
            ForEach(options) { language in
                Button { select(language) } label: {
                    if value == language { Label(language.name, systemImage: "checkmark") }
                    else { Text(language.name) }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(value.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Image(systemName: "chevron.down").font(.caption2)
            }.foregroundStyle(blue).frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(study ? "Поиск вопросов и ответов" : source.name).font(.caption).foregroundStyle(.secondary)
            ZStack(alignment: .topLeading) {
                if query.isEmpty {
                    Text(study ? "Введите слово или вопрос…" : "Enter text…")
                        .foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5)
                }
                TextEditor(text: $query).font(.title3).scrollContentBackground(.hidden)
                    .frame(minHeight: 100, maxHeight: 150)
                    .focused($focused).textInputAutocapitalization(.never).autocorrectionDisabled(study)
                    .accessibilityLabel(study ? "Поиск" : "Enter text")
            }
            HStack(spacing: 18) {
                Button { speak(query, language: source) } label: { Image(systemName: "speaker.wave.2") }
                    .disabled(cleanText.isEmpty).accessibilityLabel("Speak input")
                Spacer()
                Button { UIPasteboard.general.string = query } label: { Image(systemName: "doc.on.doc") }
                    .disabled(cleanText.isEmpty).accessibilityLabel("Copy input")
                Button { query = ""; focused = true } label: { Image(systemName: "xmark.circle") }
                    .disabled(query.isEmpty).accessibilityLabel("Clear input")
            }.font(.title3).foregroundStyle(blue).padding(.vertical, 6)
            if !study {
                Button { startTranslation() } label: {
                    HStack {
                        if translating { ProgressView().tint(.white) }
                        Text(translating ? "Translating…" : "Translate").fontWeight(.semibold)
                    }.frame(maxWidth: .infinity).padding(.vertical, 12)
                        .foregroundStyle(.white).background(blue, in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain).disabled(cleanText.isEmpty || translating)
                    .opacity(cleanText.isEmpty ? 0.45 : 1)
            }
        }.padding(14).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(uiColor: .separator).opacity(0.4)))
    }

    private var translationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(target.name).font(.caption).foregroundStyle(.secondary)
            if let translationError {
                Text(translationError).font(.subheadline).foregroundStyle(.red)
            } else if translated.isEmpty {
                Text("Translation").foregroundStyle(.secondary).font(.title3)
            } else {
                Text(translated).font(.title3).textSelection(.enabled)
            }
            Spacer(minLength: 20)
            HStack {
                Button { speak(translated, language: target) } label: { Image(systemName: "speaker.wave.2") }
                    .disabled(translated.isEmpty).accessibilityLabel("Speak translation")
                Spacer()
                Button { UIPasteboard.general.string = translated } label: { Image(systemName: "doc.on.doc") }
                    .disabled(translated.isEmpty).accessibilityLabel("Copy translation")
            }.font(.title3).foregroundStyle(blue)
            Text("Apple Translation · Download languages for offline use")
                .font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, minHeight: 130, alignment: .leading).padding(16)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private var studyResults: some View {
        if let databaseError { Text(databaseError).foregroundStyle(.red) }
        else if engine == nil { ProgressView("Загрузка базы…") }
        else if cleanText.isEmpty { Text("\(engine?.questions.count ?? 0) вопросов · Офлайн").font(.caption).foregroundStyle(.secondary) }
        else if searching { ProgressView("Поиск…") }
        else {
            Text("Найдено: \(results.count)").font(.caption).foregroundStyle(.secondary)
            if results.isEmpty { Text("Ничего не найдено").foregroundStyle(.secondary).padding(.vertical, 16) }
            else {
                LazyVStack(spacing: 12) {
                    ForEach(results.prefix(visibleCount)) { question in QuestionCard(question: question) }
                    if results.count > visibleCount { Button("Показать ещё") { visibleCount += 40 }.padding() }
                }
            }
        }
    }

    @MainActor private func resetTranslation() {
        request = nil; configuration = nil; translated = ""; translationError = nil; translating = false
        speech.stopSpeaking(at: .immediate)
    }
    @MainActor private func startTranslation() {
        guard !study, !cleanText.isEmpty, !translating else { return }
        focused = false; translated = ""; translationError = nil
        guard source.id != target.id else { translated = cleanText; return }
        request = TranslateRequest(text: cleanText, source: source, target: target)
        translating = true
        if configuration != nil { configuration?.invalidate() }
        else { configuration = .init(source: source.locale, target: target.locale) }
    }
    @MainActor private func performTranslation(_ session: TranslationSession) async {
        guard let current = request, !study, !Task.isCancelled else { return }
        let availability = LanguageAvailability()
        func isCurrent() -> Bool { request?.id == current.id && !study && !Task.isCancelled }
        do {
            // For automatic detection, let the system session identify the language
            // and prompt when unclear, including short input.
            if let explicit = current.source.locale {
                let status = await availability.status(from: explicit, to: current.target.locale)
                guard isCurrent() else { return }
                if status == .unsupported {
                    translationError = "This language pair is not supported on this iPhone. Try another language or update iOS."
                    translating = false; return
                }
            }
            let response = try await session.translate(current.text)
            guard isCurrent() else { return }
            translated = response.targetText; translating = false
        } catch {
            guard isCurrent() else { return }
            translationError = "Translation unavailable. Connect to the Internet to download language packs, or retry.\n\(error.localizedDescription)"
            translating = false
        }
    }
    private func speak(_ text: String, language: AppLanguage) {
        guard !text.isEmpty else { return }
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        if language.id != "auto" { utterance.voice = AVSpeechSynthesisVoice(language: language.id) }
        speech.speak(utterance)
    }
}

struct QuestionCard: View {
    let question: Question
    @State private var expanded = false
    @State private var copied = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Вопрос № \(question.id)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = question.answer
                    copied = true
                } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Скопировать ответ")
            }
            Text(question.heading).font(.body.weight(.semibold)).textSelection(.enabled)
                .lineLimit(expanded ? nil : 7).frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                Text("Ответ из базы").font(.caption.weight(.semibold)).foregroundStyle(.green)
                Text(question.answer).font(.body.weight(.medium)).textSelection(.enabled)
                ForEach(Array(question.decodedOptions.enumerated()), id: \.offset) { _, option in
                    Text(option).font(.subheadline).textSelection(.enabled)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            if expanded {
                Divider()
                Text("Полный текст вопроса").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(question.body).font(.body).textSelection(.enabled)
            }
            Button { expanded.toggle() } label: {
                HStack { Text(expanded ? "Свернуть" : "Показать полностью"); Spacer(); Image(systemName: expanded ? "chevron.up" : "chevron.down") }
                    .font(.subheadline)
            }.buttonStyle(.plain).foregroundStyle(Color.accentColor)
        }.padding(14).background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Color(uiColor: .separator).opacity(0.35), lineWidth: 1))
    }
}
