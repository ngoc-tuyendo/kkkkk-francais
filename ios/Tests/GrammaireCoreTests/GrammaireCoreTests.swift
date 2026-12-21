import Foundation
import Testing
@testable import GrammaireCore

@Suite("GrammaireCore Multi-Level A1–B2 Validation")
struct GrammaireCoreTests {
    private var dataRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("data")
    }

    @Test("Master catalog and all 4 CEFR level manifests decode with valid spiral graph")
    func multiLevelCatalogAndGraphIntegrity() throws {
        let catalog = try ContentLoader.load(MasterCatalog.self, from: dataRootURL.appendingPathComponent("catalog.json"))
        #expect(catalog.levels.count == 4)
        #expect(catalog.concepts.count == 8)

        let manifests = try catalog.levels.map { lvl in
            try ContentLoader.load(LevelManifest.self, from: dataRootURL.appendingPathComponent("levels/\(lvl.id)/level.json"))
        }
        let graph = CurriculumGraph(catalog: catalog, manifests: manifests)
        #expect(graph.validateLinks().isEmpty)

        let searchB = graph.search(query: "subjonctif")
        #expect(searchB.contains(where: { $0.cefr == .b1 }))
        #expect(searchB.contains(where: { $0.cefr == .b2 }))

        let next = graph.recommendedUnit(lastStudiedUnitId: "a1_u01", completedUnitIds: ["a1_u01"], preferredLevel: .a1)
        #expect(next?.id == "a1_u02")
    }

    @Test("Unité A1-01 & A1-02 decode under v2.0.0 schema with crossword integrity")
    func a1UnitsValidation() throws {
        let u1 = try ContentLoader.load(GrammarUnit.self, from: dataRootURL.appendingPathComponent("levels/a1/units/a1_u01.json"))
        let u2 = try ContentLoader.load(GrammarUnit.self, from: dataRootURL.appendingPathComponent("levels/a1/units/a1_u02.json"))
        #expect(u1.id == "a1_u01" && u1.exercises.count == 8)
        #expect(u2.id == "a1_u02" && u2.exercises.count == 7)

        let ex7 = try #require(u1.exercises.first(where: { $0.exerciseNumber == 7 }))
        guard case .crosswordGrid(let cw) = ex7.payload else {
            Issue.record("Missing crosswordGrid payload")
            return
        }
        let solution = try AnswerEvaluator.buildCrosswordSolution(payload: cw)
        #expect(solution.count == 18)
        #expect(AnswerEvaluator.evaluateCrossword(userGrid: solution, payload: cw).status == .correct)
    }

    @Test("A1 CD transcripts decode with exact chunk timings and bullet expansion")
    func cdTranscriptsValidation() throws {
        let cd = try ContentLoader.load(
            CDTranscriptCatalog.self,
            from: dataRootURL.appendingPathComponent("levels/a1/cd_transcripts.json")
        )
        #expect(cd.tracks.count == 42)
        #expect(cd.ipaAudio?.audioFile == "a1_cd_43.mp3")
        let aligned = cd.tracks.filter(\.hasExactChunkTimings)
        #expect(aligned.count >= 19)
        if let t4 = cd.tracks.first(where: { $0.trackNumber == 4 }) {
            #expect(t4.expandedTranscriptItems.count == 12)
            #expect(t4.itemTimings?.count == 12)
        }
    }
}
