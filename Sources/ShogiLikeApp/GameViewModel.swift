import Foundation
import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

@MainActor
final class GameViewModel: ObservableObject {
    @Published var board: BoardState = BoardState(width: 5, height: 5)
    @Published var phase: GamePhase = .title
    @Published var level: Int = 1
    @Published var turn: Int = 1
    @Published var totalMoves: Int = 0
    @Published var currentSide: Side = .player
    @Published var selectedPos: BoardPos?
    @Published var legalDestinations: Set<BoardPos> = []
    @Published var attackDestinations: Set<BoardPos> = []
    @Published var actionLogs: [String] = []
    @Published var draftChoices: [DraftChoice] = []
    @Published var selectedDraftChoice: DraftChoice?
    @Published var showModManager: Bool = false
    @Published var loadedMods: [LoadedMod] = []
    @Published var profiles: [ModProfile] = []
    @Published var hookHitCounts: [String: Int] = [:]
    @Published var modLogs: [String] = []
    @Published var registeredModeIds: [String] = []
    @Published var lastVFXBanner: String?
    @Published var activeBGMTrackID: String = "bgm_title"
    @Published var isSEEnabled: Bool = true
    @Published var isBGMEnabled: Bool = true
    @Published var isHapticEnabled: Bool = true
    @Published var isFastMode: Bool = false

    // Phase 1/2: モード設定・ステージメタ・セーブ・進捗・表記設定
    @Published var modeConfig: GameModeConfig = GameModeConfig()
    @Published var settings: AppSettings = AppSettings()
    @Published var progression: ProgressionData = ProgressionData()
    @Published var hasMidRunSave: Bool = false
    @Published var currentStageName: String = "楽々"
    @Published var backgroundTheme: BackgroundTheme = .pinkMagenta
    @Published var isUsingAutoDraftSlots: Bool = true
    @Published var previewStepByChoiceId: [String: Int] = [:]

    let modRuntime = ModRuntime()
    let saveManager = SaveManager()
    let engine: BattleEngine

