import Foundation

public enum GamePhase: Equatable, Sendable {
    case title
    case battle
    case draft
    case victory
    case defeat
}

public struct MoveOption: Equatable, Sendable {
    public let from: BoardPos
    public let to: BoardPos
    public let isAttack: Bool

    public init(from: BoardPos, to: BoardPos, isAttack: Bool) {
        self.from = from
        self.to = to
        self.isAttack = isAttack
    }
}

public final class BattleEngine {
    public var board: BoardState
    public var level: Int = 1
    public var turn: Int = 1
    public var totalMoves: Int = 0
    public var currentSide: Side = .player
    public var phase: GamePhase = .title
    public var actionLogs: [String] = []
    public var battleLogEntries: [BattleLogEntry] = []
    public var draftChoices: [DraftChoice] = []
    public var selectedDraftChoice: DraftChoice?
    public let modRuntime: ModRuntime

    // Phase 1/2: データ駆動モード・ステージ・決定論 PRNG・能力エンジン状態
    public let pieceRepository: PieceRepository
    public let stageRepository: StageRepository
    public var modeConfig: GameModeConfig = GameModeConfig()
    public var rng: SeededPRNG = SeededPRNG(seed: 1)
    public var abilityStepsThisTurn: Int = 0
    public var autoMoveScanOrder: AutoMoveScanOrder = .topToBottomLeftToRight
    public var activeBGMOverride: BGMOverride?
    public var graveyardPieces: [PieceInstance] = []
    public var usedOncePerRunPieceIds: Set<String> = []
    public var abilityChainDepth: Int = 0
    public private(set) var currentStage: StageDefinition?
    public private(set) var backgroundTheme: BackgroundTheme = .pinkMagenta
    public private(set) var pickedRoster: [String] = []
    public private(set) var carriedPlayerCastleHP: Int?
    public private(set) var pendingPickIndex: Int = 0
    public private(set) var isUsingAutoDraftSlots: Bool = false
    public private(set) var activeSeed: UInt64 = 1
    public private(set) var turnPhaseHistory: [String] = []

    /// VFX / 音響 / 攻撃踏み込みスロット通知（実音源未配置でもクラッシュしない）
    public var onVFXEvent: ((String, BoardPos?, String) -> Void)?
    public var onAudioSlot: ((String, String) -> Void)?
    public var onAttackLunge: ((Int, BoardPos, BoardPos) -> Void)?
    public var onDefeatCleanup: (() -> Void)?
    public var onDraftTransition: (() -> Void)?
    public var onCompleteVictory: (() -> Void)?

    /// 自由配置互換用（既存テスト・Mod モード用）
    public var roster: [(definitionId: String, pos: BoardPos)] = []

    /// `凶真` 等の所持・生存により、敗北時の同ステージ再挑戦回数が無制限かどうか。
    public var hasUnlimitedRetry: Bool {
        if board.pieces.contains(where: { $0.side == .player && $0.definition.grantsUnlimitedRetry }) {
            return true
        }
        if pickedRoster.contains(where: { pieceRepository.definition(for: $0).grantsUnlimitedRetry }) {
            return true
        }
        if roster.contains(where: { pieceRepository.definition(for: $0.definitionId).grantsUnlimitedRetry }) {
            return true
        }
        return false
    }

    public var currentBGMTrackID: String {
        let raw = activeBGMOverride?.trackId ?? currentStage?.bgmTrackId ?? "bgm_battle_early"
        if raw == "bgm_battle_normal" {
            return level <= 5 ? "bgm_battle_early" : "bgm_battle_mid"
        }
        return raw
    }

    public init(
        modRuntime: ModRuntime = ModRuntime(),
        pieceRepository: PieceRepository = .shared,
        stageRepository: StageRepository = .shared,
        seed: UInt64 = 1
    ) {
        self.modRuntime = modRuntime
        self.pieceRepository = pieceRepository
        self.stageRepository = stageRepository
        self.activeSeed = seed == 0 ? 1 : seed
        self.rng = SeededPRNG(seed: self.activeSeed)
        self.board = BoardState(width: 5, height: 5)
    }

    // MARK: - ログ・演出ヘルパー

    public func appendLog(_ msg: String, side: Side? = nil) {
        appendAction(msg, side: side)
    }

    public func emitVFX(_ kind: String, at pos: BoardPos?, label: String) {
        onVFXEvent?(kind, pos, label)
    }

    public func emitAudio(_ kind: String, slot: String) {
        onAudioSlot?(kind, slot)
    }

