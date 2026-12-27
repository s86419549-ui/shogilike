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
    @Published var showHowToPlay: Bool = false
    @Published var showLicenseMenu: Bool = false
    @Published var loadedMods: [LoadedMod] = []
    @Published var profiles: [ModProfile] = []
    @Published var hookHitCounts: [String: Int] = [:]
    @Published var modLogs: [String] = []
    @Published var registeredModeIds: [String] = []
    @Published var activeVFXEffects: [ActiveBoardVFX] = []
    @Published var activeBanner: BattleBannerKind?
    @Published var activeBGMTrackID: String = "bgm_title"
    @Published var bgmVolume: Double = 0.7
    @Published var seVolume: Double = 0.8
    @Published var isSEEnabled: Bool = true
    @Published var isBGMEnabled: Bool = true
    @Published var isHapticEnabled: Bool = true
    @Published var isFastMode: Bool = false
    @Published var newlyUnlockedMessages: [String] = []
    @Published var lastToastMessage: String?

    // モード設定・ステージメタ・セーブ・進捗・成りプレビュー
    @Published var modeConfig: GameModeConfig = GameModeConfig()
    @Published var settings: AppSettings = AppSettings()
    @Published var progression: ProgressionData = ProgressionData()
    @Published var hasMidRunSave: Bool = false
    @Published var currentStageName: String = "楽々"
    @Published var backgroundTheme: BackgroundTheme = .pinkMagenta
    @Published var isUsingAutoDraftSlots: Bool = true
    @Published var previewStepByChoiceId: [String: Int] = [:]
    @Published var battlePreviewStep: Int = 0

    let modRuntime = ModRuntime()
    let saveManager = SaveManager()
    let engine: BattleEngine

    private var lastClearedFromBattleLevel: Int = 0
    @Published var showDraftVictoryBanner: Bool = false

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
        self.bgmVolume = settings.bgmVolume
        self.seVolume = settings.seVolume
        self.isBGMEnabled = settings.bgmVolume > 0.01
        self.isSEEnabled = settings.seVolume > 0.01
        self.isHapticEnabled = settings.hapticsEnabled
        self.isFastMode = settings.animationSpeed == .fast
        self.modeConfig.includeFanmadePieces = settings.enableFanmadePieces
        if let packRaw = settings.selectedFanmadeStagePack, let pack = StagePackID(rawValue: packRaw) {
            self.modeConfig.stagePack = pack
        }

        modRuntime.onVisualEffect = { [weak self] kind, name in
            Task { @MainActor in
                self?.enqueueVFX(kind: kind, pos: nil, label: name)
            }
        }
        engine.onVFXEvent = { [weak self] kind, pos, label in
            Task { @MainActor in
                if kind == "blocked" {
                    self?.showToast(label)
                } else {
                    self?.enqueueVFX(kind: kind, pos: pos, label: label)
                }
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
                self?.activeBanner = .defeat
            }
        }
        engine.onDraftTransition = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.persistMidRunSave()
                if self.engine.pendingPickIndex > 0 {
                    self.lastClearedFromBattleLevel = self.engine.level
                    let flash = self.isFastMode ? 0.60 : 1.25
                    self.showDraftVictoryBanner = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + flash) { [weak self] in
                        withAnimation(.easeOut(duration: 0.25)) {
                            self?.showDraftVictoryBanner = false
                        }
                    }
                    self.showBanner(.victory, duration: flash)
                }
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

    var shouldShowVictoryUnderDraft: Bool {
        phase == .draft && engine.pendingPickIndex > 0 && lastClearedFromBattleLevel == engine.level && showDraftVictoryBanner
    }

    var levelHeaderLabel: String {
        let prefix = modeConfig.difficulty == .hard ? "Hard Level: " : "Level: "
        return "\(prefix)\(level)"
    }

    var turnHeaderLabel: String {
        currentSide == .player ? "あなたのターン" : "相手のターン"
    }

    var nextDraftSlotLabel: String {
        if !engine.isUsingAutoDraftSlots {
            return "自由配置モード（下2段をタップ）"
        }
        if engine.pendingPickIndex == 0 {
            return "配置先: 最初（左端・最下段）"
        }
        if modeConfig.stagePack == .official && level == 16 && modeConfig.isBackMode {
            return "配置先: 王城直前（中央・2段目）"
        }
        if let slot = engine.currentStage?.playerDraftSlotAfterClear {
            return "配置先: \(slot.displayLabel)"
        }
        return "配置先: 自動スロット"
    }

    var nextDraftHighlightPos: BoardPos? {
        guard engine.isUsingAutoDraftSlots else { return nil }
        if engine.pendingPickIndex == 0 {
            return BoardPos(x: 0, y: 1)
        }
        if modeConfig.stagePack == .official && level == 16 && modeConfig.isBackMode {
            return BoardPos(x: board.width / 2, y: 0)
        }
        if let slot = engine.currentStage?.playerDraftSlotAfterClear {
            let y = slot.row == "front" ? 0 : 1
            return BoardPos(x: min(max(0, slot.x), previewBoardWidth - 1), y: y)
        }
        return nil
    }

    var previewBoardWidth: Int {
        if engine.pendingPickIndex == 0 { return 5 }
        let nextLevel = level + 1
        if nextLevel <= 3 { return 5 }
        if nextLevel <= 5 { return 7 }
        return 9
    }

    var isFanmadeActive: Bool {
        modeConfig.includeFanmadePieces || modeConfig.stagePack.isFanmade
    }

    var selectedPiece: PieceInstance? {
        guard let pos = selectedPos else { return nil }
        return board.piece(at: pos)
    }

    var battleDetailDisplayedDefinition: PieceDefinition? {
        guard let piece = selectedPiece else { return nil }
        let chain = engine.pieceRepository.promotionChainDefinitions(for: piece.definitionId)
        if battlePreviewStep == 0 || chain.isEmpty {
            return piece.definition
        }
        return chain[(battlePreviewStep - 1) % chain.count]
    }

    var battleDetailHasPromotionChain: Bool {
        guard let piece = selectedPiece else { return false }
        return !piece.definition.promotionChain.isEmpty
    }

    var battleDetailIsPreviewingPromotion: Bool {
        battlePreviewStep > 0 && battleDetailHasPromotionChain
    }

    func cycleBattlePromotionPreview() {
        guard let piece = selectedPiece else { return }
        let count = piece.definition.promotionChain.count
        guard count > 0 else { return }
        battlePreviewStep = (battlePreviewStep + 1) % (count + 1)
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

    func updateBGMVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        bgmVolume = clamped
        isBGMEnabled = clamped > 0.01
        settings.bgmVolume = clamped
        saveManager.saveSettings(settings)
    }

    func updateSEVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        seVolume = clamped
        isSEEnabled = clamped > 0.01
        settings.seVolume = clamped
        saveManager.saveSettings(settings)
    }

    // MARK: - VFX・バナー

    private func enqueueVFX(kind: String, pos: BoardPos?, label: String) {
        let effect = ActiveBoardVFX(kind: kind, pos: pos, label: label)
        activeVFXEffects.append(effect)
        let duration: Double = isFastMode ? 0.16 : 0.42
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            self?.activeVFXEffects.removeAll { $0.id == effect.id }
        }
    }

    private func showBanner(_ kind: BattleBannerKind, duration: Double) {
        activeBanner = kind
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            if self?.activeBanner == kind {
                self?.activeBanner = nil
            }
        }
    }

    private func showToast(_ message: String) {
        lastToastMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.lastToastMessage == message {
                self?.lastToastMessage = nil
            }
        }
    }

    // MARK: - セーブ / 復元

    func saveMidRun() {
        persistMidRunSave()
        engine.appendLog("途中保存しました")
        showToast("途中保存しました")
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
        activeBanner = nil
        showDraftVictoryBanner = false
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
        let prev = progression
        let updated = saveManager.recordClear(
            config: modeConfig,
            activeModPackIDs: activeModPackIDs,
            seed: engine.activeSeed,
            totalTurns: engine.turn,
            totalMoves: engine.totalMoves,
            playerName: settings.playerName
        )
        var msgs: [String] = []
        if !prev.backFlag1Unlocked && updated.backFlag1Unlocked {
            msgs.append("「裏モード」が解放されました")
        }
        if !prev.secretRareUnlocked && updated.secretRareUnlocked {
            msgs.append("「シークレットレア」が解放されました")
        }
        if !prev.topSecretUnlocked && updated.topSecretUnlocked {
            msgs.append("「敵専用駒」が解放されました")
        }
        newlyUnlockedMessages = msgs
        progression = updated
        saveManager.deleteMidRunSave()
        hasMidRunSave = false
        activeBanner = nil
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
        battlePreviewStep = 0
        lastClearedFromBattleLevel = 0
        showDraftVictoryBanner = false
        newlyUnlockedMessages = []
        activeBanner = nil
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
        showBanner(.start, duration: isFastMode ? 0.35 : 0.85)
    }

    func returnToTitle() {
        engine.phase = .title
        activeBGMTrackID = "bgm_title"
        activeBanner = nil
        showDraftVictoryBanner = false
        previewStepByChoiceId.removeAll()
        battlePreviewStep = 0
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
            if selectedPos != pos {
                battlePreviewStep = 0
            }
            selectedPos = pos
            if piece.side == .player {
                let moves = engine.legalMoves(for: piece, isManualPlayerAction: true, isAutoMove: false)
                legalDestinations = Set(moves.filter { !$0.isAttack }.map { $0.to })
                attackDestinations = Set(moves.filter { $0.isAttack }.map { $0.to })
            } else {
                if piece.resistances.contains(.manualAttackBlocked) {
                    showToast("手動攻撃不可")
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
        battlePreviewStep = 0
        engine.confirmAutoDraftChoice(choice)
        clearSelection()
        syncFromEngine()
        syncModDiagnostics()
        if phase == .battle {
            showBanner(.start, duration: isFastMode ? 0.35 : 0.85)
        }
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
        if phase == .battle {
            showBanner(.start, duration: isFastMode ? 0.35 : 0.85)
        }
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
        battlePreviewStep = 0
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
