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

    @Test("SentenceDiffEngine detects hyphens, word order, accents, and verb conjugations")
    func sentenceDiffEngineDiagnostics() {
        // 1. Missing hyphen in inversion (U10 Ex 2)
        let hyphenEval = SentenceDiffEngine.evaluate(
            userInput: "Voyagez vous en train ?",
            acceptedAnswers: ["Voyagez-vous en train ?"],
            explanationVi: "Đảo ngữ."
        )
        #expect(hyphenEval.result.status == .incorrect)
        #expect(hyphenEval.userTokens.contains(where: { $0.kind == .hyphenMismatch }))
        #expect(hyphenEval.diagnosticsVi.contains(where: { $0.contains("dấu gạch nối") }))

        // 2. Wrong word order in negation (U11 Ex 1)
        let orderEval = SentenceDiffEngine.evaluate(
            userInput: "Il joue ne pas au tennis.",
            acceptedAnswers: ["Il ne joue pas au tennis."],
            explanationVi: "Phủ định ne ... pas."
        )
        #expect(orderEval.result.status == .incorrect)
        #expect(orderEval.userTokens.contains(where: { $0.kind == .reordered }))
        #expect(orderEval.diagnosticsVi.contains(where: { $0.contains("trật tự từ") }))

        // 3. Accent-only warning
        let accentEval = SentenceDiffEngine.evaluate(
            userInput: "Ecoutent-ils le concert ?",
            acceptedAnswers: ["Écoutent-ils le concert ?"],
            explanationVi: "Chú ý dấu sắc."
        )
        #expect(accentEval.result.status == .accentWarning)
        #expect(accentEval.userTokens.first?.kind == .accentOnly)

        // 4. Verb substitution
        let verbEval = SentenceDiffEngine.evaluate(
            userInput: "Nous oubliez toujours.",
            acceptedAnswers: ["Nous oublions toujours."],
            explanationVi: "Đuôi -ons."
        )
        #expect(verbEval.result.status == .incorrect)
        #expect(verbEval.userTokens.contains(where: { $0.kind == .substituted && $0.text == "oubliez" }))
    }

    @Test("U8 Ex 9 (listening_liaison) and Ex 10 (listening_cloze_passage) parse accurately")
    func listeningLiaisonAndClozeParsing() throws {
        let u8 = try ContentLoader.load(
            GrammarUnit.self,
            from: dataRootURL.appendingPathComponent("levels/a1/units/a1_u08.json")
        )

        // U8 Ex 9: Listening Liaison
        let ex9 = try #require(u8.exercises.first(where: { $0.exerciseNumber == 9 }))
        guard case .listeningLiaison(let liaisonPayload) = ex9.payload else {
            Issue.record("Expected listeningLiaison payload for U8 Ex 9")
            return
        }
        let liaisonItems = liaisonPayload.parsedItems(exerciseId: ex9.id)
        #expect(liaisonItems.count == 8)
        #expect(liaisonItems[0].expectedLiaisonGaps == [0]) // Ils‿aiment
        #expect(liaisonItems[1].expectedLiaisonGaps.isEmpty) // Elles demandent
        #expect(liaisonItems[2].expectedLiaisonGaps == [0]) // Nous‿entendons
        #expect(liaisonItems[4].words.last == "heure ?")     // No bogus gap before '?'
        #expect(liaisonItems[5].expectedLiaisonGaps.isEmpty) // Il observe (enchaînement)

        let okLiaison = AnswerEvaluator.evaluateLiaison(selectedGaps: [0], item: liaisonItems[0], rubricVi: liaisonPayload.rubricVi)
        #expect(okLiaison.status == .correct)

        // U8 Ex 10: Listening Cloze Passage
        let ex10 = try #require(u8.exercises.first(where: { $0.exerciseNumber == 10 }))
        guard case .listeningClozePassage(let clozePayload) = ex10.payload else {
            Issue.record("Expected listeningClozePassage payload for U8 Ex 10")
            return
        }
        let passages = clozePayload.parsedPassages(exerciseId: ex10.id)
        #expect(passages.count == 3)
        #expect(passages[0].expectedBlanks == ["habite", "aime", "regarde", "pense", "adore"])
        #expect(passages[1].expectedBlanks == ["voyage", "aime", "parle", "raconte"])
        #expect(passages[2].expectedBlanks == ["aimons", "habitons", "passons", "marchons", "invitons"])
    }

    @Test("U16 Clock and U21 Postcard resolve interactive LabelDiagramPayload")
    func labelDiagramResolutionAndClockEvaluation() throws {
        let u16 = try ContentLoader.load(
            GrammarUnit.self,
            from: dataRootURL.appendingPathComponent("levels/a1/units/a1_u16.json")
        )
        let u16ex2 = try #require(u16.exercises.first(where: { $0.exerciseNumber == 2 }))
        let clockDiagram2 = try #require(u16ex2.resolvedLabelDiagramPayload)
        #expect(clockDiagram2.diagramKind == .clock)
        #expect(clockDiagram2.clockItems?.count == 10)
        if let firstClock = clockDiagram2.clockItems?.first {
            // 15:30 -> 3:30 on 12h analog dial
            #expect(AnswerEvaluator.evaluateAnalogClock(selectedHour12: 3, selectedMinute: 30, item: firstClock).status == .correct)
            #expect(AnswerEvaluator.evaluateAnalogClock(selectedHour12: 4, selectedMinute: 30, item: firstClock).status == .incorrect)
        }

        let u16ex3 = try #require(u16.exercises.first(where: { $0.exerciseNumber == 3 }))
        let clockDiagram3 = try #require(u16ex3.resolvedLabelDiagramPayload)
        #expect(clockDiagram3.diagramKind == .clock)
        #expect(clockDiagram3.clockItems?.count == 6)

        let u21 = try ContentLoader.load(
            GrammarUnit.self,
            from: dataRootURL.appendingPathComponent("levels/a1/units/a1_u21.json")
        )
        let u21ex1 = try #require(u21.exercises.first(where: { $0.exerciseNumber == 1 }))
        let postcard1 = try #require(u21ex1.resolvedLabelDiagramPayload)
        #expect(postcard1.diagramKind == .postcard)
        #expect(postcard1.postcardSlots?.count == 4)

        let u21ex2 = try #require(u21.exercises.first(where: { $0.exerciseNumber == 2 }))
        let postcard2 = try #require(u21ex2.resolvedLabelDiagramPayload)
        #expect(postcard2.diagramKind == .postcard)
        #expect(postcard2.postcardSlots?.count == 9)
    }

    @Test("All A1 free_writing exercises decode cleanly as FreeWritingPayload")
    func freeWritingPayloadsDecode() throws {
        let u13 = try ContentLoader.load(
            GrammarUnit.self,
            from: dataRootURL.appendingPathComponent("levels/a1/units/a1_u13.json")
        )
        let writingExercises = u13.exercises.filter { $0.type == .freeWriting }
        #expect(writingExercises.count == 3)
        for ex in writingExercises {
            guard case .freeWriting(let fw) = ex.payload else {
                Issue.record("Expected freeWriting payload for \(ex.id)")
                continue
            }
            #expect(!fw.promptsFr.isEmpty)
            #expect(!fw.rubricVi.isEmpty)
        }
    }

    @Test("Phase 4 IPA full Page 89 catalog, minimal pairs, and 60s ConjugationDrillEngine")
    func phase4IPAMinimalPairsAndConjugationDrill() throws {
        let ipa = try ContentLoader.load(
            IPASoundsCatalog.self,
            from: dataRootURL.appendingPathComponent("reference/ipa_sounds.json")
        )
        let totalSounds = ipa.categories.reduce(0) { $0 + $1.sounds.count }
        #expect(totalSounds == 30)

        let minimalPairs = try #require(ipa.minimalPairs)
        let labels = minimalPairs.map(\.label)
        #expect(labels.contains("[y] / [u]"))
        #expect(labels.contains("[e] / [ɛ]"))
        #expect(labels.contains("[ɑ̃] / [ɔ̃] / [ɛ̃]"))
        #expect(labels.contains("[s] / [z]"))

        let verbs = try ContentLoader.load(
            ConjugationCatalog.self,
            from: dataRootURL.appendingPathComponent("reference/conjugations.json")
        )
        #expect(verbs.verbs.count == 21)

        let pool = ConjugationDrillEngine.buildQuestionPool(verbs: verbs.verbs, tense: .mixed, scope: .all)
        #expect(pool.filter { $0.tense == .present }.count == 121)
        #expect(pool.filter { $0.tense == .imperatif }.count == 51)
        #expect(pool.allSatisfy { $0.choices.count == 4 })

        let etreVous = try #require(pool.first(where: { $0.verbInfinitive == "être" && $0.tense == .present && $0.pronounLabel == "vous" }))
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "etes", question: etreVous).status == .accentWarning)
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "êtes", question: etreVous).status == .correct)

        let savoirTuImp = try #require(pool.first(where: { $0.verbInfinitive == "savoir" && $0.tense == .imperatif && $0.pronounLabel == "(tu)" }))
        #expect(savoirTuImp.expectedForm == "Sache")
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "sache", question: savoirTuImp).status == .correct)

        let outcome = ConjugationDrillEngine.score(status: .correct, currentCombo: 4, inputMode: .multipleChoice)
        #expect(outcome.newCombo == 5 && outcome.pointsAwarded == 20 && outcome.multiplierLabel == "2×")
    }
}