    public func emitAttackLunge(attackerUid: Int, from: BoardPos, to: BoardPos) {
        onAttackLunge?(attackerUid, from, to)
    }

    // MARK: - ラン開始・ステージ構築

    /// 既存テスト・クイックスタート互換のラン開始（Lv1 を即座に開始）。
    public func startNewRun(boardWidth: Int = 5, boardHeight: Int = 5) {
        isUsingAutoDraftSlots = false
        modeConfig = GameModeConfig()
        pickedRoster = []
        usedOncePerRunPieceIds.removeAll()
        carriedPlayerCastleHP = nil
        level = 1
        totalMoves = 0
        roster = [
            ("pawn", BoardPos(x: 0, y: boardHeight - 2)),
            ("pawn", BoardPos(x: 1, y: boardHeight - 2)),
            ("pawn", BoardPos(x: 2, y: boardHeight - 2)),
            ("pawn", BoardPos(x: 3, y: boardHeight - 2)),
            ("pawn", BoardPos(x: 4, y: boardHeight - 2)),
            ("gold", BoardPos(x: 1, y: boardHeight - 1)),
            ("silver", BoardPos(x: 3, y: boardHeight - 1))
        ]
        if boardWidth == 5 && boardHeight == 5, let lv1 = stageRepository.officialStage(level: 1) {
            currentStage = lv1
            backgroundTheme = lv1.backgroundTheme
        } else {
            currentStage = nil
            backgroundTheme = .pinkMagenta
        }
        setupBattle(width: boardWidth, height: boardHeight)
    }

    /// 本家公式ルール準拠のラン開始（排他制御適用 → 開始時ピックから開始）。
    public func startOfficialRun(config: GameModeConfig, seed: UInt64 = 1) {
        var normalized = config
        normalized.normalizeExclusivity()
        modeConfig = normalized
        activeSeed = seed == 0 ? 1 : seed
        rng = SeededPRNG(seed: activeSeed)
        isUsingAutoDraftSlots = true
        board = BoardState(width: 5, height: 5)
        level = 1
        turn = 1
        totalMoves = 0
        abilityStepsThisTurn = 0
        abilityChainDepth = 0
        graveyardPieces.removeAll()
        usedOncePerRunPieceIds.removeAll()
        activeBGMOverride = nil
        turnPhaseHistory.removeAll()
        pickedRoster = []
        roster = []
        carriedPlayerCastleHP = normalized.backFlagPlayerCastleCarryOver ? 10 : nil
        pendingPickIndex = 0
        currentStage = stageListForActivePack().first
        backgroundTheme = currentStage?.backgroundTheme ?? .pinkMagenta

        draftChoices = DraftSystem.rollChoices(
            pickIndex: 0,
            completedLevel: 0,
            config: modeConfig,
            seed: rng.next(),
            repository: pieceRepository,
            ownedPieceIds: Set(pickedRoster)
        )
        selectedDraftChoice = draftChoices.first
        phase = .draft
        actionLogs = []
        battleLogEntries = []
        onDraftTransition?()
    }

    /// ドラフト選択を確定し、本家自動配置スロットで該当ステージへ進む。
    public func confirmAutoDraftChoice(_ choice: DraftChoice) {
        guard phase == .draft else { return }
        selectedDraftChoice = choice

        if pendingPickIndex == 0 {
            pickedRoster.append(choice.definition.id)
            level = 1
            setupStage(level: 1)
            return
        }

        // 裏 Lv16 クリア後の「希望」単独ドラフト
        if modeConfig.stagePack == .official && level == 16 && modeConfig.isBackMode {
            level = 17
            setupStage(level: 17)
            return
        }

        pickedRoster.append(choice.definition.id)
        level += 1
        setupStage(level: level)
    }

