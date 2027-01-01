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
        #expect(labels.contains("A2 [e]/[ɛ]"))

        let verbs = try ContentLoader.load(
            ConjugationCatalog.self,
            from: dataRootURL.appendingPathComponent("reference/conjugations.json")
        )
        #expect(verbs.verbs.count == 41)
        #expect(verbs.verbs.filter { $0.effectiveLevel == .a1 }.count == 21)
        #expect(verbs.verbs.filter { $0.effectiveLevel == .a2 }.count == 20)
        #expect(verbs.verbs.allSatisfy { $0.futur != nil && $0.imparfait != nil && $0.passeCompose != nil })

        let pool = ConjugationDrillEngine.buildQuestionPool(verbs: verbs.verbs, tense: .mixedA2, scope: .all)
        #expect(pool.filter { $0.tense == .present }.count >= 230)
        #expect(pool.filter { $0.tense == .passeCompose }.count >= 230)
        #expect(pool.filter { $0.tense == .imparfait }.count >= 230)
        #expect(pool.filter { $0.tense == .futur }.count >= 230)
        #expect(pool.filter { $0.tense == .imperatif }.count >= 105)
        #expect(pool.allSatisfy { $0.choices.count == 4 })

        let etreVousMatch = pool.first { $0.verbInfinitive == "être" && $0.tense == .present && $0.pronounLabel == "vous" }
        let etreVous = try #require(etreVousMatch)
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "etes", question: etreVous).status == .accentWarning)
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "êtes", question: etreVous).status == .correct)

        let savoirTuMatch = pool.first { $0.verbInfinitive == "savoir" && $0.tense == .imperatif && $0.pronounLabel == "(tu)" }
        let savoirTuImp = try #require(savoirTuMatch)
        #expect(savoirTuImp.expectedForm == "Sache")
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "sache", question: savoirTuImp).status == .correct)

        let allerPCMatch = pool.first { $0.verbInfinitive == "aller" && $0.tense == .passeCompose && $0.pronounLabel == "je" }
        let allerPC = try #require(allerPCMatch)
        #expect(allerPC.expectedForm == "suis allé")
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "suis allée", question: allerPC).status == .correct)
        #expect(ConjugationDrillEngine.evaluate(userAnswer: "je suis allé", question: allerPC).status == .correct)

        let pronominalPool = ConjugationDrillEngine.buildQuestionPool(verbs: verbs.verbs, tense: .present, scope: .pronominal)
        #expect(pronominalPool.count == 18)

        let outcome = ConjugationDrillEngine.score(status: .correct, currentCombo: 4, inputMode: .multipleChoice)
        #expect(outcome.newCombo == 5 && outcome.pointsAwarded == 20 && outcome.multiplierLabel == "2×")
    }

    @Test("A2 Bilan exam (23 sections / 200 pts) decodes cleanly and AnswerEvaluator normalizes French punctuation spacing")
    func testA2BilanAndPunctuationNormalization() throws {
        let bilan = try ContentLoader.load(
            BilanExam.self,
            from: dataRootURL.appendingPathComponent("levels/a2/bilan.json")
        )
        #expect(bilan.sections.count == 23)
        #expect(bilan.totalPoints == 200)
        #expect(bilan.totalItemCount >= 160)
        #expect(bilan.sections.allSatisfy { !$0.linkedUnitIds.isEmpty })

        // Verify French typographic space normalization (?, !, :, ;)
        let qRes = AnswerEvaluator.evaluateBlank(
            userInput: "Tu lui parles?",
            acceptedAnswers: ["Tu lui parles ?"],
            explanationVi: "COI lui."
        )
        #expect(qRes.status == .correct)

        let exRes = AnswerEvaluator.evaluateBlank(
            userInput: "Garde-les pour toi!",
            acceptedAnswers: ["Garde-les pour toi !"],
            explanationVi: "COD à l'impératif."
        )
        #expect(exRes.status == .correct)
    }

    @Test("VerbConjugation expandedDisplayRows splits merged pronouns & agreement parens cleanly for TTS")
    func testExpandedConjugationDisplayRows() throws {
        let verbs = try ContentLoader.load(
            ConjugationCatalog.self,
            from: dataRootURL.appendingPathComponent("reference/conjugations.json")
        )
        for verb in verbs.verbs {
            for tense in verb.availableTenses {
                guard let forms = verb.forms(for: tense) else { continue }
                let rows = forms.expandedDisplayRows
                #expect(!rows.isEmpty)
                for row in rows {
                    #expect(!row.form.contains("/"), "Slash remained in \(verb.infinitive) \(tense): \(row.form)")
                    #expect(!row.form.contains("("), "Paren remained in \(verb.infinitive) \(tense): \(row.form)")
                    #expect(!row.pronounVi.isEmpty)
                }
            }
        }

        let aller = try #require(verbs.verbs.first { $0.infinitive == "aller" })
        #expect(aller.present.expandedDisplayRows.count == 9)
        let allerPCRows = try #require(aller.passeCompose?.expandedDisplayRows)
        #expect(allerPCRows.contains { $0.form == "il est allé" && $0.pronounVi == "Anh ấy" })
        #expect(allerPCRows.contains { $0.form == "elle est allée" && $0.pronounVi == "Cô ấy" })
        #expect(allerPCRows.contains { $0.form == "on est allés" })
        #expect(allerPCRows.contains { $0.form == "elles sont allées" && $0.pronounVi == "Họ (nữ)" })

        let sAsseoir = try #require(verbs.verbs.first { $0.infinitive == "s'asseoir" })
        let sAsseoirPCRows = try #require(sAsseoir.passeCompose?.expandedDisplayRows)
        #expect(sAsseoirPCRows.contains { $0.form == "il s'est assis" })
        #expect(sAsseoirPCRows.contains { $0.form == "elle s'est assise" })
        #expect(sAsseoirPCRows.contains { $0.form == "vous vous êtes assis" })
        #expect(!sAsseoirPCRows.contains { $0.form.contains("assiss") })

        let pleuvoir = try #require(verbs.verbs.first { $0.infinitive == "pleuvoir" })
        #expect(pleuvoir.present.expandedDisplayRows.count == 1)
        #expect(pleuvoir.present.expandedDisplayRows[0].form == "il pleut")
    }

    @Test("Word order hyphen/comma tolerance, multi-blank sentence transform, and duplicate matching pairs")
    func testSmartExerciseGradingFixes() throws {
        // 1. WordOrder hyphenated inversions & internal commas (A2 U2 Ex 5)
        let a2u02 = try ContentLoader.load(GrammarUnit.self, from: dataRootURL.appendingPathComponent("levels/a2/units/a2_u02.json"))
        let ex5 = try #require(a2u02.exercises.first { $0.exerciseNumber == 5 })
        guard case .wordOrder(let wo) = ex5.payload else {
            Issue.record("Expected wordOrder payload")
            return
        }
        #expect(wo.items.count == 8)
        let i8 = try #require(wo.items.first { $0.id == "a2_u02_ex05_i08" })
        #expect(i8.tokens.contains("t"))
        #expect(AnswerEvaluator.evaluateWordOrder(
            userSentence: "dans quelle rue habite t il",
            acceptedSentences: i8.acceptedSentences,
            explanationVi: i8.explanationVi
        ).status == .correct)
        #expect(AnswerEvaluator.evaluateWordOrder(
            userSentence: "tu as beaucoup de jeux lequel préfères tu",
            acceptedSentences: ["Tu as beaucoup de jeux, lequel préfères-tu ?"],
            explanationVi: ""
        ).status == .correct)

        // 2. Multi-blank sentence_transform with swapped rewrite order (A2 U21 Ex 4)
        let a2u21 = try ContentLoader.load(GrammarUnit.self, from: dataRootURL.appendingPathComponent("levels/a2/units/a2_u21.json"))
        let u21ex4 = try #require(a2u21.exercises.first { $0.exerciseNumber == 4 })
        guard case .fillInBlank(let fib) = u21ex4.payload, let first = fib.items.first else {
            Issue.record("Expected fillInBlank payload for A2 U21 Ex 4")
            return
        }
        #expect(first.blanks.count == 2)
        let evals = SentenceDiffEngine.evaluateMultiple(
            userInputs: [
                "Ça fait de nombreuses années que Juliette travaille dans cette entreprise.",
                "Il y a de nombreuses années que Juliette travaille dans cette entreprise."
            ],
            blanks: first.blanks,
            explanationVi: first.explanationVi
        )
        #expect(evals.count == 2)
        #expect(evals.allSatisfy { $0.result.status == .correct })

        // 3. MatchingPairs inferred column titles & duplicate right-value equivalence
        let a2u03 = try ContentLoader.load(GrammarUnit.self, from: dataRootURL.appendingPathComponent("levels/a2/units/a2_u03.json"))
        let u03ex6 = try #require(a2u03.exercises.first { $0.exerciseNumber == 6 })
        guard case .matchingPairs(let mp) = u03ex6.payload else {
            Issue.record("Expected matchingPairs payload")
            return
        }
        let titles = mp.resolvedColumnTitles(for: u03ex6)
        #expect(titles.left == "NOM" && titles.right == "PRONOM")
        #expect(AnswerEvaluator.matchesPairValue("celui-là", "celui-là"))

        // 4. Upgraded A2 U9 Ex 3 (categorize) and A2 U22 Ex 3 & 4 (free_writing)
        let a2u09 = try ContentLoader.load(GrammarUnit.self, from: dataRootURL.appendingPathComponent("levels/a2/units/a2_u09.json"))
        let u09ex3 = try #require(a2u09.exercises.first { $0.exerciseNumber == 3 })
        #expect(u09ex3.type == .categorize)

        let a2u22 = try ContentLoader.load(GrammarUnit.self, from: dataRootURL.appendingPathComponent("levels/a2/units/a2_u22.json"))
        let u22ex3 = try #require(a2u22.exercises.first { $0.exerciseNumber == 3 })
        let u22ex4 = try #require(a2u22.exercises.first { $0.exerciseNumber == 4 })
        #expect(u22ex3.type == .freeWriting && u22ex4.type == .freeWriting)
    }
}
