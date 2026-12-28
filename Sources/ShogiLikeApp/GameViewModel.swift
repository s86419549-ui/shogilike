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

    // 移動ハイライト用の選択状態（手番終了でクリア）
    @Published var selectedPos: BoardPos?
    @Published var legalDestinations: Set<BoardPos> = []
    @Published var attackDestinations: Set<BoardPos> = []
    @Published var enemyThreatenedPositions: Set<BoardPos> = []
    @Published var warningTilePositions: Set<BoardPos> = []

    // 上部詳細パネル表示状態（一度タップした駒は敵ターン移行後も維持）
    @Published var inspectedPieceUid: Int?
    @Published var inspectedPieceFallback: PieceInstance?
    @Published var battlePreviewStep: Int = 0

    // ログ（陣営色分け対応・降順表示用）
    @Published var actionLogs: [String] = []
    @Published var battleLogEntries: [BattleLogEntry] = []

    // ドラフト・シート・モーダル
    @Published var draftChoices: [DraftChoice] = []
    @Published var selectedDraftChoice: DraftChoice?
    @Published var showModManager: Bool = false
    @Published var showEncyclopedia: Bool = false
    @Published var showHowToPlay: Bool = false
    @Published var showLicenseMenu: Bool = false
    @Published var showPlayerNameAlert: Bool = false
    @Published var loadedMods: [LoadedMod] = []
    @Published var profiles: [ModProfile] = []
    @Published var hookHitCounts: [String: Int] = [:]
    @Published var modLogs: [String] = []
    @Published var registeredModeIds: [String] = []

    // VFX・バナー・音響・画面遷移
    @Published var activeVFXEffects: [ActiveBoardVFX] = []
    @Published var lungeOffsets: [Int: CGSize] = [:]
    @Published var activeBanner: BattleBannerKind?
    @Published var activeBannerToken: UUID = UUID()
    @Published var draftOverlayOpacity: Double = 1.0
    @Published var isFusumaOverlayVisible: Bool = false
    @Published var fusumaOffsetRatio: CGFloat = 0.0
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
    @Published var hasUnlimitedRetry: Bool = false
    @Published var currentStageName: String = "楽々"
    @Published var backgroundTheme: BackgroundTheme = .pinkMagenta
    @Published var isUsingAutoDraftSlots: Bool = true
    @Published var previewStepByChoiceId: [String: Int] = [:]
    @Published var showDraftVictoryBanner: Bool = false

    let modRuntime = ModRuntime()
    let saveManager = SaveManager()
    let soundManager = SoundAndHapticsManager.shared
    let engine: BattleEngine

    private var lastClearedFromBattleLevel: Int = 0
    private var draftRevealToken: UUID = UUID()

    /// Mod パックの配置ルート（`Documents/Mods/` 統一）。
    var modsRootURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("Mods", isDirectory: true)
    }

    private nonisolated func runOnMain(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { work() }
        } else {
            Task { @MainActor in work() }
        }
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

        // 音響・ハプティクス初期同期
        soundManager.updateBGMVolume(bgmVolume)
        soundManager.updateSEVolume(seVolume)
        soundManager.updateHapticsEnabled(isHapticEnabled)

        modRuntime.onVisualEffect = { [weak self] kind, name in
            self?.runOnMain { [weak self] in
                self?.enqueueVFX(kind: kind, pos: nil, label: name)
            }
        }
        modRuntime.onAudioEvent = { [weak self] kind, slot in
            self?.runOnMain { [weak self] in
                guard let self else { return }
                if kind == "BGM" {
                    self.activeBGMTrackID = slot
                    self.soundManager.playBGM(slot)
                } else {
                    self.soundManager.playSE(slot)
                }
            }
        }
        engine.onVFXEvent = { [weak self] kind, pos, label in
            self?.runOnMain { [weak self] in
                if kind == "blocked" {
                    self?.showToast(label)
                } else {
                    self?.enqueueVFX(kind: kind, pos: pos, label: label)
                }
            }
        }
        engine.onAttackLunge = { [weak self] attackerUid, from, to in
            self?.runOnMain { [weak self] in
                self?.triggerAttackLunge(attackerUid: attackerUid, from: from, to: to)
            }
        }
        engine.onAudioSlot = { [weak self] kind, slot in
            self?.runOnMain { [weak self] in
                guard let self else { return }
                if kind == "BGM" {
                    self.activeBGMTrackID = slot
                    self.soundManager.playBGM(slot, forceRestart: slot == "bgm_victory" || slot == "bgm_defeat")
                } else {
                    self.soundManager.playSE(slot)
                }
            }
        }
        engine.onDefeatCleanup = { [weak self] in
            self?.runOnMain { [weak self] in
                guard let self else { return }
                self.hasUnlimitedRetry = self.engine.hasUnlimitedRetry
                if !self.hasUnlimitedRetry {
                    self.saveManager.deleteMidRunSave()
                    self.hasMidRunSave = false
                }
                self.activeBanner = .defeat
                self.activeBannerToken = UUID()
                self.soundManager.playBGM("bgm_defeat", forceRestart: true)
            }
        }
        engine.onDraftTransition = { [weak self] in
            self?.runOnMain { [weak self] in
                guard let self else { return }
                self.persistMidRunSave()
                let token = UUID()
                self.draftRevealToken = token
                if self.engine.pendingPickIndex > 0 {
                    // 勝利シャインスイープ (1.10s / 高速 0.45s) を妨げずに見せてからドラフトを重ねる
                    self.lastClearedFromBattleLevel = self.engine.level
                    self.showDraftVictoryBanner = true
                    self.draftOverlayOpacity = 0.0
                    self.activeBanner = nil
                    let waitDur = self.isFastMode ? 0.45 : 1.10
                    let fadeDur = self.isFastMode ? 0.14 : 0.25
                    DispatchQueue.main.asyncAfter(deadline: .now() + waitDur) { [weak self] in
                        guard let self, self.draftRevealToken == token, self.phase == .draft else { return }
                        withAnimation(.easeOut(duration: fadeDur)) {
                            self.draftOverlayOpacity = 1.0
                        }
                    }
                } else {
                    self.showDraftVictoryBanner = false
                    self.draftOverlayOpacity = 1.0
                }
            }
        }
        engine.onCompleteVictory = { [weak self] in
            self?.runOnMain { [weak self] in
                self?.handleCompleteVictory()
            }
        }

        reloadMods()
        syncFromEngine()
        soundManager.playBGM("bgm_title")
    }

    // MARK: - 集計・状態プロパティ

    var officialPieceCount: Int { engine.pieceRepository.officialPieces.count }
    var officialStageCount: Int { engine.stageRepository.officialStages.count }
    var fanmadePieceCount: Int {
        engine.pieceRepository.isFanmadeLoaded ? engine.pieceRepository.fanmadePieces.count : 0
    }
    var fanmadeStageCount: Int { engine.stageRepository.fanmadeStages.count }

    var activeModPackIDs: [String] {
        loadedMods.filter { $0.enabled }.map { $0.id }
    }

    var hasOfficialClearData: Bool {
        progression.clearRecords.contains { $0.namespace == .official }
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

    var isFanmadeActive: Bool {
        modeConfig.includeFanmadePieces || modeConfig.stagePack.isFanmade
    }

    /// 敵「馬屋」が生存している場合、33T 救世までの残りターン数。
    var umayaRemainingTurns: Int? {
        guard board.pieces.contains(where: { $0.side == .enemy && $0.definitionId == "official:piece:umaya" }) else {
            return nil
        }
        return max(0, 33 - turn)
    }

    /// 上部詳細パネルへ表示する駒（敵ターン移行後も維持、未選択時は nil）。
    var inspectedPiece: PieceInstance? {
        guard let uid = inspectedPieceUid else { return nil }
        if let live = board.piece(uid: uid) {
            return live
        }
        return inspectedPieceFallback
    }

    var battleDetailDisplayedDefinition: PieceDefinition? {
        guard let piece = inspectedPiece else { return nil }
        let chain = engine.pieceRepository.promotionChainDefinitions(for: piece.definitionId)
        if battlePreviewStep == 0 || chain.isEmpty {
            return piece.definition
        }
        return chain[(battlePreviewStep - 1) % chain.count]
    }

    var battleDetailHasPromotionChain: Bool {
        guard let piece = inspectedPiece else { return false }
        return !piece.definition.promotionChain.isEmpty
    }

    var battleDetailIsPreviewingPromotion: Bool {
        battlePreviewStep > 0 && battleDetailHasPromotionChain
    }

    func cycleBattlePromotionPreview() {
        guard let piece = inspectedPiece else { return }
        let count = piece.definition.promotionChain.count
        guard count > 0 else { return }
        battlePreviewStep = (battlePreviewStep + 1) % (count + 1)
        soundManager.playSE("se_select")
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
        soundManager.playSE("se_select")
    }

    func updateHapticsEnabled(_ enabled: Bool) {
        settings.hapticsEnabled = enabled
        isHapticEnabled = enabled
        soundManager.updateHapticsEnabled(enabled)
        saveManager.saveSettings(settings)
        if enabled {
            soundManager.playSE("se_select")
        }
    }

    func updateBGMVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        bgmVolume = clamped
        isBGMEnabled = clamped > 0.01
        settings.bgmVolume = clamped
        soundManager.updateBGMVolume(clamped)
        saveManager.saveSettings(settings)
    }

    func updateSEVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        seVolume = clamped
        isSEEnabled = clamped > 0.01
        settings.seVolume = clamped
        soundManager.updateSEVolume(clamped)
        saveManager.saveSettings(settings)
    }

    func updatePlayerName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.playerName = trimmed.isEmpty ? "プレイヤー" : String(trimmed.prefix(16))
        saveManager.saveSettings(settings)
    }

    // MARK: - VFX・バナー

    private func enqueueVFX(kind: String, pos: BoardPos?, label: String) {
        let effect = ActiveBoardVFX(kind: kind, pos: pos, label: label)
        activeVFXEffects.append(effect)
        let baseDuration: Double
        switch kind {
        case "beam_cyan_white": baseDuration = isFastMode ? 0.20 : 0.48
        case "destroy": baseDuration = isFastMode ? 0.16 : 0.36
        case "heal", "buff": baseDuration = isFastMode ? 0.14 : 0.30
        case "promote", "transform": baseDuration = isFastMode ? 0.10 : 0.18
        case "attack_hit": baseDuration = isFastMode ? 0.12 : 0.28
        default: baseDuration = isFastMode ? 0.16 : 0.32
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + baseDuration) { [weak self] in
            self?.activeVFXEffects.removeAll { $0.id == effect.id }
        }
    }

    private func triggerAttackLunge(attackerUid: Int, from: BoardPos, to: BoardPos) {
        let dx = CGFloat(to.x - from.x)
        let dy = CGFloat(to.y - from.y)
        let len = max(1.0, hypot(dx, dy))
        let unit = CGSize(width: dx / len, height: dy / len)
        let dur = isFastMode ? 0.045 : 0.09
        withAnimation(.easeOut(duration: dur)) {
            lungeOffsets[attackerUid] = unit
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + dur) { [weak self] in
            guard let self else { return }
            withAnimation(.easeInOut(duration: dur)) {
                self.lungeOffsets.removeValue(forKey: attackerUid)
            }
        }
    }

    private func showBanner(_ kind: BattleBannerKind, duration: Double) {
        let token = UUID()
        activeBannerToken = token
        activeBanner = kind
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            if self?.activeBanner == kind && self?.activeBannerToken == token {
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
        engine.appendLog("途中保存しました", side: .player)
        showToast("途中保存しました")
        soundManager.playSE("se_select")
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
        draftOverlayOpacity = 1.0
        lungeOffsets = [:]
        draftRevealToken = UUID()
        clearMoveSelection()
        clearInspection()
        syncFromEngine()
        syncModDiagnostics()
        if phase == .battle {
            ensureBattleBGMPlaying()
        } else {
            soundManager.playBGM(activeBGMTrackID)
        }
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
        showDraftVictoryBanner = false
        soundManager.playBGM("bgm_credits")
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

    func beginFusumaTransitionToDraft() {
        guard !isFusumaOverlayVisible else { return }
        isFusumaOverlayVisible = true
        fusumaOffsetRatio = 0.0
        draftOverlayOpacity = 1.0
        startOfficialGame()

        let pauseDur: Double = isFastMode ? 0.10 : 0.30
        let slideDur: Double = isFastMode ? 0.25 : 0.65
        DispatchQueue.main.asyncAfter(deadline: .now() + pauseDur) { [weak self] in
            guard let self else { return }
            self.soundManager.playSE("se_fusuma_open")
            withAnimation(.easeInOut(duration: slideDur)) {
                self.fusumaOffsetRatio = 1.06
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + slideDur) { [weak self] in
                guard let self else { return }
                self.isFusumaOverlayVisible = false
                self.fusumaOffsetRatio = 0.0
            }
        }
    }

    func ensureBattleBGMPlaying() {
        let track = engine.currentBGMTrackID
        activeBGMTrackID = track
        soundManager.playBGM(track)
    }

    func startOfficialGame() {
        previewStepByChoiceId.removeAll()
        lastClearedFromBattleLevel = 0
        showDraftVictoryBanner = false
        draftOverlayOpacity = 1.0
        lungeOffsets = [:]
        newlyUnlockedMessages = []
        activeBanner = nil
        draftRevealToken = UUID()
        engine.startOfficialRun(
            config: modeConfig,
            seed: UInt64(Date().timeIntervalSince1970 * 1000)
        )
        clearMoveSelection()
        clearInspection()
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
        lungeOffsets = [:]
        draftOverlayOpacity = 1.0
        engine.startNewRun(boardWidth: w, boardHeight: h)
        clearMoveSelection()
        clearInspection()
        syncFromEngine()
        syncModDiagnostics()
        ensureBattleBGMPlaying()
        showBanner(.start, duration: isFastMode ? 0.42 : 0.90)
    }

    func returnToTitle() {
        if phase == .defeat {
            saveManager.deleteMidRunSave()
            hasMidRunSave = false
        }
        engine.phase = .title
        activeBGMTrackID = "bgm_title"
        activeBanner = nil
        showDraftVictoryBanner = false
        draftOverlayOpacity = 1.0
        lungeOffsets = [:]
        isFusumaOverlayVisible = false
        fusumaOffsetRatio = 0.0
        draftRevealToken = UUID()
        previewStepByChoiceId.removeAll()
        clearMoveSelection()
        clearInspection()
        syncFromEngine()
        soundManager.playBGM("bgm_title")
    }

    func retryCurrentStage() {
        guard engine.retryCurrentStage() else { return }
        activeBanner = nil
        showDraftVictoryBanner = false
        draftOverlayOpacity = 1.0
        lungeOffsets = [:]
        draftRevealToken = UUID()
        clearMoveSelection()
        clearInspection()
        syncFromEngine()
        syncModDiagnostics()
        persistMidRunSave()
        ensureBattleBGMPlaying()
        showBanner(.start, duration: isFastMode ? 0.42 : 0.90)
    }

    func handleTap(at pos: BoardPos) {
        guard phase == .battle, currentSide == .player else { return }

        // 移動・攻撃確定
        if let from = selectedPos, legalDestinations.contains(pos) || attackDestinations.contains(pos) {
            if engine.executeMove(from: from, to: pos) {
                clearMoveSelection()
                // 詳細パネルは敵ターン以降も維持する
                if let uid = inspectedPieceUid, let updated = engine.board.piece(uid: uid) {
                    inspectedPieceFallback = updated
                }
                syncFromEngine()
                syncModDiagnostics()
                scheduleAITurnIfNeeded()
                return
            }
        }

        // 駒選択 / 詳細表示
        if let piece = board.piece(at: pos) {
            if inspectedPieceUid != piece.uid {
                battlePreviewStep = 0
            }
            inspectedPieceUid = piece.uid
            inspectedPieceFallback = piece

            if piece.side == .player {
                selectedPos = pos
                let moves = engine.legalMoves(for: piece, isManualPlayerAction: true, isAutoMove: false)
                legalDestinations = Set(moves.filter { !$0.isAttack }.map { $0.to })
                attackDestinations = Set(moves.filter { $0.isAttack }.map { $0.to })
                enemyThreatenedPositions = engine.enemyThreatenedPositions(vacating: pos)
                soundManager.playSE("se_select")
            } else {
                selectedPos = pos
                legalDestinations = []
                attackDestinations = []
                enemyThreatenedPositions = []
                if piece.resistances.contains(.manualAttackBlocked) {
                    showToast("手動攻撃不可")
                    soundManager.playSE("se_blocked")
                } else {
                    soundManager.playSE("se_select")
                }
            }
        } else {
            // 空マスのみタップした場合は移動ハイライトのみ解除し、詳細パネルは維持または解除
            clearMoveSelection()
        }
    }

    func passTurn() {
        guard phase == .battle, currentSide == .player else { return }
        engine.passTurn()
        clearMoveSelection()
        syncFromEngine()
        syncModDiagnostics()
        scheduleAITurnIfNeeded()
    }

    func resign() {
        engine.resign()
        clearMoveSelection()
        syncFromEngine()
        syncModDiagnostics()
    }

    func selectDraftChoice(_ choice: DraftChoice) {
        engine.selectedDraftChoice = choice
        selectedDraftChoice = choice
        soundManager.playSE("se_select")
    }

    func confirmDraftChoice() {
        guard let choice = selectedDraftChoice else { return }
        previewStepByChoiceId.removeAll()
        showDraftVictoryBanner = false
        draftOverlayOpacity = 1.0
        lungeOffsets = [:]
        draftRevealToken = UUID()
        clearInspection()
        clearMoveSelection()
        engine.confirmAutoDraftChoice(choice)
        syncFromEngine()
        syncModDiagnostics()
        if phase == .battle {
            ensureBattleBGMPlaying()
            showBanner(.start, duration: isFastMode ? 0.42 : 0.90)
        }
    }

    func displayedDefinition(for choice: DraftChoice) -> PieceDefinition {
        let chain = engine.pieceRepository.promotionChainDefinitions(for: choice.definition.id)
        let step = previewStepByChoiceId[choice.id] ?? 0
        if step == 0 || chain.isEmpty {
            return choice.definition
        }
        return chain[(step - 1) % chain.count]
    }

    func hasPromotionChain(for choice: DraftChoice) -> Bool {
        !choice.definition.promotionChain.isEmpty
    }

    func cyclePromotionPreview(for choice: DraftChoice) {
        let count = choice.definition.promotionChain.count
        guard count > 0 else { return }
        let cur = previewStepByChoiceId[choice.id] ?? 0
        previewStepByChoiceId[choice.id] = (cur + 1) % (count + 1)
        soundManager.playSE("se_select")
    }

    func placeDraftPiece(at pos: BoardPos) {
        showDraftVictoryBanner = false
        draftOverlayOpacity = 1.0
        lungeOffsets = [:]
        draftRevealToken = UUID()
        clearInspection()
        clearMoveSelection()
        engine.placeDraftPiece(at: pos)
        syncFromEngine()
        syncModDiagnostics()
        if phase == .battle {
            ensureBattleBGMPlaying()
            showBanner(.start, duration: isFastMode ? 0.42 : 0.90)
        }
    }

    private func scheduleAITurnIfNeeded() {
        guard engine.phase == .battle, engine.currentSide == .enemy else { return }
        let delay = settings.animationSpeed.aiThinkDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.engine.performAITurnIfNeeded()
            if let uid = self.inspectedPieceUid, let live = self.engine.board.piece(uid: uid) {
                self.inspectedPieceFallback = live
            }
            self.syncFromEngine()
            self.syncModDiagnostics()
        }
    }

    private func clearMoveSelection() {
        selectedPos = nil
        legalDestinations = []
        attackDestinations = []
        enemyThreatenedPositions = []
    }

    private func clearInspection() {
        inspectedPieceUid = nil
        inspectedPieceFallback = nil
        battlePreviewStep = 0
    }

    private func syncFromEngine() {
        let canSlide = (phase == .battle && engine.phase == .battle && board.width == engine.board.width && board.height == engine.board.height)
        if canSlide {
            withAnimation(.easeOut(duration: isFastMode ? 0.06 : 0.12)) {
                board = engine.board
            }
        } else {
            board = engine.board
        }
        phase = engine.phase
        level = engine.level
        turn = engine.turn
        totalMoves = engine.totalMoves
        currentSide = engine.currentSide
        actionLogs = engine.actionLogs
        battleLogEntries = engine.battleLogEntries
        draftChoices = engine.draftChoices
        selectedDraftChoice = engine.selectedDraftChoice
        currentStageName = engine.currentStage?.name ?? "カスタム"
        backgroundTheme = engine.backgroundTheme
        isUsingAutoDraftSlots = engine.isUsingAutoDraftSlots
        hasUnlimitedRetry = engine.hasUnlimitedRetry
        warningTilePositions = engine.warningTilePositions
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