    /// 指定レベルの公式／妄想ステージを構築してバトルを開始する。
    public func setupStage(level targetLevel: Int) {
        let stages = stageListForActivePack()
        guard let stage = stages.first(where: { $0.level == targetLevel })
            ?? (targetLevel >= 1 && targetLevel <= stages.count ? stages[targetLevel - 1] : nil) else {
            setupBattle(width: 5, height: 5)
            return
        }

        self.level = stage.level
        self.currentStage = stage
        self.backgroundTheme = stage.backgroundTheme
        self.board = BoardState(width: stage.boardWidth, height: stage.boardHeight)
        self.turn = 1
        self.currentSide = .player
        self.phase = .battle
        self.abilityStepsThisTurn = 0
        self.abilityChainDepth = 0
        self.graveyardPieces.removeAll()
        self.activeBGMOverride = nil
        self.turnPhaseHistory.removeAll()
        self.actionLogs.removeAll()
        self.battleLogEntries.removeAll()

        // 自軍王城（裏フラグ②時は初期 HP 10 持ち越し）
        let playerKingPos = stage.playerKingPos
        var playerKing = board.spawn(
            definitionId: "official:piece:king_castle",
            side: .player,
            at: playerKingPos,
            repository: pieceRepository
        )
        if modeConfig.backFlagPlayerCastleCarryOver {
            let hp = max(1, carriedPlayerCastleHP ?? 10)
            playerKing.hp = hp
            playerKing.maxHP = max(10, hp)
            if let idx = board.pieces.firstIndex(where: { $0.uid == playerKing.uid }) {
                board.pieces[idx] = playerKing
            }
        }

        // 自軍歩兵一列（5/7筋は y=h-2、9筋は y=6）
        let pawnY = stage.playerPawnRowY
        for x in 0..<stage.boardWidth {
            let p = BoardPos(x: x, y: pawnY)
            if board.piece(at: p) == nil {
                _ = board.spawn(definitionId: "official:piece:pawn", side: .player, at: p, repository: pieceRepository)
            }
        }

        // ドラフト獲得駒を自動配置スロットに配置
        for (pickIdx, defId) in pickedRoster.enumerated() {
            guard let pos = stageRepository.slotPosition(forPickIndex: pickIdx, in: stage) else { continue }
            if board.isInside(pos) && board.piece(at: pos) == nil {
                _ = board.spawn(definitionId: defId, side: .player, at: pos, repository: pieceRepository)
            }
        }

        // 裏ボス「終末」ステージ: 王城直前に「希望」を配置
        if let forced = stage.preStageForcedDraft {
            let hopePos = stageRepository.hopeSlotPosition(in: stage)
            if board.isInside(hopePos) && board.piece(at: hopePos) == nil {
                _ = board.spawn(definitionId: forced, side: .player, at: hopePos, repository: pieceRepository)
            }
        }

        // 敵初期配置（裏フラグ①時は敵王城 HP をレベルに応じて増加）
        for ep in stage.enemyPlacements {
            let pos = BoardPos(x: ep.x, y: ep.y)
            guard board.isInside(pos), board.piece(at: pos) == nil else { continue }
            let spawned = board.spawn(definitionId: ep.pieceId, side: .enemy, at: pos, repository: pieceRepository)
            if modeConfig.backFlagEnemyCastleHP && spawned.definition.isKing {
                if let idx = board.pieces.firstIndex(where: { $0.uid == spawned.uid }) {
                    let boostedHP = spawned.maxHP + stage.level
                    board.pieces[idx].hp = boostedHP
                    board.pieces[idx].maxHP = boostedHP
                }
            }
        }

        emitAudio("BGM", slot: currentBGMTrackID)
        modRuntime.syncPieceState(from: board)
        modRuntime.invokeMatchStart()
        flushModBoardUpdates()
        appendAction("Level \(stage.level)「\(stage.name)」開始")
        AbilityEngine.runBattleStartEvents(in: self)
        if phase == .battle {
            triggerTurnStartHooks(for: .player)
        }
    }

