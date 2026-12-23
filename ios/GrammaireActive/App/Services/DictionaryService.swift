import Foundation
import Observation
import GrammaireCore

@MainActor
@Observable
final class DictionaryService {
    private var sqliteStore: SQLiteDictionaryStore?
    var offlineEntries: [DictionaryEntry] = []
    var offlineEntryCount: Int = 0
    var inflectionCount: Int = 0
    var cachedAIEntries: [DictionaryEntry] = []
    var recentQueries: [String] = []
    var isTranslatingAI: Bool = false
    var aiErrorMessage: String?

    private let recentKey = "dict_recent_queries"
    private let fallbackModels = ["gemini-3.5-flash-lite", "gemini-3.1-flash-lite", "gemini-3.8-flash"]

    init() {
        loadBundledDictionary()
        loadCachedAIEntries()
        if let saved = UserDefaults.standard.stringArray(forKey: recentKey) {
            self.recentQueries = saved
        }
    }

    private var resourceBundle: Bundle {
        #if MAC_PREVIEW
        return .module
        #else
        return .main
        #endif
    }

    private var cacheFileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = base.appendingPathComponent("GrammaireActive", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("dictionary_cache.json")
    }

    private func loadBundledDictionary() {
        let bundle = resourceBundle
        let sqliteURL =
            bundle.url(forResource: "dictionary_fr_vi", withExtension: "sqlite", subdirectory: "Resources")
            ?? bundle.url(forResource: "dictionary_fr_vi", withExtension: "sqlite")

        if let sqliteURL, let store = SQLiteDictionaryStore(databaseURL: sqliteURL) {
            self.sqliteStore = store
            self.offlineEntryCount = store.totalEntries
            self.inflectionCount = store.totalInflections
            return
        }

        // Fallback to compact JSON if SQLite bundle isn't present
        if let catalog = try? ContentLoader.load(
            DictionaryCatalog.self,
            resourceName: "dictionary_a1",
            subdirectory: "Resources",
            bundle: bundle
        ) {
            self.offlineEntries = catalog.entries
            self.offlineEntryCount = catalog.entries.count
        }
    }

    private func loadCachedAIEntries() {
        guard let url = cacheFileURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([DictionaryEntry].self, from: data) else {
            return
        }
        self.cachedAIEntries = decoded
    }