    /// Mod パックの配置ルート（`Documents/Mods/` 統一）。
    var modsRootURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("Mods", isDirectory: true)
    }

    init() {
        self.engine = BattleEngine(modRuntime: modRuntime)
        self.settings = saveManager.loadSettings()
        self.progression = saveManager.loadProgression()
        self.hasMidRunSave = saveManager.hasMidRunSave
        self.isHapticEnabled = settings.hapticsEnabled
        self.isFastMode = settings.animationSpeed == .fast
        self.modeConfig.includeFanmadePieces = settings.enableFanmadePieces
        if let packRaw = settings.selectedFanmadeStagePack, let pack = StagePackID(rawValue: packRaw) {
            self.modeConfig.stagePack = pack
        }

        modRuntime.onVisualEffect = { [weak self] kind, name in
            Task { @MainActor in
                self?.lastVFXBanner = "\(kind): \(name)"
            }
        }
        engine.onVFXEvent = { [weak self] kind, _, label in
            Task { @MainActor in
                self?.lastVFXBanner = "\(kind): \(label)"
            }
        }
        engine.onAudioSlot = { [weak self] kind, slot in
            Task { @MainActor in
                if kind == "BGM" {
                    self?.activeBGMTrackID = slot
                }
            }
        }
        engine.onDefeatCleanup = { [weak self] in
            Task { @MainActor in
                self?.saveManager.deleteMidRunSave()
                self?.hasMidRunSave = false
            }
        }
        engine.onDraftTransition = { [weak self] in
            Task { @MainActor in
                self?.persistMidRunSave()
            }
        }
        engine.onCompleteVictory = { [weak self] in
            Task { @MainActor in
                self?.handleCompleteVictory()
            }
        }

        reloadMods()
        syncFromEngine()
    }

    var officialPieceCount: Int { engine.pieceRepository.officialPieces.count }
    var officialStageCount: Int { engine.stageRepository.officialStages.count }
    var fanmadePieceCount: Int {
        engine.pieceRepository.isFanmadeLoaded ? engine.pieceRepository.fanmadePieces.count : 0
    }
    var fanmadeStageCount: Int { engine.stageRepository.fanmadeStages.count }

    var activeModPackIDs: [String] {
        loadedMods.filter { $0.enabled }.map { $0.id }
    }

    var isInitialDraft: Bool {
        engine.pendingPickIndex == 0 && engine.isUsingAutoDraftSlots
    }

    var nextDraftSlotLabel: String {
        if !engine.isUsingAutoDraftSlots {
            return "自由配置モード（下2段をタップ）"
        }
        if engine.pendingPickIndex == 0 {
            return "配置先: 最初（最下段・左端）"
        }
        if modeConfig.stagePack == .official && level == 16 && modeConfig.isBackMode {
            return "配置先: 王城直前（中央・2段目）"
        }
        if let slot = engine.currentStage?.playerDraftSlotAfterClear {
            return "配置先: \(slot.displayLabel)"
        }
        return "配置先: 自動スロット"
    }

    var isFanmadeActive: Bool {
        modeConfig.includeFanmadePieces || modeConfig.stagePack.isFanmade
    }

    var selectedPiece: PieceInstance? {
        guard let pos = selectedPos else { return nil }
        return board.piece(at: pos)
    }

    // MARK: - モード・設定更新（永続化連動）

    func updateDifficulty(_ diff: Difficulty) {
        var next = modeConfig
        next.difficulty = diff
        next.normalizeExclusivity()
        modeConfig = next
    }

    func updateBackFlagEnemyCastleHP(_ enabled: Bool) {
        var next = modeConfig
        next.backFlagEnemyCastleHP = enabled
        next.normalizeExclusivity()
        modeConfig = next
    }

    func updateBackFlagPlayerCastleCarryOver(_ enabled: Bool) {
        var next = modeConfig
        next.backFlagPlayerCastleCarryOver = enabled
        next.normalizeExclusivity()
        modeConfig = next
    }

    func updateSecretDraft(_ enabled: Bool) {
        var next = modeConfig
        next.setSecretDraft(enabled)
        modeConfig = next
    }

    func updateEnemyOnlyPool(_ enabled: Bool) {
        var next = modeConfig
        next.enableEnemyOnlyPool = enabled
        modeConfig = next
    }

    func updateIncludeFanmadePieces(_ enabled: Bool) {
        var next = modeConfig
        next.includeFanmadePieces = enabled
        modeConfig = next
        settings.enableFanmadePieces = enabled
        if enabled {
            engine.pieceRepository.ensureFanmadeLoaded()
        }
        saveManager.saveSettings(settings)
    }

    func updateStagePack(_ pack: StagePackID) {
        var next = modeConfig
        next.stagePack = pack
        modeConfig = next
        settings.selectedFanmadeStagePack = pack.isFanmade ? pack.rawValue : nil
        saveManager.saveSettings(settings)
    }

    func updateInfinityNotation(_ notation: InfinityNotation) {
        settings.infinityNotation = notation
        saveManager.saveSettings(settings)
    }

    func updateAnimationSpeed(_ speed: AnimationSpeed) {
        settings.animationSpeed = speed
        isFastMode = speed == .fast
        saveManager.saveSettings(settings)
    }

    func updateHapticsEnabled(_ enabled: Bool) {
        settings.hapticsEnabled = enabled
        isHapticEnabled = enabled
        saveManager.saveSettings(settings)
    }

    // MARK: - セーブ / 復元

    func saveMidRun() {
        persistMidRunSave()
        engine.appendLog("途中保存しました")
        syncFromEngine()
    }

    func resumeMidRun() {
        guard let saved = saveManager.loadMidRun() else {
            hasMidRunSave = false
            return
        }
        engine.restore(from: saved)
        modeConfig = engine.modeConfig
        activeBGMTrackID = engine.currentBGMTrackID
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
    }

    private func persistMidRunSave() {
        guard engine.phase == .battle || engine.phase == .draft else { return }
        let snapshot = engine.makeMidRunSave(activeModPackIDs: activeModPackIDs)
        saveManager.saveMidRun(snapshot)
        hasMidRunSave = true
    }

    private func handleCompleteVictory() {
        progression = saveManager.recordClear(
            config: modeConfig,
            activeModPackIDs: activeModPackIDs,
            seed: engine.activeSeed,
            totalTurns: engine.turn,
            totalMoves: engine.totalMoves,
            playerName: settings.playerName
        )
        saveManager.deleteMidRunSave()
        hasMidRunSave = false
    }

    // MARK: - Mod 管理

    func reloadMods() {
        modRuntime.loadAll(fromModsRoot: modsRootURL)
        syncModDiagnostics()
    }

    func toggleMod(_ modId: String, enabled: Bool) {
        modRuntime.setEnabled(enabled, for: modId)
        modRuntime.loadAll(fromModsRoot: modsRootURL)
        syncModDiagnostics()
    }

    func applyProfile(_ profile: ModProfile) {
        modRuntime.applyProfile(profile)
        modRuntime.loadAll(fromModsRoot: modsRootURL)
        syncModDiagnostics()
    }

    // MARK: - ゲーム開始・操作

    func startOfficialGame() {
        previewStepByChoiceId.removeAll()
        engine.startOfficialRun(
            config: modeConfig,
            seed: UInt64(Date().timeIntervalSince1970 * 1000)
        )
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
    }

    func startNewGame(modeId: String? = nil) {
        if modeId == nil {
            startOfficialGame()
            return
        }
        var w = 5
        var h = 5
        if let modeId, let size = modRuntime.activateMode(modeId) {
            w = size.width
            h = size.height
        }
        engine.startNewRun(boardWidth: w, boardHeight: h)
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
    }

    func returnToTitle() {
        engine.phase = .title
        activeBGMTrackID = "bgm_title"
        previewStepByChoiceId.removeAll()
        clearSelection()
        syncFromEngine()
    }

    func handleTap(at pos: BoardPos) {
        guard phase == .battle, currentSide == .player else { return }

        if let from = selectedPos, legalDestinations.contains(pos) || attackDestinations.contains(pos) {
            if engine.executeMove(from: from, to: pos) {
                clearSelection()
                syncFromEngine()
                syncModDiagnostics()
                scheduleAITurnIfNeeded()
                return
            }
        }

        if let piece = board.piece(at: pos) {
            selectedPos = pos
            if piece.side == .player {
                let moves = engine.legalMoves(for: piece, isManualPlayerAction: true, isAutoMove: false)
                legalDestinations = Set(moves.filter { !$0.isAttack }.map { $0.to })
                attackDestinations = Set(moves.filter { $0.isAttack }.map { $0.to })
            } else {
                if piece.resistances.contains(.manualAttackBlocked) {
                    lastVFXBanner = "手動攻撃不可"
                }
                legalDestinations = []
                attackDestinations = []
            }
        } else {
            clearSelection()
        }
    }

    func passTurn() {
        engine.passTurn()
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
        scheduleAITurnIfNeeded()
    }

    func resign() {
        engine.resign()
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
    }

    func selectDraftChoice(_ choice: DraftChoice) {
        engine.selectedDraftChoice = choice
        selectedDraftChoice = choice
    }

    func confirmDraftChoice() {
        guard let choice = selectedDraftChoice else { return }
        previewStepByChoiceId.removeAll()
        engine.confirmAutoDraftChoice(choice)
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
    }

    func displayedDefinition(for choice: DraftChoice) -> PieceDefinition {
        let chain = engine.pieceRepository.promotionChainDefinitions(for: choice.definition.id)
        let step = previewStepByChoiceId[choice.id] ?? 0
        if step == 0 || chain.isEmpty {
            return choice.definition
        }
        let idx = (step - 1) % chain.count
        return chain[idx]
    }

    func hasPromotionChain(for choice: DraftChoice) -> Bool {
        !choice.definition.promotionChain.isEmpty
    }

    func cyclePromotionPreview(for choice: DraftChoice) {
        let count = choice.definition.promotionChain.count
        guard count > 0 else { return }
        let cur = previewStepByChoiceId[choice.id] ?? 0
        previewStepByChoiceId[choice.id] = (cur + 1) % (count + 1)
    }

    func placeDraftPiece(at pos: BoardPos) {
        engine.placeDraftPiece(at: pos)
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
    }

    private func scheduleAITurnIfNeeded() {
        guard engine.phase == .battle, engine.currentSide == .enemy else { return }
        let delay = settings.animationSpeed.aiThinkDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.engine.performAITurnIfNeeded()
            self.syncFromEngine()
            self.syncModDiagnostics()
        }
    }

    private func clearSelection() {
        selectedPos = nil
        legalDestinations = []
        attackDestinations = []
    }

    private func syncFromEngine() {
        board = engine.board
        phase = engine.phase
        level = engine.level
        turn = engine.turn
        totalMoves = engine.totalMoves
        currentSide = engine.currentSide
        actionLogs = engine.actionLogs
        draftChoices = engine.draftChoices
        selectedDraftChoice = engine.selectedDraftChoice
        currentStageName = engine.currentStage?.name ?? "カスタム"
        backgroundTheme = engine.backgroundTheme
        isUsingAutoDraftSlots = engine.isUsingAutoDraftSlots
        if phase == .battle {
            activeBGMTrackID = engine.currentBGMTrackID
        }
    }

    private func syncModDiagnostics() {
        loadedMods = modRuntime.loadedMods
        profiles = modRuntime.profiles
        hookHitCounts = modRuntime.hookHitCounts
        modLogs = modRuntime.logs
        registeredModeIds = modRuntime.registeredModeIds
    }
}