    public func setupBattle(width: Int = 5, height: Int = 5) {
        board = BoardState(width: width, height: height)
        turn = 1
        currentSide = .player
        phase = .battle
        abilityStepsThisTurn = 0
        abilityChainDepth = 0
        graveyardPieces.removeAll()
        activeBGMOverride = nil
        turnPhaseHistory.removeAll()
        actionLogs.removeAll()
        battleLogEntries.removeAll()

        // プレイヤー王城
        _ = board.spawn(definitionId: "king_castle", side: .player, at: BoardPos(x: width / 2, y: height - 1), repository: pieceRepository)
        for item in roster {
            let clamped = BoardPos(x: min(max(0, item.pos.x), width - 1), y: min(max(0, item.pos.y), height - 1))
            if board.piece(at: clamped) == nil {
                _ = board.spawn(definitionId: item.definitionId, side: .player, at: clamped, repository: pieceRepository)
            }
        }

        // 敵編成（Level に応じて段階的に強化）
        _ = board.spawn(definitionId: "king_castle", side: .enemy, at: BoardPos(x: width / 2, y: 0), repository: pieceRepository)
        let frontY = 1
        for x in 0..<width {
            if board.piece(at: BoardPos(x: x, y: frontY)) == nil {
                _ = board.spawn(definitionId: "pawn", side: .enemy, at: BoardPos(x: x, y: frontY), repository: pieceRepository)
            }
        }
        let enemyExtras = ["gold", "bishop", "knight", "rook", "lance", "evil_sword"]
        let extraCount = min(level + 1, width - 1)
        for i in 0..<extraCount {
            let x = i >= width / 2 ? i + 1 : i
            if x < width && board.piece(at: BoardPos(x: x, y: 0)) == nil {
                let defId = enemyExtras[(level + i) % enemyExtras.count]
                _ = board.spawn(definitionId: defId, side: .enemy, at: BoardPos(x: x, y: 0), repository: pieceRepository)
            }
        }

        emitAudio("BGM", slot: currentBGMTrackID)
        modRuntime.syncPieceState(from: board)
        modRuntime.invokeMatchStart()
        flushModBoardUpdates()
        appendAction("Level \(level) 開始")
        AbilityEngine.runBattleStartEvents(in: self)
        if phase == .battle {
            triggerTurnStartHooks(for: .player)
        }
    }

    // MARK: - 合法手列挙

    public func legalMoves(
        for piece: PieceInstance,
        isManualPlayerAction: Bool = false,
        isAutoMove: Bool = false
    ) -> [MoveOption] {
        let def = pieceRepository.definition(for: piece.definitionId)
        if !isAutoMove && def.isManualMoveDisabled { return [] }
        if def.isKing { return [] }

        // 能動ターゲット能力（十三 / 洗脳 等）
        if def.hasActiveTargetAbility && !isAutoMove {
            guard let activeAb = def.abilities.first(where: { $0.trigger == "onActiveTarget" }) else {
                return []
            }
            if activeAb.boolParam("oncePerBattle") && piece.customState["_usedOnce"] == "1" {
                return []
            }
            let kingCost = activeAb.intParam("costAllyKingHP") ?? 0
            if kingCost > 0 {
                guard let allyKing = board.pieces.first(where: { $0.side == piece.side && $0.definition.isKing }),
                      allyKing.hp > kingCost else {
                    return []
                }
            }
            let excludeKing = activeAb.boolParam("excludeKing")
            let isConvert = activeAb.stringParam("eventId") == "sennou_convert"
            return board.pieces.compactMap { target in
                guard target.side != piece.side else { return nil }
                if excludeKing && target.definition.isKing { return nil }
                if isConvert && (target.resistances.contains(.effectImmune) || target.resistances.contains(.transformImmune)) {
                    return nil
                }
                if isManualPlayerAction && target.resistances.contains(.manualAttackBlocked) {
                    return nil
                }
                return MoveOption(from: piece.pos, to: target.pos, isAttack: true)
            }
        }

        var result: [MoveOption] = []
        var visited: Set<BoardPos> = []

        func tryAddTarget(_ targetPos: BoardPos) -> Bool {
            guard board.isInside(targetPos), !visited.contains(targetPos) else { return false }
            visited.insert(targetPos)
            if let occupant = board.piece(at: targetPos) {
                if occupant.definition.isStepOnTrap {
                    result.append(MoveOption(from: piece.pos, to: targetPos, isAttack: false))
                    return true
                }
                if occupant.side != piece.side {
                    // 五条は直接攻撃不可（移動後の周囲1マス破壊＋99ダメージで攻撃）
                    if def.id == "official:piece:gojou" {
                        return true
                    }
                    // 特定対象への攻撃禁止パッシブ（豚兵 / 紅豚 -> 魔女）
                    if def.abilities.contains(where: {
                        $0.trigger == "passive" && $0.kind == "blockAttackTarget"
                            && $0.stringParam("blockedName") == occupant.definition.displayName
                    }) {
                        return true
                    }
                    // プレイヤー手動操作時は manualAttackBlocked（帯子・魔性）を攻撃対象にできない
                    if isManualPlayerAction && occupant.resistances.contains(.manualAttackBlocked) {
                        return true
                    }
                    result.append(MoveOption(from: piece.pos, to: targetPos, isAttack: true))
                }
                return true
            } else {
                result.append(MoveOption(from: piece.pos, to: targetPos, isAttack: false))
                return false
            }
        }

        // フィールド上のどこにでも移動可能（五条・刺客など）
        if def.canMoveAnywhere {
            for y in 0..<board.height {
                for x in 0..<board.width {
                    let target = BoardPos(x: x, y: y)
                    if target == piece.pos { continue }
                    _ = tryAddTarget(target)
                }
            }
            return result
        }

        let isEnemy = piece.side == .enemy
        // 通常ステップ移動（敵軍は上下左右を 180° 回転）
        for off in def.moves {
            let dx = isEnemy ? -off.dx : off.dx
            let dy = isEnemy ? -off.dy : off.dy
            let targetPos = BoardPos(x: piece.pos.x + dx, y: piece.pos.y + dy)
            _ = tryAddTarget(targetPos)
        }

        // 直線スライディング移動（遮蔽駒で停止）
        for dir in def.slideDirections {
            let ux = isEnemy ? -dir.dx : dir.dx
            let uy = isEnemy ? -dir.dy : dir.dy
            var cx = piece.pos.x + ux
            var cy = piece.pos.y + uy
            while board.isInside(BoardPos(x: cx, y: cy)) {
                let targetPos = BoardPos(x: cx, y: cy)
                let blocked = tryAddTarget(targetPos)
                if blocked { break }
                cx += ux
                cy += uy
            }
        }

        return result
    }