    private func saveCachedAIEntries() {
        guard let url = cacheFileURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(cachedAIEntries) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func replaceCachedAIEntries(_ entries: [DictionaryEntry]) {
        self.cachedAIEntries = Array(entries.prefix(300))
        saveCachedAIEntries()
    }

    func recordRecentQuery(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentQueries.removeAll { DictionaryMatcher.normalize($0) == DictionaryMatcher.normalize(trimmed) }
        recentQueries.insert(trimmed, at: 0)
        if recentQueries.count > 12 {
            recentQueries = Array(recentQueries.prefix(12))
        }
        UserDefaults.standard.set(recentQueries, forKey: recentKey)
    }

    /// Searches persistent AI cache + 50,000+ Kaikki/Lexique3 SQLite offline dictionary (<3ms).
    func searchLocal(query: String, direction: DictionaryDirection = .frToVi, limit: Int = 20) -> [DictionaryEntry] {
        let aiHits = DictionaryMatcher.search(query: query, in: cachedAIEntries, direction: direction, limit: min(6, limit))
        let offlineHits: [DictionaryEntry]
        if let sqliteStore {
            offlineHits = sqliteStore.search(query: query, direction: direction, limit: limit)
        } else {
            offlineHits = DictionaryMatcher.search(query: query, in: offlineEntries, direction: direction, limit: limit)
        }

        var merged: [DictionaryEntry] = []
        var seen = Set<String>()
        for entry in aiHits + offlineHits {
            let dedupeKey = "\(DictionaryMatcher.normalize(entry.headword))|\(entry.partOfSpeech)"
            if seen.insert(dedupeKey).inserted {
                merged.append(entry)
                if merged.count >= limit { break }
            }
        }
        return merged
    }

    /// Provides clean French/Vietnamese distractor entries from the bundled A1 dictionary
    /// so Vocab Quick Quiz always has 4 choices even when the user has only a few saved words.
    func fallbackQuizDistractors(excludingHeadword: String, limit: Int = 6) -> [DictionaryEntry] {
        let excludedNorm = DictionaryMatcher.normalize(excludingHeadword)
        let pool: [DictionaryEntry] = {
            if !offlineEntries.isEmpty { return offlineEntries }
            if let catalog = try? ContentLoader.load(
                DictionaryCatalog.self,
                resourceName: "dictionary_a1",
                subdirectory: "Resources",
                bundle: resourceBundle
            ) {
                return catalog.entries
            }
            return cachedAIEntries
        }()
        return Array(
            pool
                .filter { DictionaryMatcher.normalize($0.headword) != excludedNorm && !$0.meaningVi.isEmpty }
                .shuffled()
                .prefix(limit)
        )
    }

    /// Resolves Gemini API Key from Settings (UserDefaults), environment, or local .env (MAC_PREVIEW).
    func resolvedAPIKey(userConfiguredKey: String) -> String? {
        let trimmed = userConfiguredKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }

        if let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envKey.isEmpty {
            return envKey
        }
        if let envKey = ProcessInfo.processInfo.environment["GOOGLE_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envKey.isEmpty {
            return envKey
        }

        #if MAC_PREVIEW
        // Convenience for local macOS preview: read repo root .env if present
        let candidates = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".env"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).deletingLastPathComponent().appendingPathComponent(".env"),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // Services
                .deletingLastPathComponent() // App
                .deletingLastPathComponent() // GrammaireActive
                .deletingLastPathComponent() // ios
                .deletingLastPathComponent() // repo root
                .appendingPathComponent(".env")
        ]
        for url in candidates {
            if let content = try? String(contentsOf: url, encoding: .utf8) {
                for line in content.components(separatedBy: .newlines) {
                    let clean = line.trimmingCharacters(in: .whitespaces)
                    if clean.hasPrefix("#") || !clean.contains("=") { continue }
                    let parts = clean.split(separator: "=", maxSplits: 1).map(String.init)
                    guard parts.count == 2 else { continue }
                    let k = parts[0].trimmingCharacters(in: .whitespaces)
                    if k == "GEMINI_API_KEY" || k == "GOOGLE_API_KEY" {
                        let v = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                        if !v.isEmpty { return v }
                    }
                }
            }
        }
        #endif
        return nil
    }

    /// Calls Gemini Interactions API (Structured Output) for contextual French <-> Vietnamese lookup,
    /// and caches the result locally for future offline use.
    func translateWithGemini(
        query: String,
        direction: DictionaryDirection = .frToVi,
        apiKey: String
    ) async -> DictionaryEntry? {
        let cleaned = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        isTranslatingAI = true
        aiErrorMessage = nil
        defer { isTranslatingAI = false }

        let systemInstruction = """
        You are a concise, accurate French-Vietnamese dictionary & A1 grammar tutor for Vietnamese learners.
        Given a French word, conjugated verb, phrase, full French sentence, OR a Vietnamese word/phrase to translate to French:
        - Always set `headword` to the canonical French word/expression/sentence (without the leading article if it is a single noun, putting 'le'/'la'/'l''/'les' into `article`).
        - If the input is a single noun, ALWAYS fill `article` ('le', 'la', 'l'', 'les') and `gender` ('m.', 'f.', 'm./f.').
        - Always provide `ipa` pronunciation for French words/short phrases, clear Vietnamese `meaningVi`, helpful `formsNote` (e.g. infinitive & key present forms for verbs, feminine/plural for adjectives/nouns, or brief grammar breakdown for sentences), and 1 natural A1 example (`exampleFr`, `exampleVi`).
        - Keep explanations compact and immediately useful for a mobile study popup.
        """

        let jsonSchema: [String: Any] = [
            "type": "object",
            "required": ["headword", "partOfSpeech", "meaningVi"],
            "properties": [
                "headword": ["type": "string", "description": "Canonical French word or translated French phrase/sentence."],
                "article": ["type": "string", "description": "Definite article if noun (le, la, l', les), empty string otherwise."],
                "gender": ["type": "string", "description": "Noun gender (m., f., m./f.), empty string otherwise."],
                "partOfSpeech": ["type": "string", "description": "nom, verbe, adjectif, adverbe, expression, or phrase."],
                "ipa": ["type": "string", "description": "IPA transcription e.g. [vwatyʁ]."],
                "meaningVi": ["type": "string", "description": "Clear, natural Vietnamese meaning or translation."],
                "formsNote": ["type": "string", "description": "Key grammatical forms (infinitive/present, feminine/plural, or short grammar note in Vietnamese)."],
                "exampleFr": ["type": "string", "description": "Short natural French A1 example sentence."],
                "exampleVi": ["type": "string", "description": "Vietnamese translation of the example sentence."]
            ]
        ]

        var lastErrorText = "Could not connect to Gemini AI."

        let directionPromptPrefix: String
        switch direction {
        case .frToVi:
            directionPromptPrefix = "Dịch và giải thích từ/câu tiếng Pháp sang tiếng Việt"
        case .viToFr:
            directionPromptPrefix = "Dịch từ/câu tiếng Việt sang tiếng Pháp tự nhiên trình độ A1 (kèm mạo từ/giống nếu là danh từ)"
        }

        for model in fallbackModels {
            do {
                let entry = try await performGeminiRequest(
                    model: model,
                    apiKey: apiKey,
                    systemInstruction: systemInstruction,
                    query: "\(directionPromptPrefix): \(cleaned)",
                    schema: jsonSchema
                )
                cacheEntry(entry)
                recordRecentQuery(cleaned)
                return entry
            } catch let err as GeminiLookupError {
                lastErrorText = err.localizedDescription
                if err.isTransient {
                    continue
                } else {
                    break
                }
            } catch {
                lastErrorText = error.localizedDescription
                continue
            }
        }

        aiErrorMessage = lastErrorText
        return nil
    }

    private func cacheEntry(_ entry: DictionaryEntry) {
        let normHw = DictionaryMatcher.normalize(entry.headword)
        cachedAIEntries.removeAll { DictionaryMatcher.normalize($0.headword) == normHw }
        cachedAIEntries.insert(entry, at: 0)
        if cachedAIEntries.count > 300 {
            cachedAIEntries = Array(cachedAIEntries.prefix(300))
        }
        saveCachedAIEntries()
    }

    private func performGeminiRequest(
        model: String,
        apiKey: String,
        systemInstruction: String,
        query: String,
        schema: [String: Any]
    ) async throws -> DictionaryEntry {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions") else {
            throw GeminiLookupError(message: "Invalid API URL.", isTransient: false)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("2026-05-20", forHTTPHeaderField: "Api-Revision")

        let body: [String: Any] = [
            "model": model,
            "system_instruction": systemInstruction,
            "input": query,
            "response_format": [
                "type": "text",
                "mime_type": "application/json",
                "schema": schema
            ],
            "generation_config": [
                "temperature": 0.1
            ],
            "store": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GeminiLookupError(message: "Invalid network response.", isTransient: true)
        }

        if http.statusCode == 429 || http.statusCode == 503 || http.statusCode == 504 {
            throw GeminiLookupError(message: "Model \(model) temporarily busy (\(http.statusCode)).", isTransient: true)
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw GeminiLookupError(message: "Invalid or rejected Gemini API key (\(http.statusCode)). Check Settings.", isTransient: false)
        }
        guard (200...299).contains(http.statusCode) else {
            let errBody = String(data: data, encoding: .utf8) ?? ""
            throw GeminiLookupError(message: "Gemini error (\(http.statusCode)): \(errBody.prefix(140))", isTransient: false)
        }

        guard let outputText = extractOutputText(from: data),
              let jsonData = outputText.data(using: .utf8) else {
            throw GeminiLookupError(message: "Could not parse JSON response from Gemini.", isTransient: true)
        }

        struct RawPayload: Decodable {
            let headword: String
            let article: String?
            let gender: String?
            let partOfSpeech: String
            let ipa: String?
            let meaningVi: String
            let formsNote: String?
            let exampleFr: String?
            let exampleVi: String?
        }

        let decoded = try JSONDecoder().decode(RawPayload.self, from: jsonData)
        func nonEmpty(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }

        let slug = DictionaryMatcher.normalize(decoded.headword)
            .replacingOccurrences(of: " ", with: "_")
            .prefix(24)

        return DictionaryEntry(
            id: "ai_\(slug)_\(Int(Date().timeIntervalSince1970))",
            headword: decoded.headword.trimmingCharacters(in: .whitespacesAndNewlines),
            article: nonEmpty(decoded.article),
            gender: nonEmpty(decoded.gender),
            partOfSpeech: decoded.partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines),
            ipa: nonEmpty(decoded.ipa),
            meaningVi: decoded.meaningVi.trimmingCharacters(in: .whitespacesAndNewlines),
            formsNote: nonEmpty(decoded.formsNote),
            exampleFr: nonEmpty(decoded.exampleFr),
            exampleVi: nonEmpty(decoded.exampleVi),
            source: "gemini"
        )
    }

    private func extractOutputText(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // Interactions API steps schema: find last model_output step
        if let steps = root["steps"] as? [[String: Any]] {
            var collected: [String] = []
            for step in steps.reversed() {
                let type = step["type"] as? String ?? ""
                if type == "model_output", let content = step["content"] as? [[String: Any]] {
                    for part in content {
                        if (part["type"] as? String) == "text", let text = part["text"] as? String {
                            collected.append(text)
                        }
                    }
                    if !collected.isEmpty {
                        return collected.joined()
                    }
                }
            }
        }

        // Fallback for outputs array if ever returned
        if let outputs = root["outputs"] as? [[String: Any]] {
            for out in outputs.reversed() {
                if let text = out["text"] as? String, !text.isEmpty {
                    return text
                }
            }
        }
        return nil
    }
}

private struct GeminiLookupError: LocalizedError {
    let message: String
    let isTransient: Bool
    var errorDescription: String? { message }
}
