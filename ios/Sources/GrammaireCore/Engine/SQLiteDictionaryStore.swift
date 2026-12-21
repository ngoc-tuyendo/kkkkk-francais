import Foundation
import SQLite3

/// High-speed, zero-dependency native SQLite3 + FTS5 reader for `dictionary_fr_vi.sqlite`
/// (Kaikki/Wiktionary Fr-Vi + Lexique 3.83 inflections + curated A1 entries).
public final class SQLiteDictionaryStore: @unchecked Sendable {
    private var db: OpaquePointer?
    public let totalEntries: Int
    public let totalInflections: Int

    public init?(databaseURL: URL) {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(databaseURL.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            if let handle { sqlite3_close(handle) }
            return nil
        }
        self.db = handle
        self.totalEntries = Self.scalarInt(db: handle, sql: "SELECT COUNT(*) FROM entries;")
        self.totalInflections = Self.scalarInt(db: handle, sql: "SELECT COUNT(*) FROM inflections;")
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    public func search(
        query rawQuery: String,
        direction: DictionaryDirection = .auto,
        limit: Int = 20
    ) -> [DictionaryEntry] {
        guard let db else { return [] }
        let q = DictionaryMatcher.normalize(rawQuery)
        guard !q.isEmpty else { return [] }
        let stripped = DictionaryMatcher.stripLeadingArticle(q)

        var results: [DictionaryEntry] = []
        var seenIds = Set<String>()

        func appendUnique(_ batch: [DictionaryEntry]) {
            for item in batch {
                if results.count >= limit { return }
                if seenIds.insert(item.id).inserted {
                    results.append(item)
                }
            }
        }

        switch direction {
        case .frToVi:
            appendUnique(queryExactHeadword(db: db, norm: stripped, limit: limit))
            if stripped != q {
                appendUnique(queryExactHeadword(db: db, norm: q, limit: limit))
            }
            if results.count < limit {
                appendUnique(queryInflection(db: db, formNorm: stripped, limit: max(4, limit - results.count)))
            }
            if results.count < limit && stripped.count >= 2 {
                appendUnique(queryPrefixHeadword(db: db, prefix: stripped, limit: limit - results.count))
            }
            if results.count < limit && stripped.count >= 2 {
                appendUnique(queryFTS(db: db, norm: stripped, columnFilter: "headword_norm", limit: limit - results.count))
            }

        case .viToFr:
            if q.count >= 2 {
                appendUnique(queryVietnamesePrefix(db: db, norm: q, limit: limit))
            }
            if results.count < limit && q.count >= 2 {
                appendUnique(queryFTS(db: db, norm: q, columnFilter: "meaning_vi_norm", limit: limit - results.count))
            }

        case .auto:
            // 1. Exact French headword match (with or without leading article)
            appendUnique(queryExactHeadword(db: db, norm: stripped, limit: limit))
            if stripped != q {
                appendUnique(queryExactHeadword(db: db, norm: q, limit: limit))
            }

            // 2. Exact Lexique 3.83 inflected form match
            if results.count < limit {
                appendUnique(queryInflection(db: db, formNorm: stripped, limit: max(4, limit - results.count)))
            }

            // 3. French headword prefix match via B-tree range scan
            if results.count < limit && stripped.count >= 2 {
                appendUnique(queryPrefixHeadword(db: db, prefix: stripped, limit: limit - results.count))
            }

            // 4. Vietnamese exact/prefix meaning match
            if results.count < limit && q.count >= 2 {
                appendUnique(queryVietnamesePrefix(db: db, norm: q, limit: limit - results.count))
            }

            // 5. FTS5 full-text reverse search
            if results.count < limit && q.count >= 2 {
                appendUnique(queryFTS(db: db, norm: q, columnFilter: nil, limit: limit - results.count))
            }
        }

        return results
    }

    // MARK: - Queries

    private func queryExactHeadword(db: OpaquePointer, norm: String, limit: Int) -> [DictionaryEntry] {
        let sql = """
        SELECT id, headword, article, gender, pos, ipa, meaning_vi, forms_note, example_fr, example_vi, source
        FROM entries
        WHERE headword_norm = ?
        ORDER BY priority DESC, freq DESC
        LIMIT ?;
        """
        return runEntriesQuery(db: db, sql: sql, bind: { stmt in
            Self.bindText(stmt, index: 1, value: norm)
            sqlite3_bind_int(stmt, 2, Int32(limit))
        })
    }

    private func queryInflection(db: OpaquePointer, formNorm: String, limit: Int) -> [DictionaryEntry] {
        let sql = """
        SELECT e.id, e.headword, e.article, e.gender, e.pos, e.ipa, e.meaning_vi,
               e.forms_note, e.example_fr, e.example_vi, e.source,
               i.form_display, i.info
        FROM inflections i
        JOIN entries e ON e.headword_norm = i.lemma_norm
        WHERE i.form_norm = ?
        ORDER BY e.priority DESC, e.freq DESC
        LIMIT ?;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        Self.bindText(stmt, index: 1, value: formNorm)
        sqlite3_bind_int(stmt, 2, Int32(limit))

        var out: [DictionaryEntry] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let base = Self.readEntry(stmt: stmt)
            let formDisp = Self.columnText(stmt, 11) ?? formNorm
            let info = Self.columnText(stmt, 12) ?? ""
            let inflTag = info.isEmpty ? "Dạng biến đổi: \(formDisp) → \(base.headword)" : "Dạng biến đổi: \(formDisp) (\(info)) → \(base.headword)"
            let mergedForms: String
            if let existing = base.formsNote, !existing.isEmpty {
                mergedForms = "\(inflTag) · \(existing)"
            } else {
                mergedForms = inflTag
            }
            out.append(
                DictionaryEntry(
                    id: base.id,
                    headword: base.headword,
                    article: base.article,
                    gender: base.gender,
                    partOfSpeech: base.partOfSpeech,
                    ipa: base.ipa,
                    meaningVi: base.meaningVi,
                    formsNote: mergedForms,
                    exampleFr: base.exampleFr,
                    exampleVi: base.exampleVi,
                    source: base.source
                )
            )
        }
        return out
    }

    private func queryPrefixHeadword(db: OpaquePointer, prefix: String, limit: Int) -> [DictionaryEntry] {
        let upper = prefix + "\u{FFFF}"
        let sql = """
        SELECT id, headword, article, gender, pos, ipa, meaning_vi, forms_note, example_fr, example_vi, source
        FROM entries
        WHERE headword_norm >= ? AND headword_norm < ?
        ORDER BY priority DESC, freq DESC, length(headword_norm) ASC
        LIMIT ?;
        """
        return runEntriesQuery(db: db, sql: sql, bind: { stmt in
            Self.bindText(stmt, index: 1, value: prefix)
            Self.bindText(stmt, index: 2, value: upper)
            sqlite3_bind_int(stmt, 3, Int32(limit))
        })
    }

    private func queryVietnamesePrefix(db: OpaquePointer, norm: String, limit: Int) -> [DictionaryEntry] {
        let sql = """
        SELECT id, headword, article, gender, pos, ipa, meaning_vi, forms_note, example_fr, example_vi, source
        FROM entries
        WHERE meaning_vi_norm = ?
           OR meaning_vi_norm LIKE ?
           OR meaning_vi_norm LIKE ?
        ORDER BY priority DESC, freq DESC, length(meaning_vi_norm) ASC
        LIMIT ?;
        """
        let prefixLike = "\(norm)%"
        let semiLike = "%; \(norm)%"
        return runEntriesQuery(db: db, sql: sql, bind: { stmt in
            Self.bindText(stmt, index: 1, value: norm)
            Self.bindText(stmt, index: 2, value: prefixLike)
            Self.bindText(stmt, index: 3, value: semiLike)
            sqlite3_bind_int(stmt, 4, Int32(limit))
        })
    }

    private func queryFTS(db: OpaquePointer, norm: String, columnFilter: String?, limit: Int) -> [DictionaryEntry] {
        let tokens = norm
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { String($0) }
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return [] }
        let matchExpr: String
        if let columnFilter {
            matchExpr = tokens.map { "\(columnFilter):\($0)*" }.joined(separator: " ")
        } else {
            matchExpr = tokens.map { "\($0)*" }.joined(separator: " ")
        }

        let sql = """
        SELECT e.id, e.headword, e.article, e.gender, e.pos, e.ipa, e.meaning_vi,
               e.forms_note, e.example_fr, e.example_vi, e.source
        FROM entries_fts f
        JOIN entries e ON e.rowid = f.rowid
        WHERE entries_fts MATCH ?
        ORDER BY e.priority DESC, e.freq DESC
        LIMIT ?;
        """
        return runEntriesQuery(db: db, sql: sql, bind: { stmt in
            Self.bindText(stmt, index: 1, value: matchExpr)
            sqlite3_bind_int(stmt, 2, Int32(limit))
        })
    }

    private func runEntriesQuery(
        db: OpaquePointer,
        sql: String,
        bind: (OpaquePointer) -> Void
    ) -> [DictionaryEntry] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        bind(stmt)

        var out: [DictionaryEntry] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append(Self.readEntry(stmt: stmt))
        }
        return out
    }

    // MARK: - SQLite Helpers

    private static func readEntry(stmt: OpaquePointer) -> DictionaryEntry {
        DictionaryEntry(
            id: columnText(stmt, 0) ?? UUID().uuidString,
            headword: columnText(stmt, 1) ?? "",
            article: columnText(stmt, 2),
            gender: columnText(stmt, 3),
            partOfSpeech: columnText(stmt, 4) ?? "nom",
            ipa: columnText(stmt, 5),
            meaningVi: columnText(stmt, 6) ?? "",
            formsNote: columnText(stmt, 7),
            exampleFr: columnText(stmt, 8),
            exampleVi: columnText(stmt, 9),
            source: columnText(stmt, 10) ?? "offline"
        )
    }

    private static func columnText(_ stmt: OpaquePointer, _ idx: Int32) -> String? {
        guard let cStr = sqlite3_column_text(stmt, idx) else { return nil }
        let str = String(cString: cStr)
        return str.isEmpty ? nil : str
    }

    private static func bindText(_ stmt: OpaquePointer, index: Int32, value: String) {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, index, value, -1, transient)
    }

    private static func scalarInt(db: OpaquePointer, sql: String) -> Int {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return 0 }
        defer { sqlite3_finalize(stmt) }
        return sqlite3_step(stmt) == SQLITE_ROW ? Int(sqlite3_column_int64(stmt, 0)) : 0
    }
}