    public func allLegalMoves(for side: Side) -> [MoveOption] {
        board.pieces
            .filter { $0.side == side }
            .sorted { ($0.pos.y, $0.pos.x, $0.uid) < ($1.pos.y, $1.pos.x, $1.uid) }
            .flatMap { legalMoves(for: $0, isManualPlayerAction: false, isAutoMove: false) }
    }

    // MARK: - 敵攻撃圏 & 警告マス算出（docs/11 §6 / 用途A・B ⚠️表示）

    /// 現在の盤面上で全敵駒（手動・自動移動駒含む）が次ターン到達・攻撃可能なマス集合。
    public var enemyThreatenedPositions: Set<BoardPos> {
        enemyThreatenedPositions(vacating: nil)
    }

    /// 選択中の自駒 `vacatedPos` が離れた後に貫通する敵スライド駒の射程も考慮した敵攻撃圏を返す。
    public func enemyThreatenedPositions(vacating vacatedPos: BoardPos?) -> Set<BoardPos> {
        let originalBoard = self.board
        defer { self.board = originalBoard }

        if let vacatedPos, let piece = board.piece(at: vacatedPos) {
            self.board.remove(uid: piece.uid)
        }

        var threatened: Set<BoardPos> = []
        let enemies = self.board.pieces.filter { $0.side == .enemy }
        for enemy in enemies {
            let moves = legalMoves(for: enemy, isManualPlayerAction: false, isAutoMove: true)
            for move in moves {
                threatened.insert(move.to)
            }
        }
        return threatened
    }

    /// 用途B: 地雷・毒沼・トラップ・時限警告マスの常時 ⚠️ 表示対象座標集合。
    public var warningTilePositions: Set<BoardPos> {
        var result: Set<BoardPos> = []
        for (key, _) in board.tileStatuses {
            let parts = key.split(separator: ",")
            if parts.count == 2, let x = Int(parts[0]), let y = Int(parts[1]) {
                let pos = BoardPos(x: x, y: y)
                if board.isInside(pos) {
                    result.insert(pos)
                }
            }
        }
        for piece in board.pieces where piece.side == .enemy && piece.definitionId == "official:piece:jirai" {
            result.insert(piece.pos)
        }
        return result
    }

    // MARK: - 行動実行

