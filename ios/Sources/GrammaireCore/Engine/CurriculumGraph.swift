import Foundation

/// Cross-level navigation engine indexing all CEFR A1–B2 units, spiral grammar concepts,
/// prerequisite links, global search, and smart resume recommendations.
public struct CurriculumGraph: Sendable {
    public let catalog: MasterCatalog
    public let manifestsByLevel: [String: LevelManifest]
    public let allUnitsById: [String: UnitIndexEntry]
    public let orderedUnits: [UnitIndexEntry]

    public init(catalog: MasterCatalog, manifests: [LevelManifest]) {
        self.catalog = catalog
        self.manifestsByLevel = Dictionary(uniqueKeysWithValues: manifests.map { ($0.levelId, $0) })

        var flat: [UnitIndexEntry] = []
        for level in catalog.levels.sorted(by: { $0.order < $1.order }) {
            if let m = manifestsByLevel[level.id] {
                flat.append(contentsOf: m.unitsIndex.sorted(by: { $0.unitNumber < $1.unitNumber }))
            }
        }
        self.orderedUnits = flat
        self.allUnitsById = Dictionary(uniqueKeysWithValues: flat.map { ($0.id, $0) })
    }

    /// Returns all units across A1 -> B2 belonging to a spiral grammar concept, ordered by CEFR level then unit number.
    public func units(forConcept conceptId: String) -> [UnitIndexEntry] {
        orderedUnits.filter { $0.conceptIds.contains(conceptId) }
    }

    /// Resolves prerequisite units (may belong to an earlier CEFR level, e.g. A2 -> A1).
    public func prerequisites(for unitId: String) -> [UnitIndexEntry] {
        guard let entry = allUnitsById[unitId] else { return [] }
        return entry.prerequisiteUnitIds.compactMap { allUnitsById[$0] }
    }

    /// Resolves next units in the spiral progression (may jump up to A2/B1/B2).
    public func nextInSpiral(for unitId: String) -> [UnitIndexEntry] {
        guard let entry = allUnitsById[unitId] else { return [] }
        return entry.nextInSpiralUnitIds.compactMap { allUnitsById[$0] }
    }

    /// Returns concepts associated with a given unit.
    public func concepts(for unitId: String) -> [GrammarConcept] {
        guard let entry = allUnitsById[unitId] else { return [] }
        return catalog.concepts.filter { entry.conceptIds.contains($0.id) }
    }

    /// Global diacritic-insensitive search across all CEFR A1–B2 units (French title, Vietnamese title, level/unit code).
    public func search(query: String, levelFilter: CEFRLevel? = nil) -> [UnitIndexEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let foldedQuery = AnswerEvaluator.foldDiacritics(trimmed)

        return orderedUnits
            .filter { entry in
                if let levelFilter, entry.cefr != levelFilter { return false }
                let haystack = "\(entry.shortCode) \(entry.titleFr) \(entry.titleVi) \(entry.id)"
                return AnswerEvaluator.foldDiacritics(haystack).contains(foldedQuery)
            }
            .sorted { lhs, rhs in
                // Prioritize playable units first, then CEFR level order
                if lhs.isAvailable != rhs.isAvailable { return lhs.isAvailable && !rhs.isAvailable }
                if lhs.cefr != rhs.cefr { return lhs.cefr < rhs.cefr }
                return lhs.unitNumber < rhs.unitNumber
            }
    }

    /// Smart Resume: recommends either the most recently studied unfinished unit, or the first uncompleted available unit.
    public func recommendedUnit(
        lastStudiedUnitId: String?,
        completedUnitIds: Set<String>,
        preferredLevel: CEFRLevel
    ) -> UnitIndexEntry? {
        if let lastId = lastStudiedUnitId,
           let lastEntry = allUnitsById[lastId],
           lastEntry.isAvailable,
           !completedUnitIds.contains(lastId) {
            return lastEntry
        }

        // Next uncompleted available unit in preferred level
        if let nextInLevel = orderedUnits.first(where: {
            $0.cefr == preferredLevel && $0.isAvailable && !completedUnitIds.contains($0.id)
        }) {
            return nextInLevel
        }

        // Fallback: any uncompleted available unit across all levels
        if let nextAny = orderedUnits.first(where: { $0.isAvailable && !completedUnitIds.contains($0.id) }) {
            return nextAny
        }

        // All available completed -> return the latest available unit for review
        return orderedUnits.last(where: { $0.isAvailable })
    }

    /// Validates that every conceptId, prerequisiteUnitId, and nextInSpiralUnitId across all 4 books resolves cleanly.
    public func validateLinks() -> [String] {
        var issues: [String] = []
        let validConceptIds = Set(catalog.concepts.map(\.id))

        for entry in orderedUnits {
            for cId in entry.conceptIds where !validConceptIds.contains(cId) {
                issues.append("Unit \(entry.id) references unknown conceptId '\(cId)'")
            }
            for preId in entry.prerequisiteUnitIds where allUnitsById[preId] == nil {
                issues.append("Unit \(entry.id) references unknown prerequisiteUnitId '\(preId)'")
            }
            for nextId in entry.nextInSpiralUnitIds where allUnitsById[nextId] == nil {
                issues.append("Unit \(entry.id) references unknown nextInSpiralUnitId '\(nextId)'")
            }
        }
        return issues
    }
}
