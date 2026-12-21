import Foundation
import GrammaireCore

@main
struct GrammaireValidator {
    static func main() throws {
        let dataRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // GrammaireValidator
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // ios
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("data")

        func check(_ condition: Bool, _ message: String) {
            if !condition {
                fputs("FAIL: \(message)\n", stderr)
                exit(1)
            }
            print("PASS: \(message)")
        }

        // 1. Master Multi-Level Catalog (A1-B2)
        let catalog = try ContentLoader.load(MasterCatalog.self, from: dataRoot.appendingPathComponent("catalog.json"))
        check(catalog.levels.count == 4, "Master catalog defines all 4 CEFR levels (A1, A2, B1, B2)")
        check(catalog.concepts.count == 8, "Master catalog defines 8 cross-level spiral grammar concepts")

        // 2. Load all 4 Level Manifests
        var manifests: [LevelManifest] = []
        for lvl in catalog.levels {
            let m = try ContentLoader.load(
                LevelManifest.self,
                from: dataRoot.appendingPathComponent("levels/\(lvl.id)/level.json")
            )
            manifests.append(m)
        }
        check(manifests.count == 4, "All 4 CEFR level manifests (a1, a2, b1, b2) decoded cleanly")

        let a1Manifest = manifests.first(where: { $0.levelId == "a1" })!
        check(a1Manifest.modules.count == 5, "A1 manifest has 5 modules")
        check(a1Manifest.unitsIndex.count == 34, "A1 manifest indexes all 34 units")
        check(a1Manifest.autoEvaluation.count == 21, "A1 Auto-évaluation has 21 CEFR criteria")

        // 3. Validate Spiral Graph Integrity, Global Search & Smart Resume
        let graph = CurriculumGraph(catalog: catalog, manifests: manifests)
        let graphIssues = graph.validateLinks()
        check(graphIssues.isEmpty, "Cross-level spiral graph has 0 broken concept/prerequisite/next links (\(graphIssues.joined(separator: "; ")))")

        let articlesSpiral = graph.units(forConcept: "concept_articles")
        let spiralLevels = Set(articlesSpiral.map(\.cefr))
        check(spiralLevels.contains(.a1) && spiralLevels.contains(.a2) && spiralLevels.contains(.b1),
              "Spiral concept 'concept_articles' spans A1 -> A2 -> B1 (\(articlesSpiral.count) units)")

        let subjonctifHits = graph.search(query: "subjonctif")
        check(subjonctifHits.count >= 2 && subjonctifHits.contains(where: { $0.cefr == .b1 }) && subjonctifHits.contains(where: { $0.cefr == .b2 }),
              "Global search 'subjonctif' finds B1 & B2 units across levels")

        let resumeNext = graph.recommendedUnit(lastStudiedUnitId: "a1_u01", completedUnitIds: ["a1_u01"], preferredLevel: .a1)
        check(resumeNext?.id == "a1_u02", "Smart Resume automatically advances from completed a1_u01 -> a1_u02")

        // 4. Shared Reference Packs
        let ipa = try ContentLoader.load(IPASoundsCatalog.self, from: dataRoot.appendingPathComponent("reference/ipa_sounds.json"))
        check(ipa.categories.count == 3, "IPA catalog has 3 categories")
        let verbs = try ContentLoader.load(ConjugationCatalog.self, from: dataRoot.appendingPathComponent("reference/conjugations.json"))
        check(verbs.verbs.count >= 8, "Conjugation table has \(verbs.verbs.count) core verbs")

        // 5. Load & validate every available unit JSON across all levels
        var loadedUnitCount = 0
        for lvl in catalog.levels {
            for unitId in lvl.availableUnitIds {
                let unit = try ContentLoader.load(
                    GrammarUnit.self,
                    from: dataRoot.appendingPathComponent("levels/\(lvl.id)/units/\(unitId).json")
                )
                check(unit.id == unitId && unit.schemaVersion == "2.0.0", "Unit \(unitId) decoded cleanly (schema 2.0.0, \(unit.exercises.count) exercises)")
                loadedUnitCount += 1

                if unitId == "a1_u01",
                   let ex7 = unit.exercises.first(where: { $0.exerciseNumber == 7 }),
                   case .crosswordGrid(let cw) = ex7.payload {
                    let solution = try AnswerEvaluator.buildCrosswordSolution(payload: cw)
                    check(solution.count == 18, "a1_u01 Ex 7 crossword has 18 non-conflicting cells")
                    check(AnswerEvaluator.evaluateCrossword(userGrid: solution, payload: cw).status == .correct,
                          "Crossword exact solution evaluates to .correct")
                }
            }
        }
        check(loadedUnitCount >= 2, "Validated \(loadedUnitCount) full unit JSON files")

        // 6. Accent-aware AnswerEvaluator & SM-2 SRS
        check(AnswerEvaluator.evaluateBlank(userInput: "etes", acceptedAnswers: ["êtes"], explanationVi: "").status == .accentWarning,
              "AnswerEvaluator detects accent-only error ('etes' vs 'êtes')")
        check(AnswerEvaluator.evaluateBlank(userInput: "l’", acceptedAnswers: ["l'"], explanationVi: "").status == .correct,
              "AnswerEvaluator normalizes curly apostrophe (l’ == l')")

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let s1 = SRSEngine.nextState(from: SRSScheduleState(nextReviewDate: now), quality: .good, now: now)
        let s2 = SRSEngine.nextState(from: s1, quality: .good, now: now)
        let sFail = SRSEngine.nextState(from: s2, quality: .again, now: now)
        check(s1.intervalDays == 1 && s2.intervalDays == 6 && sFail.intervalDays == 1 && sFail.lapses == 1,
              "SM-2 SRS engine intervals verified")

        print("\nALL MULTI-LEVEL (A1–B2) VALIDATIONS PASSED!")
    }
}
