import Foundation
import Observation
import GrammaireCore

@MainActor
@Observable
final class CurriculumStore {
    var catalog: MasterCatalog?
    var manifestsByLevel: [String: LevelManifest] = [:]
    var graph: CurriculumGraph?
    var loadedUnits: [String: GrammarUnit] = [:]
    var cdCatalogsByLevel: [String: CDTranscriptCatalog] = [:]
    var bilansByLevel: [String: BilanExam] = [:]
    var ipaCatalog: IPASoundsCatalog?
    var conjugationCatalog: ConjugationCatalog?
    var selectedLevel: CEFRLevel = .a1
    var loadError: String?

    init() {
        loadBundledContent()
    }

    private var resourceBundle: Bundle {
        #if MAC_PREVIEW
        return .module
        #else
        return .main
        #endif
    }

    /// Dynamically discovers all CEFR levels (A1–B2) and available unit JSON packs from catalog.json.
    /// Adding A2, B1, or B2 later requires zero Swift code changes — only JSON resources!
    func loadBundledContent() {
        loadError = nil
        let bundle = resourceBundle
        do {
            let master = try ContentLoader.load(
                MasterCatalog.self,
                resourceName: "catalog",
                subdirectory: "Resources",
                bundle: bundle
            )
            catalog = master

            var loadedManifests: [LevelManifest] = []
            for level in master.levels {
                if let manifest = try? ContentLoader.load(
                    LevelManifest.self,
                    resourceName: level.manifestResource,
                    subdirectory: "Resources",
                    bundle: bundle
                ) {
                    manifestsByLevel[level.id] = manifest
                    loadedManifests.append(manifest)
                }

                if let cdCatalog = try? ContentLoader.load(
                    CDTranscriptCatalog.self,
                    resourceName: "cd_transcripts_\(level.id)",
                    subdirectory: "Resources",
                    bundle: bundle
                ) {
                    cdCatalogsByLevel[level.id] = cdCatalog
                }

                if let bilan = try? ContentLoader.load(
                    BilanExam.self,
                    resourceName: "bilan_\(level.id)",
                    subdirectory: "Resources",
                    bundle: bundle
                ) {
                    bilansByLevel[level.id] = bilan
                }

                for unitId in level.availableUnitIds {
                    if let unit = try? ContentLoader.load(
                        GrammarUnit.self,
                        resourceName: unitId,
                        subdirectory: "Resources",
                        bundle: bundle
                    ) {
                        loadedUnits[unit.id] = unit
                    }
                }
            }

            graph = CurriculumGraph(catalog: master, manifests: loadedManifests)
            ipaCatalog = try? ContentLoader.load(
                IPASoundsCatalog.self,
                resourceName: "ipa_sounds",
                subdirectory: "Resources",
                bundle: bundle
            )
            conjugationCatalog = try? ContentLoader.load(
                ConjugationCatalog.self,
                resourceName: "conjugations",
                subdirectory: "Resources",
                bundle: bundle
            )
        } catch {
            loadError = error.localizedDescription
        }
    }

    func manifest(for level: CEFRLevel) -> LevelManifest? {
        manifestsByLevel[level.levelId]
    }

    func levelSummary(for level: CEFRLevel) -> LevelSummary? {
        catalog?.levels.first(where: { $0.cefr == level })
    }

    func unit(for id: String) -> GrammarUnit? {
        loadedUnits[id]
    }

    func cdCatalog(for level: CEFRLevel) -> CDTranscriptCatalog? {
        cdCatalogsByLevel[level.levelId]
    }

    func bilan(for level: CEFRLevel) -> BilanExam? {
        bilansByLevel[level.levelId]
    }
}