    @discardableResult
    public func executeMove(from: BoardPos, to: BoardPos) -> Bool {
        guard phase == .battle,
              let idx = board.pieces.firstIndex(where: { $0.pos == from }),
              board.pieces[idx].side == currentSide else {
            return false
        }
        let mover = board.pieces[idx]
        let isManualPlayer = (currentSide == .player)
        let moves = legalMoves(for: mover, isManualPlayerAction: isManualPlayer, isAutoMove: false)
        guard moves.contains(where: { $0.to == to }) else { return false }

        modRuntime.syncPieceState(from: board)

        if mover.definition.hasActiveTargetAbility {
            let ok = AbilityEngine.executeActiveTargetAbility(sourceUid: mover.uid, targetPos: to, in: self)
            if !ok {
                flushModBoardUpdates()
                return false
            }
            checkMatchEndAfterAction(lastAttackerSide: mover.side, lastDefenderSide: mover.side.opposite)
            if phase != .battle {
                flushModBoardUpdates()
                totalMoves += 1
                return true
            }
        } else if let target = board.piece(at: to), target.side != mover.side, !target.definition.isStepOnTrap {
            let result = AbilityEngine.resolveDirectAttack(
                attackerUid: mover.uid,
                targetUid: target.uid,
                to: to,
                in: self,
                isManualPlayer: isManualPlayer,
                isSecondAutoMove: false
            )
            if !result.executed {
                flushModBoardUpdates()
                return false
            }
            checkMatchEndAfterAction(lastAttackerSide: mover.side, lastDefenderSide: target.side)
            if phase != .battle {
                flushModBoardUpdates()
                totalMoves += 1
                return true
            }
        } else {
            board.pieces[idx].pos = to
            emitAudio("SE", slot: "se_move")
            modRuntime.invokeMove(piece: board.pieces[idx], from: from, to: to)
            appendAction("\(mover.definition.displayName)が移動した", side: mover.side)

            if let tile = board.tileStatus(at: to), tile.name == "毒沼" {
                _ = AbilityEngine.applyDestroyEffect(source: nil, targetUid: mover.uid, suppressOnDeath: false, ignoreResistances: false, in: self)
            } else {
                AbilityEngine.triggerOnStepOnEffects(moverUid: mover.uid, at: to, in: self)
                if let moved = board.piece(uid: mover.uid) {
                    AbilityEngine.triggerAfterMoveEffects(piece: moved, from: from, in: self)
                }
            }
            checkMatchEndAfterAction(lastAttackerSide: mover.side, lastDefenderSide: mover.side.opposite)
            if phase != .battle {
                flushModBoardUpdates()
                totalMoves += 1
                return true
            }
        }

        // 正式成り置換（promotesTo / promotionChain / onPromote に従う、赤文字フラグ連動）
        if let updated = board.piece(uid: mover.uid) {
            let reachedEnd = (updated.side == .player && updated.pos.y == 0)
                || (updated.side == .enemy && updated.pos.y == board.height - 1)
            let hasPromoteAction = updated.definition.promotesTo != nil
                || updated.definition.promoteCausesDeath
                || updated.definition.abilities.contains(where: { $0.trigger == "onPromote" })
            if reachedEnd && hasPromoteAction {
                _ = AbilityEngine.promotePiece(uid: updated.uid, in: self)
                checkMatchEndAfterAction(lastAttackerSide: updated.side, lastDefenderSide: updated.side.opposite)
                if phase != .battle {
                    flushModBoardUpdates()
                    totalMoves += 1
                    return true
                }
            }
        }

        modRuntime.invokeTurnEnd(piece: mover)
        flushModBoardUpdates()
        totalMoves += 1
        advanceTurn()
        return true
    }

    public func passTurn() {
        guard phase == .battle else { return }
        emitAudio("SE", slot: "se_move")
        appendAction("\(sideLabel(currentSide))がパスした", side: currentSide)
        totalMoves += 1
        advanceTurn()
    }

    public func resign() {
        guard phase == .battle else { return }
        appendAction("投了しました", side: .player)
        handleMatchEnd(winner: .enemy)
    }

    @discardableResult
    public func retryCurrentStage() -> Bool {
        guard phase == .defeat, hasUnlimitedRetry else { return false }
        if isUsingAutoDraftSlots {
            setupStage(level: level)
        } else {
            setupBattle(width: board.width, height: board.height)
        }
        appendAction("凶真の効果でLevel \(level)に再挑戦！", side: .player)
        return true
    }

    public func performAITurnIfNeeded() {
        guard phase == .battle, currentSide == .enemy else { return }
        if let chosen = SimpleAI.chooseMove(in: self, side: .enemy) {
            executeMove(from: chosen.from, to: chosen.to)
        } else {
            passTurn()
        }
    }

    public func placeDraftPiece(at pos: BoardPos) {
        guard phase == .draft, let choice = selectedDraftChoice else { return }
        if isUsingAutoDraftSlots {
            confirmAutoDraftChoice(choice)
            return
        }
        guard pos.x >= 0 && pos.x < board.width && pos.y >= board.height - 2 && pos.y < board.height else { return }
        guard !roster.contains(where: { $0.pos == pos }) else { return }
        guard !(pos.x == board.width / 2 && pos.y == board.height - 1) else { return }

        roster.append((choice.definition.id, pos))
        selectedDraftChoice = nil
        draftChoices.removeAll()
        level += 1
        setupBattle(width: board.width, height: board.height)
    }

    // MARK: - 勝敗判定 & 強制勝敗

