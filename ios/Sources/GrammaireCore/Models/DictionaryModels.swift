import Foundation

public enum DictionaryDirection: String, Codable, CaseIterable, Sendable, Hashable {
    case auto
    case frToVi = "fr_vi"
    case viToFr = "vi_fr"

    public var label: String {
        switch self {
        case .auto: return "Tự động"
        case .frToVi: return "Fr → Vi"
        case .viToFr: return "Vi → Fr"
        }
    }
}

public struct DictionaryCatalog: Codable, Sendable {
    public let schemaVersion: String
    public let entries: [DictionaryEntry]

    public init(schemaVersion: String = "1.0.0", entries: [DictionaryEntry]) {
        self.schemaVersion = schemaVersion
        self.entries = entries
    }
}

public struct DictionaryEntry: Codable, Identifiable, Sendable, Hashable {
    public let id: String
    public let headword: String
    public let article: String?
    public let gender: String?
    public let partOfSpeech: String
    public let ipa: String?
    public let meaningVi: String
    public let formsNote: String?
    public let exampleFr: String?
    public let exampleVi: String?
    public let source: String?

    public init(
        id: String,
        headword: String,
        article: String? = nil,
        gender: String? = nil,
        partOfSpeech: String,
        ipa: String? = nil,
        meaningVi: String,
        formsNote: String? = nil,
        exampleFr: String? = nil,
        exampleVi: String? = nil,
        source: String? = "offline"
    ) {
        self.id = id
        self.headword = headword
        self.article = article
        self.gender = gender
        self.partOfSpeech = partOfSpeech
        self.ipa = ipa
        self.meaningVi = meaningVi
        self.formsNote = formsNote
        self.exampleFr = exampleFr
        self.exampleVi = exampleVi
        self.source = source
    }

    public var displayFrench: String {
        guard let art = article, !art.isEmpty else { return headword }
        if art.hasSuffix("'") || art.hasSuffix("’") {
            return "\(art)\(headword)"
        }
        return "\(art) \(headword)"
    }
}

public enum DictionaryMatcher {
    /// Diacritic- and case-insensitive normalization for fast Fr/Vi dictionary search.
    public static func normalize(_ text: String) -> String {
        text
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Strips a leading French article (`le `, `la `, `l'`, `les `, `un `, `une `, `des `) for headword lookup.
    public static func stripLeadingArticle(_ normalized: String) -> String {
        for prefix in ["l'", "le ", "la ", "les ", "un ", "une ", "des ", "du ", "d'"] {
            if normalized.hasPrefix(prefix), normalized.count > prefix.count {
                return String(normalized.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return normalized
    }

    /// Ranks offline + cached entries matching French, Vietnamese, or both depending on `direction`.
    public static func search(
        query: String,
        in entries: [DictionaryEntry],
        direction: DictionaryDirection = .auto,
        limit: Int = 20
    ) -> [DictionaryEntry] {
        let q = normalize(query)
        guard !q.isEmpty else { return [] }
        let stripped = stripLeadingArticle(q)

        let searchFrench = direction != .viToFr
        let searchVietnamese = direction != .frToVi

        var scored: [(DictionaryEntry, Int)] = []
        for entry in entries {
            let hw = normalize(entry.headword)
            let disp = normalize(entry.displayFrench)
            let forms = normalize(entry.formsNote ?? "")
            let vi = normalize(entry.meaningVi)
            let paddedVi = " \(vi) "
            let paddedQ = " \(q) "

            var score = 0
            if searchFrench {
                if hw == q || hw == stripped || disp == q {
                    score = max(score, 100)
                } else if hw.hasPrefix(stripped) || disp.hasPrefix(q) {
                    score = max(score, 80)
                } else if forms.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).contains(where: { String($0) == stripped }) {
                    score = max(score, 70)
                } else if hw.contains(stripped) {
                    score = max(score, 55)
                } else if forms.contains(stripped) {
                    score = max(score, 40)
                }
            }
            if searchVietnamese {
                if vi == q {
                    score = max(score, 95)
                } else if paddedVi.contains(paddedQ) {
                    score = max(score, 75)
                } else if vi.hasPrefix(q) {
                    score = max(score, 65)
                } else if vi.contains(q) {
                    score = max(score, 45)
                }
            }
            if score > 0 {
                scored.append((entry, score))
            }
        }

        scored.sort { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.headword.count < rhs.0.headword.count
        }
        return Array(scored.prefix(limit).map(\.0))
    }
}
