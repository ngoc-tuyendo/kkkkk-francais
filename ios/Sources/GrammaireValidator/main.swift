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

        let args = Array(CommandLine.arguments.dropFirst())
        if let idx = args.firstIndex(of: "--unit") {
            guard idx + 1 < args.count else {
                fputs("ERROR: Missing path after --unit\n", stderr)
                exit(1)
            }
            let unitPath = args[idx + 1]
            try validateSingleUnitFile(at: URL(fileURLWithPath: unitPath), dataRoot: dataRoot)
            return
        }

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
        var manifestsById: [String: LevelManifest] = [:]
        for lvl in catalog.levels {
            let m = try ContentLoader.load(
                LevelManifest.self,
                from: dataRoot.appendingPathComponent("levels/\(lvl.id)/level.json")
            )
            manifests.append(m)
            manifestsById[lvl.id] = m
        }
        check(manifests.count == 4, "All 4 CEFR level manifests (a1, a2, b1, b2) decoded cleanly")

        let a1Manifest = manifestsById["a1"]!
        check(a1Manifest.modules.count == 5, "A1 manifest has 5 modules")
        check(a1Manifest.unitsIndex.count == 34, "A1 manifest indexes all 34 units")
        check(a1Manifest.autoEvaluation.count == 21, "A1 Auto-évaluation has 21 CEFR criteria")

        let a2Manifest = manifestsById["a2"]!
        check(a2Manifest.modules.count == 5, "A2 manifest has 5 modules")
        check(a2Manifest.unitsIndex.count == 31, "A2 manifest indexes all 31 units")
        check(a2Manifest.autoEvaluation.count == 22, "A2 Auto-évaluation has 22 CEFR criteria")

        // 2c. A2 Bilan Exam validation (pages 78-83, 23 sections, 200 points)
        let a2Bilan = try ContentLoader.load(
            BilanExam.self,
            from: dataRoot.appendingPathComponent("levels/a2/bilan.json")
        )
        check(a2Bilan.sections.count == 23 && a2Bilan.totalPoints == 200,
              "A2 Bilan exam decoded cleanly (\(a2Bilan.sections.count) sections, \(a2Bilan.totalItemCount) items, \(a2Bilan.totalPoints) points)")
        let a2UnitIdSet = Set(a2Manifest.unitsIndex.map(\.id))
        for sec in a2Bilan.sections {
            check(!sec.linkedUnitIds.isEmpty && sec.linkedUnitIds.allSatisfy { a2UnitIdSet.contains($0) },
                  "Bilan section \(sec.id) links to valid A2 unit(s): \(sec.linkedUnitIds.joined(separator: ", "))")
        }

        // 2b. Book CD Transcripts & Chunk Timings (A1)
        let a1CD = try ContentLoader.load(
            CDTranscriptCatalog.self,
            from: dataRoot.appendingPathComponent("levels/a1/cd_transcripts.json")
        )
        check(a1CD.tracks.count == 42, "A1 CD transcripts catalog has all 42 exercise tracks")
        let alignedTracks = a1CD.tracks.filter(\.hasExactChunkTimings)
        let totalChunks = alignedTracks.reduce(0) { $0 + ($1.itemTimings?.count ?? 0) }
        check(alignedTracks.count >= 19 && totalChunks >= 160,
              "A1 CD transcripts have \(alignedTracks.count) chunk-aligned tracks (\(totalChunks) timed chunks)")
        for track in a1CD.tracks {
            if let timings = track.itemTimings {
                for t in timings {
                    check(t.startSec >= 0 && t.endSec > t.startSec,
                          "CD Track \(track.trackNumber) item \(t.itemIndex) timing valid [\(t.startSec), \(t.endSec)]")
                }
            }
        }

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
        let ipaSoundCount = ipa.categories.reduce(0) { $0 + $1.sounds.count }
        check(ipa.categories.count == 3 && ipaSoundCount == 30,
              "IPA catalog has 3 categories and all \(ipaSoundCount) Page 89 sounds")
        let minimalPairGroups = ipa.minimalPairs ?? []
        let minimalPairItems = minimalPairGroups.reduce(0) { $0 + $1.items.count }
        check(minimalPairGroups.count >= 5 && minimalPairItems >= 25,
              "IPA minimal pairs catalog has \(minimalPairGroups.count) contrast groups (\(minimalPairItems) pairs/triples)")
        let verbs = try ContentLoader.load(ConjugationCatalog.self, from: dataRoot.appendingPathComponent("reference/conjugations.json"))
        check(verbs.verbs.count == 41, "Conjugation table has all \(verbs.verbs.count) A1–A2 Tableau des conjugaisons verbs (21 A1 + 20 A2 new)")
        check(verbs.verbs.allSatisfy { $0.futur != nil && $0.imparfait != nil && $0.passeCompose != nil && !($0.participePasse ?? "").isEmpty },
              "Every verb in conjugations.json includes Futur, Imparfait, Passé composé, and Participe passé")
        if let pleuvoir = verbs.verbs.first(where: { $0.infinitive == "pleuvoir" }) {
            check(pleuvoir.present.orderedRows.count == 1 && pleuvoir.present.orderedRows[0].form == "il pleut",
                  "Impersonal verb 'pleuvoir' exposes only 'il pleut' row")
        } else {
            check(false, "Missing impersonal verb 'pleuvoir' from Tableau des conjugaisons")
        }
        if let seCoucher = verbs.verbs.first(where: { $0.infinitive == "se coucher" }) {
            check(seCoucher.isPronominal && seCoucher.auxiliary == "être" && seCoucher.participePasse == "couché",
                  "Pronominal verb 'se coucher' has être auxiliary and participe passé 'couché'")
        } else {
            check(false, "Missing pronominal verb 'se coucher' from A2 Tableau des conjugaisons")
        }
        let expandedIssues: [String] = verbs.verbs.flatMap { verb -> [String] in
            verb.availableTenses.flatMap { tense -> [String] in
                guard let forms = verb.forms(for: tense) else { return [] }
                return forms.expandedDisplayRows.compactMap { row in
                    if row.form.contains("/") || row.form.contains("(") || row.form.contains("assiss") || row.pronounVi.isEmpty {
                        return "\(verb.infinitive)[\(tense.rawValue)]: \(row.form)"
                    }
                    return nil
                }
            }
        }
        check(expandedIssues.isEmpty, "VerbConjugation.expandedDisplayRows splits all 41 verbs cleanly for TTS (0 slashes/parens)")
        if let aller = verbs.verbs.first(where: { $0.infinitive == "aller" }),
           let allerPC = aller.passeCompose?.expandedDisplayRows {
            check(aller.present.expandedDisplayRows.count == 9
                  && allerPC.contains(where: { $0.form == "il est allé" && $0.pronounVi == "Anh ấy" })
                  && allerPC.contains(where: { $0.form == "elle est allée" && $0.pronounVi == "Cô ấy" })
                  && allerPC.contains(where: { $0.form == "elles sont allées" && $0.pronounVi == "Họ (nữ)" }),
                  "expandedDisplayRows produces natural separated forms & gender agreement for 'aller'")
        } else {
            check(false, "Missing 'aller' in conjugations.json")
        }

        // Phase 4 & A2 Phase 5: Conjugation Drill Engine checks (A1 + A2 5-tense)
        let drillPool = ConjugationDrillEngine.buildQuestionPool(verbs: verbs.verbs, tense: .mixedA2, scope: .all)
        let presentQs = drillPool.filter { $0.tense == .present }
        let pcQs = drillPool.filter { $0.tense == .passeCompose }
        let impfQs = drillPool.filter { $0.tense == .imparfait }
        let futurQs = drillPool.filter { $0.tense == .futur }
        let impQs = drillPool.filter { $0.tense == .imperatif }
        check(presentQs.count >= 230 && pcQs.count >= 230 && impfQs.count >= 230 && futurQs.count >= 230 && impQs.count >= 105,
              "ConjugationDrillEngine builds \(presentQs.count) Présent + \(pcQs.count) PC + \(impfQs.count) Impf + \(futurQs.count) Futur + \(impQs.count) Impératif prompts across 41 A1–A2 verbs")
        check(drillPool.allSatisfy { $0.choices.count == 4 && Set($0.choices.map { $0.lowercased() }).count == 4 },
              "Every ConjugationDrillEngine question has 4 unique choices")
        if let faireVous = presentQs.first(where: { $0.verbInfinitive == "faire" && $0.pronounLabel == "vous" }) {
            check(faireVous.expectedForm == "faites"
                  && ConjugationDrillEngine.evaluate(userAnswer: "faites", question: faireVous).status == .correct
                  && ConjugationDrillEngine.evaluate(userAnswer: "vous faites", question: faireVous).status == .correct,
                  "ConjugationDrillEngine accepts both bare ('faites') and full ('vous faites') forms")
        } else {
            check(false, "Missing 'faire' + 'vous' drill question")
        }
        if let allerPC = pcQs.first(where: { $0.verbInfinitive == "aller" && $0.pronounLabel == "je" }) {
            check(allerPC.expectedForm == "suis allé"
                  && ConjugationDrillEngine.evaluate(userAnswer: "suis allée", question: allerPC).status == .correct
                  && ConjugationDrillEngine.evaluate(userAnswer: "je suis allé", question: allerPC).status == .correct,
                  "ConjugationDrillEngine handles Passé composé agreement variants ('suis allé' / 'suis allée')")
        } else {
            check(false, "Missing 'aller' Passé composé 'je' drill question")
        }
        let combo3 = ConjugationDrillEngine.score(status: .correct, currentCombo: 2, inputMode: .multipleChoice)
        let combo10 = ConjugationDrillEngine.score(status: .correct, currentCombo: 9, inputMode: .typing)
        check(combo3.pointsAwarded == 15 && combo3.newCombo == 3 && combo10.pointsAwarded == 45 && combo10.newCombo == 10,
              "ConjugationDrillEngine combo streak multipliers verified (1.5× / 3×)")
        let dict = try ContentLoader.load(DictionaryCatalog.self, from: dataRoot.appendingPathComponent("reference/dictionary_a1.json"))
        check(dict.entries.count >= 200, "Offline A1 dictionary loaded cleanly (\(dict.entries.count) entries)")
        check(DictionaryMatcher.search(query: "la voiture", in: dict.entries).first?.headword == "voiture",
              "DictionaryMatcher resolves French noun with article ('la voiture' -> 'voiture')")
        check(DictionaryMatcher.search(query: "sommes", in: dict.entries).first?.headword == "être",
              "DictionaryMatcher resolves conjugated verb form ('sommes' -> 'être')")
        check(DictionaryMatcher.search(query: "o to", in: dict.entries, direction: .viToFr).first?.headword == "voiture",
              "DictionaryMatcher resolves Vietnamese diacritic-insensitive query ('o to' -> 'voiture')")

        let sqliteURL = dataRoot.appendingPathComponent("reference/dictionary_fr_vi.sqlite")
        if let sqliteDict = SQLiteDictionaryStore(databaseURL: sqliteURL) {
            check(sqliteDict.totalEntries >= 40_000 && sqliteDict.totalInflections >= 50_000,
                  "SQLite Fr-Vi dictionary (Kaikki + Lexique3) loaded cleanly (\(sqliteDict.totalEntries) entries, \(sqliteDict.totalInflections) inflections)")
            check(sqliteDict.search(query: "boulangerie").first?.displayFrench == "la boulangerie",
                  "SQLite dictionary enriches Wiktionary noun with Lexique3 gender ('boulangerie' -> 'la boulangerie')")
            check(sqliteDict.search(query: "prendrons").first?.headword == "prendre",
                  "SQLite dictionary resolves Lexique3 verb inflection ('prendrons' -> 'prendre')")
            check(sqliteDict.search(query: "banh mi", direction: .viToFr).first?.headword == "pain",
                  "SQLite dictionary resolves Vi->Fr lookup ('banh mi' -> 'pain')")
            check(sqliteDict.search(query: "voiture", direction: .frToVi).first?.headword == "voiture",
                  "SQLite dictionary resolves Fr->Vi lookup ('voiture' -> 'voiture')")
        } else {
            check(false, "Failed to open reference/dictionary_fr_vi.sqlite")
        }

        // 5. Load & deep-validate every available unit JSON across all levels
        var loadedUnitCount = 0
        for lvl in catalog.levels {
            let manifest = manifestsById[lvl.id]
            for unitId in lvl.availableUnitIds {
                let unitURL = dataRoot.appendingPathComponent("levels/\(lvl.id)/units/\(unitId).json")
                let unit = try ContentLoader.load(GrammarUnit.self, from: unitURL)
                let issues = deepValidateUnit(unit, expectedId: unitId, manifest: manifest)
                check(issues.isEmpty, "Unit \(unitId) deep-validated cleanly (schema 2.0.0, \(unit.exercises.count) exercises)\(issues.isEmpty ? "" : " -> " + issues.joined(separator: " | "))")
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

        // 7. Phase 2 Exercise Engine Checks (SentenceDiff, Liaison, Cloze Passage, Clock/Postcard Diagrams)
        let hyphenDiff = SentenceDiffEngine.evaluate(
            userInput: "Voyagez vous en train ?",
            acceptedAnswers: ["Voyagez-vous en train ?"],
            explanationVi: ""
        )
        check(hyphenDiff.result.status == .incorrect && hyphenDiff.userTokens.contains(where: { $0.kind == .hyphenMismatch }),
              "SentenceDiffEngine detects missing hyphen in inversion ('Voyagez vous' -> 'Voyagez-vous')")

        let orderDiff = SentenceDiffEngine.evaluate(
            userInput: "Il joue ne pas au tennis.",
            acceptedAnswers: ["Il ne joue pas au tennis."],
            explanationVi: ""
        )
        check(orderDiff.result.status == .incorrect && orderDiff.userTokens.contains(where: { $0.kind == .reordered }),
              "SentenceDiffEngine detects word-order swap ('Il joue ne pas' -> 'Il ne joue pas')")

        let u8 = try ContentLoader.load(GrammarUnit.self, from: dataRoot.appendingPathComponent("levels/a1/units/a1_u08.json"))
        if let ex9 = u8.exercises.first(where: { $0.exerciseNumber == 9 }),
           case .listeningLiaison(let liaison) = ex9.payload {
            let parsed = liaison.parsedItems(exerciseId: ex9.id)
            check(parsed.count == 8 && parsed[0].expectedLiaisonGaps == [0] && parsed[5].expectedLiaisonGaps.isEmpty,
                  "U8 Ex 9 listening_liaison parsed 8 items with exact liaison gap indices")
        } else {
            check(false, "U8 Ex 9 failed to decode as listeningLiaison")
        }
        if let ex10 = u8.exercises.first(where: { $0.exerciseNumber == 10 }),
           case .listeningClozePassage(let cloze) = ex10.payload {
            let passages = cloze.parsedPassages(exerciseId: ex10.id)
            let totalBlanks = passages.reduce(0) { $0 + $1.expectedBlanks.count }
            check(passages.count == 3 && totalBlanks == 14,
                  "U8 Ex 10 listening_cloze_passage parsed 3 passages with 14 exact blanks")
        } else {
            check(false, "U8 Ex 10 failed to decode as listeningClozePassage")
        }

        let u16 = try ContentLoader.load(GrammarUnit.self, from: dataRoot.appendingPathComponent("levels/a1/units/a1_u16.json"))
        let u16ClockCount = u16.exercises.compactMap(\.resolvedLabelDiagramPayload).filter { $0.diagramKind == .clock }.count
        check(u16ClockCount == 2, "U16 resolves 2 interactive analog clock exercises (Ex 2 & Ex 3)")

        let u21 = try ContentLoader.load(GrammarUnit.self, from: dataRoot.appendingPathComponent("levels/a1/units/a1_u21.json"))
        let u21PostcardCount = u21.exercises.compactMap(\.resolvedLabelDiagramPayload).filter { $0.diagramKind == .postcard }.count
        check(u21PostcardCount == 2, "U21 resolves 2 interactive postcard diagram exercises (Ex 1 & Ex 2)")

        // 8. Exercise Quality & Bug-Fix Regression Checks (WordOrder, MatchingPairs, Multi-Blank Transform, A2 U9/U22)
        let a2u02 = try ContentLoader.load(GrammarUnit.self, from: dataRoot.appendingPathComponent("levels/a2/units/a2_u02.json"))
        if let ex5 = a2u02.exercises.first(where: { $0.exerciseNumber == 5 }),
           case .wordOrder(let wo) = ex5.payload {
            let allSolvable = wo.items.allSatisfy { item in
                let tokNorm = AnswerEvaluator.normalizeForWordOrder(item.tokens.joined(separator: " "))
                    .split(separator: " ").sorted()
                return item.acceptedSentences.contains { acc in
                    let accNorm = AnswerEvaluator.normalizeForWordOrder(acc).split(separator: " ").sorted()
                    return tokNorm == accNorm
                }
            }
            check(allSolvable, "A2 U2 Ex 5 word_order: all \(wo.items.count) items solvable from tokens via evaluateWordOrder")
            check(AnswerEvaluator.evaluateWordOrder(
                userSentence: "dans quelle rue habite t il",
                acceptedSentences: ["Dans quelle rue habite-t-il ?"],
                explanationVi: ""
            ).status == .correct, "evaluateWordOrder accepts hyphenated inversion ('habite t il' == 'habite-t-il')")
            check(AnswerEvaluator.evaluateWordOrder(
                userSentence: "tu as beaucoup de jeux lequel préfères tu",
                acceptedSentences: ["Tu as beaucoup de jeux, lequel préfères-tu ?"],
                explanationVi: ""
            ).status == .correct, "evaluateWordOrder accepts internal comma & hyphenated inversion")
        } else {
            check(false, "A2 U2 Ex 5 word_order missing")
        }

        let a2u21 = try ContentLoader.load(GrammarUnit.self, from: dataRoot.appendingPathComponent("levels/a2/units/a2_u21.json"))
        if let ex4 = a2u21.exercises.first(where: { $0.exerciseNumber == 4 }),
           case .fillInBlank(let fib) = ex4.payload,
           let item1 = fib.items.first {
            check(item1.blanks.count == 2, "A2 U21 Ex 4 sentence_transform item has 2 blanks")
            let swappedEvals = SentenceDiffEngine.evaluateMultiple(
                userInputs: [
                    "Ça fait de nombreuses années que Juliette travaille dans cette entreprise.",
                    "Il y a de nombreuses années que Juliette travaille dans cette entreprise."
                ],
                blanks: item1.blanks,
                explanationVi: item1.explanationVi
            )
            check(swappedEvals.count == 2 && swappedEvals.allSatisfy { $0.result.status == .correct },
                  "SentenceDiffEngine.evaluateMultiple grades 2-blank rewrites accurately even in swapped order")
        } else {
            check(false, "A2 U21 Ex 4 missing")
        }

        let a2u09 = try ContentLoader.load(GrammarUnit.self, from: dataRoot.appendingPathComponent("levels/a2/units/a2_u09.json"))
        if let ex3 = a2u09.exercises.first(where: { $0.exerciseNumber == 3 }),
           case .categorize(let cat) = ex3.payload {
            check(cat.categories.count == 2 && cat.items.count == 18,
                  "A2 U9 Ex 3 upgraded cleanly to categorize (18 email verb phrases)")
        } else {
            check(false, "A2 U9 Ex 3 should be categorize")
        }

        let a2u22 = try ContentLoader.load(GrammarUnit.self, from: dataRoot.appendingPathComponent("levels/a2/units/a2_u22.json"))
        if let ex3 = a2u22.exercises.first(where: { $0.exerciseNumber == 3 }),
           let ex4 = a2u22.exercises.first(where: { $0.exerciseNumber == 4 }),
           case .freeWriting(let fw3) = ex3.payload,
           case .freeWriting(let fw4) = ex4.payload {
            check(fw3.promptsFr.count == 8 && fw4.promptsFr.count == 7,
                  "A2 U22 Ex 3 (8 prompts) & Ex 4 (7 adverbs) upgraded cleanly to free_writing")
        } else {
            check(false, "A2 U22 Ex 3 & Ex 4 should be free_writing")
        }

        check(AnswerEvaluator.matchesPairValue("finis", "finis") && AnswerEvaluator.matchesPairValue("celui-là", "celui-là"),
              "AnswerEvaluator.matchesPairValue handles duplicate right-column matching cards")

        print("\nALL MULTI-LEVEL (A1–B2) VALIDATIONS PASSED!")
    }

    static func validateSingleUnitFile(at url: URL, dataRoot: URL) throws {
        let unit = try ContentLoader.load(GrammarUnit.self, from: url)
        let manifestURL = dataRoot.appendingPathComponent("levels/\(unit.levelId)/level.json")
        let manifest = try? ContentLoader.load(LevelManifest.self, from: manifestURL)
        let expectedId = url.deletingPathExtension().lastPathComponent
        let issues = deepValidateUnit(unit, expectedId: expectedId, manifest: manifest)
        if !issues.isEmpty {
            fputs("FAIL: Unit validation failed for \(url.lastPathComponent):\n", stderr)
            for issue in issues {
                fputs("  - \(issue)\n", stderr)
            }
            exit(1)
        }
        print("PASS: Unit \(unit.id) (\(url.lastPathComponent)) decoded & deep-validated cleanly (\(unit.exercises.count) exercises)")
    }

    static func deepValidateUnit(_ unit: GrammarUnit, expectedId: String?, manifest: LevelManifest?) -> [String] {
        var issues: [String] = []

        if unit.schemaVersion != "2.0.0" {
            issues.append("schemaVersion must be '2.0.0', got '\(unit.schemaVersion)'")
        }
        if let expectedId, unit.id != expectedId {
            issues.append("unit.id '\(unit.id)' does not match filename '\(expectedId)'")
        }
        if unit.sourcePages.isEmpty {
            issues.append("sourcePages must not be empty")
        }
        if unit.estimatedMinutes <= 0 {
            issues.append("estimatedMinutes must be > 0")
        }
        if unit.grammarLesson.summaryVi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("grammarLesson.summaryVi is empty")
        }
        for table in unit.grammarLesson.tables {
            if !table.headers.isEmpty {
                for (rIdx, row) in table.rows.enumerated() where row.count != table.headers.count {
                    issues.append("table '\(table.id)' row \(rIdx) has \(row.count) cells, expected \(table.headers.count)")
                }
            }
        }

        if let manifest {
            if let summary = manifest.unitsIndex.first(where: { $0.id == unit.id }) {
                if summary.unitNumber != unit.unitNumber {
                    issues.append("unitNumber \(unit.unitNumber) != manifest \(summary.unitNumber)")
                }
                if summary.moduleId != unit.moduleId {
                    issues.append("moduleId '\(unit.moduleId)' != manifest '\(summary.moduleId)'")
                }
            } else {
                issues.append("unit '\(unit.id)' not found in \(manifest.levelId)/level.json unitsIndex")
            }
        }

        if unit.exercises.isEmpty {
            issues.append("exercises must not be empty")
        }

        var seenExIds = Set<String>()
        var seenExNumbers = Set<Int>()

        for ex in unit.exercises {
            if !seenExIds.insert(ex.id).inserted {
                issues.append("duplicate exercise id '\(ex.id)'")
            }
            if !seenExNumbers.insert(ex.exerciseNumber).inserted {
                issues.append("duplicate exerciseNumber \(ex.exerciseNumber)")
            }
            if !(1...4).contains(ex.difficulty) {
                issues.append("\(ex.id): difficulty \(ex.difficulty) outside 1...4")
            }

            switch ex.payload {
            case .matchingPairs(let p):
                if p.pairs.isEmpty {
                    issues.append("\(ex.id): matching_pairs has 0 pairs")
                }
                var ids = Set<String>()
                for pair in p.pairs {
                    if !ids.insert(pair.id).inserted { issues.append("\(ex.id): duplicate pair id '\(pair.id)'") }
                    if pair.left.trimmingCharacters(in: .whitespaces).isEmpty || pair.right.trimmingCharacters(in: .whitespaces).isEmpty {
                        issues.append("\(ex.id)/\(pair.id): empty left or right text")
                    }
                }

            case .inlineChoice(let p):
                if p.items.isEmpty {
                    issues.append("\(ex.id): inline_choice has 0 items")
                }
                var ids = Set<String>()
                for item in p.items {
                    if !ids.insert(item.id).inserted { issues.append("\(ex.id): duplicate item id '\(item.id)'") }
                    if item.options.count < 2 {
                        issues.append("\(ex.id)/\(item.id): inline_choice requires >= 2 options")
                    }
                    if !item.options.contains(item.correctOption) {
                        issues.append("\(ex.id)/\(item.id): correctOption '\(item.correctOption)' not in options \(item.options)")
                    }
                    if let s = item.audioStartSec, let e = item.audioEndSec, !(s >= 0 && e > s) {
                        issues.append("\(ex.id)/\(item.id): invalid audio range [\(s), \(e)]")
                    }
                }

            case .fillInBlank(let p):
                if p.items.isEmpty {
                    issues.append("\(ex.id): \(ex.type.rawValue) has 0 items")
                }
                var ids = Set<String>()
                for item in p.items {
                    if !ids.insert(item.id).inserted { issues.append("\(ex.id): duplicate item id '\(item.id)'") }
                    let blankCount = item.template.components(separatedBy: "___").count - 1
                    if blankCount != item.blanks.count {
                        issues.append("\(ex.id)/\(item.id): template has \(blankCount) '___' markers but blanks array has \(item.blanks.count)")
                    }
                    if item.blanks.isEmpty {
                        issues.append("\(ex.id)/\(item.id): blanks array is empty")
                    }
                    for (bIdx, blank) in item.blanks.enumerated() {
                        if blank.accepted.isEmpty || blank.accepted.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                            issues.append("\(ex.id)/\(item.id): blank[\(bIdx)] has no accepted answers")
                        }
                    }
                    if let s = item.audioStartSec, let e = item.audioEndSec, !(s >= 0 && e > s) {
                        issues.append("\(ex.id)/\(item.id): invalid audio range [\(s), \(e)]")
                    }
                }

            case .wordOrder(let p):
                if p.items.isEmpty {
                    issues.append("\(ex.id): word_order has 0 items")
                }
                var ids = Set<String>()
                for item in p.items {
                    if !ids.insert(item.id).inserted { issues.append("\(ex.id): duplicate item id '\(item.id)'") }
                    if item.tokens.isEmpty { issues.append("\(ex.id)/\(item.id): tokens is empty") }
                    if item.acceptedSentences.isEmpty { issues.append("\(ex.id)/\(item.id): acceptedSentences is empty") }
                    if let s = item.audioStartSec, let e = item.audioEndSec, !(s >= 0 && e > s) {
                        issues.append("\(ex.id)/\(item.id): invalid audio range [\(s), \(e)]")
                    }
                }

            case .crosswordGrid(let cw):
                if cw.rows <= 0 || cw.cols <= 0 || cw.words.isEmpty {
                    issues.append("\(ex.id): crossword_grid invalid dimensions or empty words")
                }
                for word in cw.words {
                    let len = word.answer.count
                    let endRow = word.direction == .across ? word.row : word.row + len - 1
                    let endCol = word.direction == .across ? word.col + len - 1 : word.col
                    if word.row < 0 || word.col < 0 || endRow >= cw.rows || endCol >= cw.cols {
                        issues.append("\(ex.id)/\(word.id): word '\(word.answer)' exceeds grid \(cw.rows)x\(cw.cols)")
                    }
                }
                do {
                    _ = try AnswerEvaluator.buildCrosswordSolution(payload: cw)
                } catch {
                    issues.append("\(ex.id): crossword validation failed (\(error))")
                }

            case .categorize(let p):
                if p.categories.count < 2 {
                    issues.append("\(ex.id): categorize requires >= 2 categories")
                }
                let catIds = Set(p.categories.map(\.id))
                if p.items.isEmpty {
                    issues.append("\(ex.id): categorize has 0 items")
                }
                var ids = Set<String>()
                for item in p.items {
                    if !ids.insert(item.id).inserted { issues.append("\(ex.id): duplicate item id '\(item.id)'") }
                    if !catIds.contains(item.categoryId) {
                        issues.append("\(ex.id)/\(item.id): categoryId '\(item.categoryId)' not in \(catIds)")
                    }
                }

            case .listeningLiaison(let p):
                let parsed = p.parsedItems(exerciseId: ex.id)
                if parsed.isEmpty {
                    issues.append("\(ex.id): listening_liaison has 0 prompts")
                }
                for item in parsed {
                    if item.words.count < 2 {
                        issues.append("\(ex.id)/\(item.id): listening_liaison item has < 2 words")
                    }
                }

            case .listeningClozePassage(let p):
                let parsed = p.parsedPassages(exerciseId: ex.id)
                if parsed.isEmpty {
                    issues.append("\(ex.id): listening_cloze_passage has 0 passages")
                }
                for passage in parsed {
                    let expectedBlankCount = max(0, passage.segments.count - 1)
                    if expectedBlankCount == 0 {
                        issues.append("\(ex.id)/\(passage.id): passage has 0 '___' blanks")
                    } else if passage.expectedBlanks.count != expectedBlankCount {
                        issues.append("\(ex.id)/\(passage.id): extracted \(passage.expectedBlanks.count) answers for \(expectedBlankCount) blanks")
                    }
                }

            case .freeWriting(let p):
                if p.promptsFr.isEmpty {
                    issues.append("\(ex.id): free_writing has 0 prompts")
                }
                if p.rubricVi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    issues.append("\(ex.id): free_writing has empty rubricVi")
                }

            case .labelDiagram(let p):
                switch p.diagramKind {
                case .clock:
                    if (p.clockItems ?? []).isEmpty {
                        issues.append("\(ex.id): label_diagram(clock) has 0 clockItems")
                    }
                case .postcard:
                    if (p.postcardSlots ?? []).isEmpty {
                        issues.append("\(ex.id): label_diagram(postcard) has 0 postcardSlots")
                    }
                }
            }
        }

        return issues
    }
}