    public func checkMatchEndAfterAction(lastAttackerSide: Side, lastDefenderSide: Side) {
        guard phase == .battle else { return }
        if isDefeated(side: .enemy) {
            handleMatchEnd(winner: .player)
        } else if isDefeated(side: .player) {
            handleMatchEnd(winner: .enemy)
        }
    }

    public func forceVictory(reason: String) {
        guard phase == .battle else { return }
        appendAction(reason, side: .player)
        handleMatchEnd(winner: .player)
    }

    public func forceDefeat(reason: String) {
        guard phase == .battle else { return }
        appendAction(reason, side: .enemy)
        handleMatchEnd(winner: .enemy)
    }

    private func isDefeated(side: Side) -> Bool {
        // Lv17「終末」のように敵全滅が勝利条件のステージ
        if side == .enemy && currentStage?.clearRequiresAllEnemiesDestroyed == true {
            return !board.pieces.contains { $0.side == .enemy }
        }
        let hasKing = board.pieces.contains { $0.side == side && $0.definition.isKing }
        let hasNonKing = board.pieces.contains {
            $0.side == side && !$0.definition.isKing && !$0.definition.loseIfOnlySurvivor
        }
        return !hasKing || !hasNonKing
    }

    // MARK: - ターン進行（docs/03 & docs/11: 自手番 → 敵自動 → 自自動 → 相手手番）

    private func advanceTurn() {
        guard phase == .battle else { return }

        if currentSide == .player {
            turnPhaseHistory.append("playerMove")
            // 敵自動駒フェーズ
            turnPhaseHistory.append("enemyAuto")
            AbilityEngine.runAutoMovePhase(for: .enemy, in: self)
            guard phase == .battle else { return }
            // 自軍自動駒フェーズ
            turnPhaseHistory.append("playerAuto")
            AbilityEngine.runAutoMovePhase(for: .player, in: self)
            guard phase == .battle else { return }

            currentSide = .enemy
            triggerTurnStartHooks(for: .enemy)
        } else {
            turnPhaseHistory.append("enemyMove")
            AbilityEngine.runTurnEndEvents(in: self)
            guard phase == .battle else { return }

            currentSide = .player
            turn += 1
            abilityStepsThisTurn = 0
            board.tickTileStatuses()
            AbilityEngine.runTurnStartEvents(in: self)
            guard phase == .battle else { return }
            triggerTurnStartHooks(for: .player)
        }
    }

    /// テスト用: 指定ターンへ直接進めてターン開始イベントを実行する。
    public func advanceToTurnForTesting(_ targetTurn: Int) {
        self.turn = targetTurn
        self.abilityStepsThisTurn = 0
        AbilityEngine.runTurnStartEvents(in: self)
    }

    private func triggerTurnStartHooks(for side: Side) {
        modRuntime.syncPieceState(from: board)
        for piece in board.pieces where piece.side == side {
            modRuntime.invokeTurnStart(piece: piece)
        }
        flushModBoardUpdates()
    }

    private func flushModBoardUpdates() {
        modRuntime.applyPieceState(to: &board)
        for (pos, status, turns) in modRuntime.drainTileStatuses() {
            board.setTileStatus(status, at: pos, turns: turns)
        }
        for (k, v) in modRuntime.drainFieldEffects() {
            board.fieldEffects[k] = v
        }
    }

    private func handleMatchEnd(winner: Side) {
        if winner == .player {
            emitAudio("BGM", slot: "bgm_victory")
            if modeConfig.backFlagPlayerCastleCarryOver,
               let playerKing = board.pieces.first(where: { $0.side == .player && $0.definition.isKing }) {
                carriedPlayerCastleHP = max(1, playerKing.hp)
            }

            if isUsingAutoDraftSlots {
                let stages = stageListForActivePack()
                let maxLevel = modeConfig.stagePack == .official
                    ? modeConfig.maxOfficialLevel
                    : (stages.last?.level ?? level)
                if level >= maxLevel {
                    appendAction("完全クリア！おめでとうございます！", side: .player)
                    phase = .victory
                    emitAudio("BGM", slot: "bgm_credits")
                    onCompleteVictory?()
                    return
                }

                pendingPickIndex = level
                appendAction("勝利！次の駒を選択してください", side: .player)
                draftChoices = DraftSystem.rollChoices(
                    pickIndex: pendingPickIndex,
                    completedLevel: level,
                    config: modeConfig,
                    seed: rng.next(),
                    repository: pieceRepository,
                    ownedPieceIds: Set(pickedRoster)
                )
                selectedDraftChoice = draftChoices.first
                phase = .draft
                onDraftTransition?()
                return
            }

            appendAction("勝利！ドラフトを選択してください", side: .player)
            draftChoices = DraftSystem.rollChoices(count: 3, seed: UInt64(level * 1337 + totalMoves * 31 + 7))
            selectedDraftChoice = draftChoices.first
            phase = .draft
            onDraftTransition?()
        } else {
            emitAudio("BGM", slot: "bgm_defeat")
            appendAction("敗北…", side: .enemy)
            phase = .defeat
            onDefeatCleanup?()
        }
    }

    // MARK: - 途中保存 / 復元（docs/10 準拠）

    public func makeMidRunSave(activeModPackIDs: [String] = []) -> MidRunSaveData {
        let phaseKey: String
        switch phase {
        case .draft: phaseKey = "draft"
        case .battle: phaseKey = currentSide == .player ? "playerTurn" : "enemyTurn"
        default: phaseKey = "playerTurn"
        }
        return MidRunSaveData(
            savedAtISO8601: SaveManager.isoNow(),
            runConfig: modeConfig,
            activeModPackIDs: activeModPackIDs,
            rngState: rng.state,
            activeSeed: activeSeed,
            stageLevel: level,
            turnCount: turn,
            totalMoveCount: totalMoves,
            phase: phaseKey,
            currentSide: currentSide,
            boardState: board,
            playerKingCarryHP: carriedPlayerCastleHP,
            pickedRoster: pickedRoster,
            pendingPickIndex: pendingPickIndex,
            isUsingAutoDraftSlots: isUsingAutoDraftSlots,
            currentDraftChoiceIDs: draftChoices.map { $0.definition.id },
            activeBGMTrackID: currentBGMTrackID,
            activeBGMOverride: activeBGMOverride,
            battleLogTail: Array(actionLogs.suffix(100)),
            battleLogEntries: Array(battleLogEntries.suffix(100))
        )
    }

    public func restore(from save: MidRunSaveData) {
        self.modeConfig = save.runConfig
        self.activeSeed = save.activeSeed
        self.rng = SeededPRNG(seed: 1)
        self.rng.state = save.rngState
        self.level = save.stageLevel
        self.turn = save.turnCount
        self.totalMoves = save.totalMoveCount
        self.currentSide = save.currentSide
        self.board = save.boardState
        self.carriedPlayerCastleHP = save.playerKingCarryHP
        self.pickedRoster = save.pickedRoster
        self.pendingPickIndex = save.pendingPickIndex
        self.isUsingAutoDraftSlots = save.isUsingAutoDraftSlots
        self.activeBGMOverride = save.activeBGMOverride
        self.actionLogs = save.battleLogTail
        if let savedEntries = save.battleLogEntries {
            self.battleLogEntries = savedEntries
        } else {
            self.battleLogEntries = save.battleLogTail.map { line in
                BattleLogEntry(text: line, side: Self.inferSide(from: line))
            }
        }
        self.currentStage = stageListForActivePack().first(where: { $0.level == save.stageLevel })
        self.backgroundTheme = currentStage?.backgroundTheme ?? .pinkMagenta
        self.draftChoices = save.currentDraftChoiceIDs.compactMap { id in
            pieceRepository.findDefinition(for: id).map { DraftChoice(definition: $0) }
        }
        self.selectedDraftChoice = draftChoices.first
        self.phase = save.phase == "draft" ? .draft : .battle
        emitAudio("BGM", slot: currentBGMTrackID)
    }

    private func stageListForActivePack() -> [StageDefinition] {
        stageRepository.stages(for: modeConfig.stagePack)
    }

    private func sideLabel(_ side: Side) -> String {
        side == .player ? "自軍" : "敵"
    }

    private static func inferSide(from msg: String) -> Side? {
        if msg.hasPrefix("自軍") { return .player }
        if msg.hasPrefix("敵") { return .enemy }
        return nil
    }

    private func appendAction(_ msg: String, side: Side? = nil) {
        let resolvedSide = side ?? Self.inferSide(from: msg)
        actionLogs.append(msg)
        battleLogEntries.append(BattleLogEntry(text: msg, side: resolvedSide))
        if actionLogs.count > 200 {
            actionLogs.removeFirst(actionLogs.count - 200)
        }
        if battleLogEntries.count > 200 {
            battleLogEntries.removeFirst(battleLogEntries.count - 200)
        }
    }
}
