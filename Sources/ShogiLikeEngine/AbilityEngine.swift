import Foundation

/// バトル中の BGM 変更オーバーライド状態（後勝ち・破壊後維持・次ステージでリセット）。
public struct BGMOverride: Codable, Equatable, Sendable {
    public let trackId: String
    public let sourcePieceId: String
    public let appliedAtTurn: Int

    public init(trackId: String, sourcePieceId: String, appliedAtTurn: Int) {
        self.trackId = trackId
        self.sourcePieceId = sourcePieceId
        self.appliedAtTurn = appliedAtTurn
    }
}

/// 同一フェーズに複数自動駒が存在する場合の走査順（`docs/11` 未確定事項のため差し替え可能に設計）。
public enum AutoMoveScanOrder: String, Codable, Sendable {
    case topToBottomLeftToRight
    case topToBottomRightToLeft
}

/// 自動移動駒の行動分類。
public enum AutoMoveKind: Equatable, Sendable {
    case none
    case random(times: Int)
    case detectEnemy(times: Int, excludesKing: Bool)
    case forwardOnly
}

/// 直接攻撃解決の最終結果。
public struct DirectAttackResult: Equatable, Sendable {
    public let executed: Bool
    public let evaded: Bool
    public let damageDealt: Int
    public let destroyedTarget: Bool
    public let destroyedByEffect: Bool
    public let attackerMoved: Bool

    public init(
        executed: Bool,
        evaded: Bool,
        damageDealt: Int,
        destroyedTarget: Bool,
        destroyedByEffect: Bool,
        attackerMoved: Bool
    ) {
        self.executed = executed
        self.evaded = evaded
        self.damageDealt = damageDealt
        self.destroyedTarget = destroyedTarget
        self.destroyedByEffect = destroyedByEffect
        self.attackerMoved = attackerMoved
    }
}

/// `docs/04_ABILITY_ENGINE_SPEC.md`・`docs/05`・`docs/11`・`docs/12` 準拠の純 Swift 能力解決エンジン。
public enum AbilityEngine {
    /// 無限ループ・連鎖暴走ガード（`docs/16` 準拠）。
    public static let maxAbilityStepsPerTurn = 512

    /// 周囲8マスの固定走査順（ハッシュランダム化排除）。
    private static let around1Offsets: [BoardPos] = [
        BoardPos(x: -1, y: -1), BoardPos(x: 0, y: -1), BoardPos(x: 1, y: -1),
        BoardPos(x: -1, y: 0),                         BoardPos(x: 1, y: 0),
        BoardPos(x: -1, y: 1),  BoardPos(x: 0, y: 1),  BoardPos(x: 1, y: 1)
    ]

    /// 攻撃時破壊効果を持つ駒 ID（SimpleAI からも共有参照）。
    public static let destroyOnAttackIds: Set<String> = [
        "official:piece:evil_sword",
        "official:piece:seima",
        "official:piece:dokuryuu",
        "official:piece:majuu",
        "official:piece:shinjuu"
    ]

    /// 通常ダメージが 0 でも有効となる攻撃時効果（破壊・変化など）を持つ駒かどうか。
    public static func hasNonDamageAttackEffect(for piece: PieceInstance) -> Bool {
        destroyOnAttackIds.contains(piece.definitionId)
    }

    /// `一撃` のログ表記ダメージ（`Int32.max`）。
    public static let ichigekiDamageValue = Int(Int32.max)

    // MARK: - ステップ上限ガード

    @discardableResult
    public static func consumeAbilityStep(in engine: BattleEngine, context: String) -> Bool {
        if engine.abilityStepsThisTurn >= maxAbilityStepsPerTurn {
            engine.appendLog("能力解決ステップ上限(\(maxAbilityStepsPerTurn))に到達したため中断: \(context)")
            return false
        }
        engine.abilityStepsThisTurn += 1
        return true
    }

    // MARK: - 共通ダメージ計算（BattleEngine / SimpleAI 共通）

    public static func computeAttackDamage(
        attacker: PieceInstance,
        target: PieceInstance,
        stageLevel: Int,
        ignoreDefenseOverride: Bool = false
    ) -> Int {
        let atkDef = attacker.definition
        let tgtDef = target.definition

        // 聖龍: 歩兵を除く本将棋の駒からの攻撃で即死
        if target.definitionId == "official:piece:seiryuu" && atkDef.isHonshogiNonPawn {
            return max(target.hp, 999)
        }
        // 聖龍 / 神龍: 歩兵を除く本将棋の駒へダメージ不可
        if (attacker.definitionId == "official:piece:seiryuu" || attacker.definitionId == "official:piece:shinryuu")
            && tgtDef.isHonshogiNonPawn {
            return 0
        }

        // Lv14 魔王ステージ隠し特効: 邪剣/逝魔は邪徒・使徒を除く敵ダメージ無効
        if stageLevel == 14
            && (target.definitionId == "official:piece:evil_sword" || target.definitionId == "official:piece:seima")
            && target.side == .player && attacker.side == .enemy
            && attacker.definitionId != "official:piece:jato"
            && attacker.definitionId != "official:piece:shito" {
            return 0
        }

        // Lv15 聖帝ステージ隠し特効: 聖剣/月空は聖徒・使徒・聖帝を除く敵ダメージ無効
        if stageLevel == 15
            && (target.definitionId == "official:piece:seiken" || target.definitionId == "official:piece:gekkou")
            && target.side == .player && attacker.side == .enemy
            && attacker.definitionId != "official:piece:seito"
            && attacker.definitionId != "official:piece:shito"
            && attacker.definitionId != "official:piece:seitei" {
            return 0
        }

        // 一撃（防御・耐性無視）
        if attacker.resistances.contains(.ignoreDefAndRes) {
            return ichigekiDamageValue
        }

        // ダメージ無効
        if target.resistances.contains(.damageImmune) {
            return 0
        }

        // 防御無視
        if ignoreDefenseOverride || attacker.resistances.contains(.ignoreDefense) {
            return attacker.atkIsInfinity ? ichigekiDamageValue : max(0, attacker.atk)
        }

        // 防御力 ∞ に対する有限攻撃力は 0
        if target.defIsInfinity && !attacker.atkIsInfinity {
            return 0
        }
        if attacker.atkIsInfinity {
            return ichigekiDamageValue
        }

        return max(0, attacker.atk - target.def)
    }

    // MARK: - 7段階解決順序（docs/04 準拠）

    public static func resolveDirectAttack(
        attackerUid: Int,
        targetUid: Int,
        to: BoardPos,
        in engine: BattleEngine,
        isManualPlayer: Bool,
        isSecondAutoMove: Bool = false
    ) -> DirectAttackResult {
        guard let attackerIdx = engine.board.pieces.firstIndex(where: { $0.uid == attackerUid }),
              let targetIdx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) else {
            return DirectAttackResult(executed: false, evaded: false, damageDealt: 0, destroyedTarget: false, destroyedByEffect: false, attackerMoved: false)
        }
        let attacker = engine.board.pieces[attackerIdx]
        let target = engine.board.pieces[targetIdx]
        let originalFrom = attacker.pos

        // 1. 対象選択可能性チェック
        if isManualPlayer && target.resistances.contains(.manualAttackBlocked) {
            engine.emitVFX("blocked", at: target.pos, label: "手動攻撃不可")
            engine.emitAudio("SE", slot: "se_blocked")
            return DirectAttackResult(executed: false, evaded: false, damageDealt: 0, destroyedTarget: false, destroyedByEffect: false, attackerMoved: false)
        }

        // 2. 回避判定（空蝉）
        let ignoresAll = attacker.resistances.contains(.ignoreDefAndRes)
        let ignoresEvasion = ignoresAll || attacker.resistances.contains(.ignoreEvasion)
        if target.resistances.contains(.evasion) && !ignoresEvasion {
            if let escapePos = firstEmptyAround(target.pos, in: engine.board) {
                engine.board.pieces[targetIdx].pos = escapePos
                engine.emitVFX("evade", at: escapePos, label: "回避")
                engine.emitAudio("SE", slot: "se_evade")
                engine.appendLog("\(target.definition.displayName) は (\(escapePos.x),\(escapePos.y)) へ回避した！")
                return DirectAttackResult(executed: true, evaded: true, damageDealt: 0, destroyedTarget: false, destroyedByEffect: false, attackerMoved: false)
            } else {
                // 周囲が全て埋まっている場合は攻撃自体を成立させない
                engine.appendLog("\(target.definition.displayName) への攻撃は回避不能空き無しで不成立")
                return DirectAttackResult(executed: false, evaded: true, damageDealt: 0, destroyedTarget: false, destroyedByEffect: false, attackerMoved: false)
            }
        }

        // 3. ダメージ計算と Mod フック
        let baseDamage = computeAttackDamage(attacker: attacker, target: target, stageLevel: engine.level)
        let afterAtk = engine.modRuntime.invokeAttack(attacker: attacker, target: target, baseDamage: baseDamage)
        let finalDamage = ignoresAll
            ? afterAtk
            : engine.modRuntime.invokeTakeDamage(target: target, attacker: attacker, damage: afterAtk)

        var destroyedByNormal = false
        var destroyedByEffect = false

        if ignoresAll {
            engine.board.pieces[targetIdx].hp = 0
            destroyedByNormal = true
            engine.emitVFX("beam_cyan_white", at: target.pos, label: "2147483647")
            engine.emitAudio("SE", slot: "se_beam_fire")
            engine.appendLog("\(sideLabel(attacker.side))\(attacker.definition.displayName) → \(target.definition.displayName) に \(finalDamage) ダメージ", side: attacker.side)
        } else if finalDamage == 0 {
            engine.emitVFX("attack_hit", at: target.pos, label: "0")
            engine.emitAudio("SE", slot: "se_attack_hit")
            engine.appendLog("\(sideLabel(attacker.side))\(attacker.definition.displayName) → \(target.definition.displayName) に 0 ダメージ", side: attacker.side)
        } else if target.hpIsInfinity {
            engine.emitVFX("attack_hit", at: target.pos, label: "∞")
            engine.emitAudio("SE", slot: "se_attack_hit")
            engine.appendLog("\(sideLabel(attacker.side))\(attacker.definition.displayName) → \(target.definition.displayName) は耐えた（HP ∞）", side: attacker.side)
        } else {
            let beforeHP = engine.board.pieces[targetIdx].hp
            var nextHP = beforeHP - finalDamage
            // 4. 食いしばり判定（回数制限なし）
            if nextHP <= 0 && beforeHP >= 2 && target.resistances.contains(.guts) {
                nextHP = 1
                engine.emitVFX("guts", at: target.pos, label: "食いしばり")
                engine.emitAudio("SE", slot: "se_guts")
                engine.appendLog("\(target.definition.displayName) は食いしばった！（HP 1）", side: target.side)
            } else {
                engine.emitVFX("attack_hit", at: target.pos, label: "-\(finalDamage)")
                engine.emitAudio("SE", slot: "se_attack_hit")
            }
            engine.board.pieces[targetIdx].hp = nextHP
            engine.appendLog("\(sideLabel(attacker.side))\(attacker.definition.displayName) → \(target.definition.displayName) に \(finalDamage) ダメージ", side: attacker.side)
            destroyedByNormal = nextHP <= 0
        }

        // 5. 攻撃時破壊効果（対象がまだ生きている場合。破壊効果撃破では攻撃側は移動しない）
        let hasDestroyOnAttack = destroyOnAttackIds.contains(attacker.definitionId)
        if !destroyedByNormal && hasDestroyOnAttack && engine.board.piece(uid: targetUid) != nil {
            let suppress = ignoresAll || attacker.resistances.contains(.suppressOnDeath)
            destroyedByEffect = applyDestroyEffect(
                source: attacker,
                targetUid: targetUid,
                suppressOnDeath: suppress,
                ignoreResistances: false,
                in: engine
            )
        }

        // 6. 通常攻撃で撃破した場合の死亡時効果
        if destroyedByNormal {
            let suppress = ignoresAll || attacker.resistances.contains(.suppressOnDeath)
            handleDestruction(deadUid: targetUid, killer: attacker, suppressOnDeath: suppress, emitDestroyVFX: true, in: engine)
        }

        // 7. 移動確定 & 移動後効果（破壊効果撃破の場合は攻撃側は移動しない）
        var attackerMoved = false
        let didDestroy = destroyedByNormal || destroyedByEffect
        if destroyedByNormal && !destroyedByEffect,
           let newAtkIdx = engine.board.pieces.firstIndex(where: { $0.uid == attackerUid }) {
            engine.board.pieces[newAtkIdx].pos = to
            attackerMoved = true
            // 毒沼マス進入判定
            if let tile = engine.board.tileStatus(at: to), tile.name == "毒沼" {
                _ = applyDestroyEffect(source: nil, targetUid: attackerUid, suppressOnDeath: false, ignoreResistances: false, in: engine)
            }
        }

        if attackerMoved && !isSecondAutoMove,
           let movedPiece = engine.board.piece(uid: attackerUid) {
            triggerAfterMoveEffects(piece: movedPiece, from: originalFrom, in: engine)
        }

        return DirectAttackResult(
            executed: true,
            evaded: false,
            damageDealt: finalDamage,
            destroyedTarget: didDestroy,
            destroyedByEffect: destroyedByEffect,
            attackerMoved: attackerMoved
        )
    }

    // MARK: - 汎用効果（ダメージ効果・破壊・変化・成らせる・成り）

    /// ダメージ効果（能力由来だが通常攻撃扱い：`effectImmune` 貫通、`damageImmune` で 0、`guts` 適用）。
    @discardableResult
    public static func applyDamageEffect(
        source: PieceInstance?,
        targetUid: Int,
        damage: Int,
        ignoreDefense: Bool = true,
        hitsKing: Bool = true,
        suppressOnDeath: Bool = false,
        vfxProfile: String? = nil,
        in engine: BattleEngine
    ) -> Bool {
        guard consumeAbilityStep(in: engine, context: "applyDamageEffect") else { return false }
        guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) else { return false }
        let target = engine.board.pieces[idx]

        if target.definition.isKing && !hitsKing {
            return false
        }

        // 回避判定（空蝉）
        let ignoresEvasion = source?.resistances.contains(.ignoreEvasion) == true
            || source?.resistances.contains(.ignoreDefAndRes) == true
        if target.resistances.contains(.evasion) && !ignoresEvasion {
            if let escapePos = firstEmptyAround(target.pos, in: engine.board) {
                engine.board.pieces[idx].pos = escapePos
                engine.emitVFX("evade", at: escapePos, label: "回避")
                engine.emitAudio("SE", slot: "se_evade")
                return false
            }
            return false
        }

        let finalDamage: Int
        if target.resistances.contains(.damageImmune) {
            finalDamage = 0
        } else if ignoreDefense {
            finalDamage = max(0, damage)
        } else if target.defIsInfinity {
            finalDamage = 0
        } else {
            finalDamage = max(0, damage - target.def)
        }

        if let vfx = vfxProfile {
            engine.emitVFX(vfx, at: target.pos, label: "\(finalDamage)")
            if vfx.contains("beam") {
                engine.emitAudio("SE", slot: "se_beam_fire")
            }
        } else {
            engine.emitVFX("attack_hit", at: target.pos, label: "-\(finalDamage)")
            engine.emitAudio("SE", slot: "se_attack_hit")
        }

        if finalDamage == 0 || target.hpIsInfinity {
            engine.appendLog("\(source?.definition.displayName ?? "効果") → \(target.definition.displayName) に \(target.hpIsInfinity ? "∞" : "0") ダメージ", side: source?.side)
            return false
        }

        let beforeHP = engine.board.pieces[idx].hp
        var nextHP = beforeHP - finalDamage
        if nextHP <= 0 && beforeHP >= 2 && target.resistances.contains(.guts) {
            nextHP = 1
            engine.emitVFX("guts", at: target.pos, label: "食いしばり")
            engine.emitAudio("SE", slot: "se_guts")
            engine.appendLog("\(target.definition.displayName) は食いしばった！（HP 1）", side: target.side)
        }
        engine.board.pieces[idx].hp = nextHP
        engine.appendLog("\(source?.definition.displayName ?? "効果") → \(target.definition.displayName) に \(finalDamage) ダメージ", side: source?.side)

        if nextHP <= 0 {
            handleDestruction(deadUid: targetUid, killer: source, suppressOnDeath: suppressOnDeath, emitDestroyVFX: true, in: engine)
            return true
        }
        return false
    }

    /// 破壊効果（`destroyImmune` / `effectImmune` で無効、`guts` は貫通、発動元は移動しない）。
    @discardableResult
    public static func applyDestroyEffect(
        source: PieceInstance?,
        targetUid: Int,
        suppressOnDeath: Bool = false,
        ignoreResistances: Bool = false,
        in engine: BattleEngine
    ) -> Bool {
        guard consumeAbilityStep(in: engine, context: "applyDestroyEffect") else { return false }
        guard let target = engine.board.piece(uid: targetUid) else { return false }

        if !ignoreResistances {
            // Lv14 魔王ステージ特効: 邪剣は魔王含む敵破壊無効、逝魔は魔王以外の破壊無効
            if engine.level == 14 && target.side == .player && source?.side == .enemy {
                if target.definitionId == "official:piece:evil_sword" {
                    return false
                }
                if target.definitionId == "official:piece:seima" && source?.definitionId != "official:piece:maou" {
                    return false
                }
            }
            if target.resistances.contains(.destroyImmune) || target.resistances.contains(.effectImmune) {
                return false
            }
        }

        engine.emitVFX("destroy", at: target.pos, label: "破壊")
        engine.emitAudio("SE", slot: "se_destroy")
        handleDestruction(deadUid: targetUid, killer: source, suppressOnDeath: suppressOnDeath, emitDestroyVFX: false, in: engine)
        return true
    }

    /// 変化効果（`transformImmune` / `effectImmune` で無効、旧ステータスは引き継がない）。
    @discardableResult
    public static func applyTransformEffect(
        source: PieceInstance?,
        targetUid: Int,
        intoDefinitionId: String,
        newSide: Side? = nil,
        in engine: BattleEngine
    ) -> Bool {
        guard consumeAbilityStep(in: engine, context: "applyTransformEffect") else { return false }
        guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) else { return false }
        let target = engine.board.pieces[idx]

        if target.resistances.contains(.transformImmune) || target.resistances.contains(.effectImmune) {
            return false
        }

        let newDef = engine.pieceRepository.definition(for: intoDefinitionId)
        engine.board.pieces[idx].replaceDefinition(newDef, markPromoted: false)
        if let newSide {
            engine.board.pieces[idx].side = newSide
        }
        engine.emitVFX("transform", at: target.pos, label: newDef.displayName)
        engine.emitAudio("SE", slot: "se_transform")
        engine.appendLog("\(source?.definition.displayName ?? "効果") が \(target.definition.displayName) を \(newDef.displayName) に変化させた", side: source?.side ?? newSide)
        return true
    }

    /// `成らせる` 効果（`effectImmune` を例外的に貫通、`promoteImmune` は防ぐ）。
    @discardableResult
    public static func applyForcePromote(targetUid: Int, in engine: BattleEngine) -> Bool {
        guard consumeAbilityStep(in: engine, context: "applyForcePromote") else { return false }
        guard let target = engine.board.piece(uid: targetUid) else { return false }
        if target.resistances.contains(.promoteImmune) {
            return false
        }
        return promotePiece(uid: targetUid, in: engine)
    }

    /// 駒を `promotesTo` / `promotionChain` に従って正式定義へ置換する（成り赤文字連動）。
    @discardableResult
    public static func promotePiece(uid: Int, in engine: BattleEngine) -> Bool {
        guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == uid }) else { return false }
        let piece = engine.board.pieces[idx]
        let curDef = piece.definition

        if curDef.promoteCausesDeath {
            engine.appendLog("\(curDef.displayName) は成りの代償で破壊された")
            handleDestruction(deadUid: uid, killer: nil, suppressOnDeath: false, in: engine)
            return true
        }

        guard let nextId = curDef.promotesTo ?? curDef.promotionChain.first,
              let nextDef = engine.pieceRepository.findDefinition(for: nextId) else {
            return false
        }

        engine.board.pieces[idx].replaceDefinition(nextDef, markPromoted: true)
        engine.emitVFX("promote", at: piece.pos, label: nextDef.displayName)
        engine.emitAudio("SE", slot: "se_promote")
        engine.appendLog("\(curDef.displayName) が \(nextDef.displayName) に成った！", side: piece.side)

        // 星鞠への成りによる BGM 上書き（後勝ち）
        if nextDef.id == "official:piece:hoshi_mario" {
            setBGMOverride(trackId: "bgm_override_hoshi_mari", sourcePieceId: nextDef.id, in: engine)
        }
        return true
    }

    // MARK: - 破壊 & 死亡時効果

    private static func handleDestruction(
        deadUid: Int,
        killer: PieceInstance?,
        suppressOnDeath: Bool,
        emitDestroyVFX: Bool = false,
        in engine: BattleEngine
    ) {
        guard let deadPiece = engine.board.piece(uid: deadUid) else { return }
        if emitDestroyVFX {
            engine.emitVFX("destroy", at: deadPiece.pos, label: "破壊")
            engine.emitAudio("SE", slot: "se_destroy")
        }
        engine.board.remove(uid: deadUid)
        engine.appendLog("\(deadPiece.definition.displayName) を撃破！", side: killer?.side ?? deadPiece.side.opposite)

        if !suppressOnDeath {
            engine.modRuntime.invokeDead(piece: deadPiece)
            triggerOnDeathEffects(deadPiece: deadPiece, killer: killer, in: engine)
        }
    }

    private static func triggerOnDeathEffects(
        deadPiece: PieceInstance,
        killer: PieceInstance?,
        in engine: BattleEngine
    ) {
        guard consumeAbilityStep(in: engine, context: "onDeath:\(deadPiece.definitionId)") else { return }

        switch deadPiece.definitionId {
        case "official:piece:ryuutou":
            // 龍頭: 破壊時に周囲1マス以内へ龍頭を最大2体生成
            let empties = emptyAround(deadPiece.pos, in: engine.board)
            var spawnedCount = 0
            for pos in empties {
                if spawnedCount >= 2 { break }
                _ = engine.board.spawn(definitionId: "official:piece:ryuutou", side: deadPiece.side, at: pos, repository: engine.pieceRepository)
                spawnedCount += 1
            }
            if spawnedCount > 0 {
                engine.emitVFX("buff", at: deadPiece.pos, label: "分裂")
                engine.appendLog("龍頭が周囲に龍頭を \(spawnedCount) 体生成した", side: deadPiece.side)
            }

        case "official:piece:seihai":
            // 聖杯: 破壊されたとき敵軍王城（対プレイヤーなら自軍王城）の HP +5
            let targetSide = deadPiece.side.opposite
            if let kIdx = engine.board.pieces.firstIndex(where: { $0.side == targetSide && $0.definition.isKing }) {
                let kingPos = engine.board.pieces[kIdx].pos
                engine.board.pieces[kIdx].hp += 5
                engine.board.pieces[kIdx].maxHP = max(engine.board.pieces[kIdx].maxHP, engine.board.pieces[kIdx].hp)
                engine.emitVFX("heal", at: kingPos, label: "+5")
                engine.appendLog("聖杯の効果で\(sideLabel(targetSide))王城の HP が +5 された", side: targetSide)
            }

        case "official:piece:curse":
            // 呪怨: 周囲空きマスに怨霊を1体生成
            if let open = firstEmptyAround(deadPiece.pos, in: engine.board) {
                _ = engine.board.spawn(definitionId: "official:piece:onryou", side: deadPiece.side, at: open, repository: engine.pieceRepository)
                engine.emitVFX("buff", at: open, label: "怨霊")
                engine.appendLog("呪怨が怨霊を残した", side: deadPiece.side)
            }

        case "official:piece:onryou", "official:piece:jirai":
            // 怨霊・地雷: 攻撃してきた相手を道連れ破壊
            if let killer, engine.board.piece(uid: killer.uid) != nil {
                _ = applyDestroyEffect(source: deadPiece, targetUid: killer.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
            }

        default:
            break
        }
    }

    // MARK: - 移動後効果（2回目の追加移動後は原則再発火なし）

    public static func triggerAfterMoveEffects(
        piece: PieceInstance,
        from: BoardPos,
        in engine: BattleEngine
    ) {
        guard consumeAbilityStep(in: engine, context: "afterMove:\(piece.definitionId)") else { return }

        switch piece.definitionId {
        case "official:piece:gojou":
            // 五条: 周囲1マスの敵全てに破壊効果と 99 ダメージ
            let targets = engine.board.pieces.filter {
                $0.side != piece.side && isAdjacent1(piece.pos, $0.pos)
            }.sorted(by: { sortKey($0) < sortKey($1) })
            for t in targets {
                let destroyed = applyDestroyEffect(source: piece, targetUid: t.uid, suppressOnDeath: true, ignoreResistances: false, in: engine)
                if !destroyed && engine.board.piece(uid: t.uid) != nil {
                    _ = applyDamageEffect(source: piece, targetUid: t.uid, damage: 99, ignoreDefense: true, hitsKing: true, suppressOnDeath: true, vfxProfile: "attack_hit", in: engine)
                }
            }

        case "official:piece:ryuutou":
            // 龍頭: 元いた場所に毒沼を生成
            engine.board.setTileStatus("毒沼", at: from, turns: 99)
            engine.appendLog("龍頭が (\(from.x),\(from.y)) に毒沼を生成")

        case "official:piece:jaryuu":
            // 邪龍: 周囲1マス以内の全敵駒を破壊
            let targets = engine.board.pieces.filter {
                $0.side != piece.side && isAdjacent1(piece.pos, $0.pos)
            }.sorted(by: { sortKey($0) < sortKey($1) })
            for t in targets {
                _ = applyDestroyEffect(source: piece, targetUid: t.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
            }

        case "official:piece:shinryuu":
            // 神龍: 周囲1マス以内の王城除く敵味方全てに防御無視 10 ダメージ
            let targets = engine.board.pieces.filter {
                $0.uid != piece.uid && !$0.definition.isKing && isAdjacent1(piece.pos, $0.pos)
            }.sorted(by: { sortKey($0) < sortKey($1) })
            for t in targets {
                _ = applyDamageEffect(source: piece, targetUid: t.uid, damage: 10, ignoreDefense: true, hitsKing: false, suppressOnDeath: false, in: engine)
            }

        case "official:piece:obiko":
            // 帯子: 周囲1マスのランダムな駒1体に防御無視 2 ダメージ
            let targets = engine.board.pieces.filter {
                $0.uid != piece.uid && isAdjacent1(piece.pos, $0.pos)
            }.sorted(by: { sortKey($0) < sortKey($1) })
            if let victim = engine.rng.pick(from: targets) {
                _ = applyDamageEffect(source: piece, targetUid: victim.uid, damage: 2, ignoreDefense: true, hitsKing: true, suppressOnDeath: false, in: engine)
            }

        case "official:piece:tekka":
            // 鉄華: 移動のたびに自身の HP -4
            if let idx = engine.board.pieces.firstIndex(where: { $0.uid == piece.uid }) {
                engine.board.pieces[idx].hp -= 4
                if engine.board.pieces[idx].hp <= 0 {
                    handleDestruction(deadUid: piece.uid, killer: nil, suppressOnDeath: false, in: engine)
                }
            }

        case "official:piece:fuhai", "official:piece:kifu":
            // 腐敗 / 貴腐: 周囲1マスのランダムな敵1体を自身と同じ駒に変化させる
            let targets = engine.board.pieces.filter {
                $0.side != piece.side && isAdjacent1(piece.pos, $0.pos)
            }.sorted(by: { sortKey($0) < sortKey($1) })
            if let victim = engine.rng.pick(from: targets) {
                _ = applyTransformEffect(source: piece, targetUid: victim.uid, intoDefinitionId: piece.definitionId, newSide: piece.side, in: engine)
            }

        default:
            break
        }
    }

    // MARK: - 自動移動駒の分類 & フェーズ実行（docs/11 準拠）

    public static func autoMoveKind(for piece: PieceInstance) -> AutoMoveKind {
        switch piece.definitionId {
        case "official:piece:kihei", "official:piece:fuchin", "official:piece:utsusemi":
            return .detectEnemy(times: 1, excludesKing: false)
        case "official:piece:kiryuu_dragon", "official:piece:majuu", "official:piece:shinjuu", "official:piece:shinryuu", "official:piece:yuuji":
            return .detectEnemy(times: 2, excludesKing: false)
        case "official:piece:seiryuu":
            return .detectEnemy(times: 2, excludesKing: true)
        case "official:piece:kinsen", "official:piece:seijuu", "official:piece:kifu", "official:piece:obiko":
            return .random(times: 1)
        case "official:piece:jaryuu":
            return .random(times: 2)
        case "official:piece:kyoufu", "official:piece:tekka", "official:piece:fuhai",
             "official:piece:onifu", "official:piece:shirofu", "official:piece:kurofu",
             "official:piece:wild_horse":
            return .forwardOnly
        default:
            return .none
        }
    }

    /// 指定陣営の自動駒フェーズを実行する（固定走査順＋`autoMoveHate` 最優先＋`瀬込` 抑止）。
    public static func runAutoMovePhase(for side: Side, in engine: BattleEngine) {
        guard engine.phase == .battle else { return }

        let autoCandidates = engine.board.pieces
            .filter { $0.side == side && autoMoveKind(for: $0) != .none }
            .sorted { lhs, rhs in
                if lhs.pos.y != rhs.pos.y { return lhs.pos.y < rhs.pos.y }
                if lhs.pos.x != rhs.pos.x {
                    return engine.autoMoveScanOrder == .topToBottomLeftToRight
                        ? lhs.pos.x < rhs.pos.x
                        : lhs.pos.x > rhs.pos.x
                }
                return lhs.uid < rhs.uid
            }

        let hasSekomu = engine.board.pieces.contains { $0.definitionId == "official:piece:sekomu" }

        for candidate in autoCandidates {
            guard engine.phase == .battle else { return }
            guard let livePiece = engine.board.piece(uid: candidate.uid) else { continue }
            guard consumeAbilityStep(in: engine, context: "autoMove:\(livePiece.definitionId)") else { return }

            // 瀬込が場に存在する場合、自動移動駒は敵味方問わず破壊される
            if hasSekomu {
                let destroyed = applyDestroyEffect(
                    source: engine.board.pieces.first(where: { $0.definitionId == "official:piece:sekomu" }),
                    targetUid: livePiece.uid,
                    suppressOnDeath: false,
                    ignoreResistances: false,
                    in: engine
                )
                if destroyed { continue }
            }

            let kind = autoMoveKind(for: livePiece)
            let steps: Int
            switch kind {
            case .none: continue
            case .forwardOnly: steps = 1
            case .random(let t): steps = t
            case .detectEnemy(let t, _): steps = t
            }

            for stepIndex in 0..<steps {
                guard engine.phase == .battle else { return }
                guard let currentPiece = engine.board.piece(uid: livePiece.uid) else { break }
                let isSecondMove = stepIndex > 0

                let chosenMove = chooseAutoMove(for: currentPiece, kind: kind, in: engine)
                guard let move = chosenMove else { break }

                if let target = engine.board.piece(at: move.to), target.side != currentPiece.side {
                    let result = resolveDirectAttack(
                        attackerUid: currentPiece.uid,
                        targetUid: target.uid,
                        to: move.to,
                        in: engine,
                        isManualPlayer: false,
                        isSecondAutoMove: isSecondMove
                    )
                    engine.checkMatchEndAfterAction(lastAttackerSide: currentPiece.side, lastDefenderSide: target.side)
                    // 魔獣・神獣は1回目の効果破壊で2回目移動をスキップ
                    if result.destroyedByEffect
                        && (currentPiece.definitionId == "official:piece:majuu" || currentPiece.definitionId == "official:piece:shinjuu") {
                        break
                    }
                } else if let pIdx = engine.board.pieces.firstIndex(where: { $0.uid == currentPiece.uid }) {
                    let oldPos = engine.board.pieces[pIdx].pos
                    engine.board.pieces[pIdx].pos = move.to
                    engine.emitAudio("SE", slot: "se_move")
                    engine.modRuntime.invokeMove(piece: engine.board.pieces[pIdx], from: oldPos, to: move.to)
                    if let tile = engine.board.tileStatus(at: move.to), tile.name == "毒沼" {
                        _ = applyDestroyEffect(source: nil, targetUid: currentPiece.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
                    } else if !isSecondMove, let moved = engine.board.piece(uid: currentPiece.uid) {
                        triggerAfterMoveEffects(piece: moved, from: oldPos, in: engine)
                    }
                }

                // 自動移動後の通常成り（最奥到達）
                if let pAfter = engine.board.piece(uid: currentPiece.uid) {
                    let reachedEnd = (pAfter.side == .player && pAfter.pos.y == 0)
                        || (pAfter.side == .enemy && pAfter.pos.y == engine.board.height - 1)
                    if reachedEnd && pAfter.definition.promotesTo != nil {
                        _ = promotePiece(uid: pAfter.uid, in: engine)
                    }
                }
            }
        }
    }

    private static func chooseAutoMove(
        for piece: PieceInstance,
        kind: AutoMoveKind,
        in engine: BattleEngine
    ) -> MoveOption? {
        let allMoves = engine.legalMoves(for: piece, isManualPlayerAction: false, isAutoMove: true)
            .sorted { ($0.to.y, $0.to.x) < ($1.to.y, $1.to.x) }
        guard !allMoves.isEmpty else { return nil }

        switch kind {
        case .none:
            return nil

        case .forwardOnly:
            let dirY = piece.side == .player ? -1 : 1
            let forwardMoves = allMoves.filter { $0.to.y == piece.pos.y + dirY && $0.to.x == piece.pos.x }
            if let fm = forwardMoves.first {
                return fm
            }
            return allMoves.first(where: { ($0.to.y - piece.pos.y) * dirY > 0 })

        case .random:
            return engine.rng.pick(from: allMoves)

        case .detectEnemy(_, let excludesKing):
            let attackMoves = allMoves.filter { move in
                guard move.isAttack, let target = engine.board.piece(at: move.to) else { return false }
                if excludesKing && target.definition.isKing { return false }
                return true
            }
            // 自動駒ヘイト: 王城より優先して必ずヘイト持ちのみをターゲットにする
            let hateMoves = attackMoves.filter { move in
                guard let target = engine.board.piece(at: move.to) else { return false }
                return target.resistances.contains(.autoMoveHate)
            }
            if !hateMoves.isEmpty {
                return engine.rng.pick(from: hateMoves)
            }
            if !attackMoves.isEmpty {
                return engine.rng.pick(from: attackMoves)
            }
            let emptyMoves = allMoves.filter { !$0.isAttack }
            return engine.rng.pick(from: emptyMoves)
        }
    }

    // MARK: - バトル開始時イベント（シークレット・BGM・花畑・五条開幕ビーム）

    public static func runBattleStartEvents(in engine: BattleEngine) {
        let snapshot = engine.board.pieces.sorted { sortKey($0) < sortKey($1) }
        for piece in snapshot {
            guard engine.phase == .battle else { return }
            guard let live = engine.board.piece(uid: piece.uid) else { continue }

            switch live.definitionId {
            case "official:piece:kisei_star":
                // 輝星: バトル終了まで破壊後も維持される BGM 変更
                setBGMOverride(trackId: "bgm_override_shining_star", sourcePieceId: live.definitionId, in: engine)

            case "official:piece:hoshi_mario":
                setBGMOverride(trackId: "bgm_override_hoshi_mari", sourcePieceId: live.definitionId, in: engine)

            case "official:piece:sousou":
                // 葬送: 開幕「花畑」(0/0/1) 生成
                if let spot = firstEmptyAround(live.pos, in: engine.board) ?? firstEmptyTile(on: engine.board, preferredSide: live.side) {
                    _ = engine.board.spawn(definitionId: "official:piece:hanabatake", side: live.side, at: spot, repository: engine.pieceRepository)
                    engine.emitVFX("buff", at: spot, label: "花畑")
                    engine.appendLog("葬送が花畑を咲かせた", side: live.side)
                }

            case "official:piece:gojou":
                // 五条: 開幕前方直線の敵味方全てに破壊効果＋999ダメージ（Lv1 王城も即死可）
                let stepY = live.side == .player ? -1 : 1
                var cy = live.pos.y + stepY
                while cy >= 0 && cy < engine.board.height {
                    let pos = BoardPos(x: live.pos.x, y: cy)
                    if let target = engine.board.piece(at: pos) {
                        let destroyed = applyDestroyEffect(
                            source: live,
                            targetUid: target.uid,
                            suppressOnDeath: true,
                            ignoreResistances: false,
                            in: engine
                        )
                        if !destroyed && engine.board.piece(uid: target.uid) != nil {
                            _ = applyDamageEffect(
                                source: live,
                                targetUid: target.uid,
                                damage: 999,
                                ignoreDefense: true,
                                hitsKing: true,
                                suppressOnDeath: true,
                                vfxProfile: "beam_cyan_white",
                                in: engine
                            )
                        } else {
                            engine.emitVFX("beam_cyan_white", at: pos, label: "999")
                            engine.emitAudio("SE", slot: "se_beam_fire")
                        }
                    }
                    cy += stepY
                }
                engine.checkMatchEndAfterAction(lastAttackerSide: live.side, lastDefenderSide: live.side.opposite)

            case "official:piece:kyuusei":
                if live.side == .player {
                    engine.forceVictory(reason: "救世の力により強制勝利！")
                } else {
                    engine.forceDefeat(reason: "敵の救世により強制敗北…")
                }

            default:
                break
            }
        }
    }

    // MARK: - ターン開始時イベント（馬屋33T・乙変7T・魔王3T/10T・聖帝20T・終末2T〜20T希望覚醒）

    public static func runTurnStartEvents(in engine: BattleEngine) {
        guard engine.phase == .battle else { return }

        // 1. 馬屋 33ターン目「救世」強制勝敗（Lv8 等）
        if engine.turn == 33 {
            let umayas = engine.board.pieces.filter { $0.definitionId == "official:piece:umaya" }
            if let enemyUmaya = umayas.first(where: { $0.side == .enemy }) {
                if let pos = firstEmptyAround(enemyUmaya.pos, in: engine.board) ?? firstEmptyTile(on: engine.board, preferredSide: .enemy) {
                    _ = engine.board.spawn(definitionId: "official:piece:kyuusei", side: .enemy, at: pos, repository: engine.pieceRepository)
                }
                engine.emitVFX("warning", at: enemyUmaya.pos, label: "救世")
                engine.emitAudio("SE", slot: "se_warning")
                engine.forceDefeat(reason: "33ターン目: 敵の馬屋が救世を生成！強制敗北")
                return
            }
            if let playerUmaya = umayas.first(where: { $0.side == .player }) {
                if let pos = firstEmptyAround(playerUmaya.pos, in: engine.board) ?? firstEmptyTile(on: engine.board, preferredSide: .player) {
                    _ = engine.board.spawn(definitionId: "official:piece:kyuusei", side: .player, at: pos, repository: engine.pieceRepository)
                }
                engine.forceVictory(reason: "33ターン目: 自軍の馬屋が救世を生成！強制勝利")
                return
            }
        }

        // 2. 乙変 7ターン目最終兵器（Lv11 等）
        if engine.turn == 7 {
            let oppens = engine.board.pieces.filter { $0.definitionId == "official:piece:oppen" }.sorted { sortKey($0) < sortKey($1) }
            for oppen in oppens {
                engine.emitVFX("warning", at: oppen.pos, label: "最終兵器")
                engine.emitAudio("SE", slot: "se_warning")
                engine.appendLog("7ターン目: 乙変の最終兵器が発動！")
                let targets = engine.board.pieces.filter { $0.side != oppen.side && !$0.definition.isKing }.sorted { sortKey($0) < sortKey($1) }
                for t in targets {
                    let destroyed = applyDestroyEffect(source: oppen, targetUid: t.uid, suppressOnDeath: true, ignoreResistances: false, in: engine)
                    if !destroyed && engine.board.piece(uid: t.uid) != nil {
                        _ = applyDamageEffect(source: oppen, targetUid: t.uid, damage: 99, ignoreDefense: true, hitsKing: false, suppressOnDeath: true, in: engine)
                    }
                }
            }
        }

        // 3. 魔王 3ターン毎 / 10ターン目破壊イベント（Lv14 等）
        let maous = engine.board.pieces.filter { $0.definitionId == "official:piece:maou" }.sorted { sortKey($0) < sortKey($1) }
        for maou in maous {
            if engine.turn == 10 {
                engine.emitVFX("warning", at: maou.pos, label: "魔王10T")
                engine.emitAudio("SE", slot: "se_warning")
                engine.appendLog("10ターン目: 魔王が敵陣内の全駒を破壊！")
                let targets = engine.board.pieces.filter { isInOpponentTerritory($0.pos, relativeTo: maou.side, height: engine.board.height) }.sorted { sortKey($0) < sortKey($1) }
                for t in targets {
                    _ = applyDestroyEffect(source: maou, targetUid: t.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
                }
            } else if engine.turn % 3 == 0 {
                engine.emitVFX("warning", at: maou.pos, label: "魔王3T")
                engine.emitAudio("SE", slot: "se_warning")
                engine.appendLog("\(engine.turn)ターン目: 魔王が自陣内の敵を破壊！")
                let targets = engine.board.pieces.filter {
                    $0.side != maou.side && isInOwnTerritory($0.pos, relativeTo: maou.side, height: engine.board.height)
                }.sorted { sortKey($0) < sortKey($1) }
                for t in targets {
                    _ = applyDestroyEffect(source: maou, targetUid: t.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
                }
            }
        }

        // 4. 聖帝 / 聖杯 20ターン目イベント（Lv15 等）
        if engine.turn == 20 {
            if engine.board.pieces.contains(where: { $0.side == .enemy && $0.definitionId == "official:piece:seitei" }) {
                if let spot = firstEmptyTile(on: engine.board, preferredSide: .player) {
                    _ = engine.board.spawn(definitionId: "official:piece:obiko", side: .player, at: spot, repository: engine.pieceRepository)
                    engine.appendLog("20ターン目: 味方「帯子」が出現した！")
                }
            }
            for seihai in engine.board.pieces where seihai.definitionId == "official:piece:seihai" {
                if let kIdx = engine.board.pieces.firstIndex(where: { $0.side == seihai.side && $0.definition.isKing }) {
                    let kingPos = engine.board.pieces[kIdx].pos
                    engine.board.pieces[kIdx].hp += 20
                    engine.board.pieces[kIdx].maxHP = max(engine.board.pieces[kIdx].maxHP, engine.board.pieces[kIdx].hp)
                    engine.emitVFX("heal", at: kingPos, label: "+20")
                    engine.appendLog("20ターン目: 聖杯が\(sideLabel(seihai.side))王城の HP を +20 回復！", side: seihai.side)
                }
            }
        }

        // 5. Lv17「終末」ターン別スポーン & 20ターン目「希望」覚醒
        if engine.currentStage?.id == "official:stage:17" {
            runShuumatsuTurnEvent(in: engine)
        }

        // 6. 終戦 10ターン目自爆効果
        if engine.turn == 10 {
            for shuusen in engine.board.pieces where shuusen.definitionId == "official:piece:shuusen" {
                if let kIdx = engine.board.pieces.firstIndex(where: { $0.side == shuusen.side && $0.definition.isKing }) {
                    let kingUid = engine.board.pieces[kIdx].uid
                    _ = applyDamageEffect(source: shuusen, targetUid: kingUid, damage: 1945, ignoreDefense: true, hitsKing: true, suppressOnDeath: false, in: engine)
                }
            }
        }

        // 7. 砲台・厩舎の定期生成
        handleRegularSpawners(in: engine)

        engine.checkMatchEndAfterAction(lastAttackerSide: .player, lastDefenderSide: .enemy)
        engine.checkMatchEndAfterAction(lastAttackerSide: .enemy, lastDefenderSide: .player)
    }

    private static func runShuumatsuTurnEvent(in engine: BattleEngine) {
        let board = engine.board
        switch engine.turn {
        case 2:
            for y in 4...5 {
                for x in 0..<board.width {
                    let pos = BoardPos(x: x, y: y)
                    if engine.board.piece(at: pos) == nil {
                        _ = engine.board.spawn(definitionId: "official:piece:kyoufu", side: .enemy, at: pos, repository: engine.pieceRepository)
                    }
                }
            }
            for s in engine.board.pieces.filter({ $0.side == .player && $0.definitionId == "official:piece:shinpan" }) {
                _ = applyDestroyEffect(source: nil, targetUid: s.uid, suppressOnDeath: false, ignoreResistances: true, in: engine)
            }
            engine.appendLog("終末 2T: 強歩が出現・味方の審判が破壊された", side: .enemy)

        case 3:
            for x in 0..<board.width {
                let pos = BoardPos(x: x, y: 5)
                if engine.board.piece(at: pos) == nil {
                    _ = engine.board.spawn(definitionId: "official:piece:wild_horse", side: .enemy, at: pos, repository: engine.pieceRepository)
                }
            }
            for y in 1...3 {
                for x in [0, board.width - 1] {
                    let pos = BoardPos(x: x, y: y)
                    if engine.board.piece(at: pos) == nil {
                        _ = engine.board.spawn(definitionId: "official:piece:bishop", side: .enemy, at: pos, repository: engine.pieceRepository)
                    }
                }
            }
            spawnList(["official:piece:joketsu", "official:piece:joketsu", "official:piece:joketsu"], side: .enemy, in: engine)

        case 4:
            spawnList(["official:piece:fuhai", "official:piece:fuhai", "official:piece:fuhai"], side: .enemy, in: engine)
            for s in engine.board.pieces.filter({ $0.side == .player && $0.definitionId == "official:piece:sekomu" }) {
                _ = applyDestroyEffect(source: nil, targetUid: s.uid, suppressOnDeath: false, ignoreResistances: true, in: engine)
            }

        case 5:
            spawnList(["official:piece:chouhi", "official:piece:choukaku", "official:piece:curse", "official:piece:renkin", "official:piece:dokuryuu"], side: .enemy, in: engine)

        case 6:
            spawnList(["official:piece:shujun", "official:piece:utsusemi", "official:piece:shingin", "official:piece:seiken", "official:piece:evil_sword"], side: .enemy, in: engine)
            for p in engine.board.pieces.filter({ $0.side == .enemy && $0.definitionId == "official:piece:kyoufu" }) {
                _ = applyDestroyEffect(source: nil, targetUid: p.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
            }

        case 7:
            spawnList(["official:piece:kiryuu", "official:piece:shinpan"], side: .enemy, in: engine)
            for p in engine.board.pieces.filter({ $0.side == .enemy && $0.definitionId == "official:piece:gold" }) {
                _ = applyDestroyEffect(source: nil, targetUid: p.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
            }

        case 8:
            spawnList(["official:piece:kiryuu_dragon", "official:piece:kinsen", "official:piece:azarashi"], side: .enemy, in: engine)

        case 9:
            spawnList(["official:piece:jotei", "official:piece:jotei"], side: .enemy, in: engine)

        case 10:
            spawnList([
                "official:piece:majuu", "official:piece:seijuu",
                "official:piece:jashin", "official:piece:seishin",
                "official:piece:jaryuu", "official:piece:seiryuu"
            ], side: .enemy, in: engine)
            // ランダムな2体に 99 ダメージ（非復元抽出で同一駒の重複選択を防止）
            var pool = engine.board.pieces.filter { !$0.definition.isKing }.sorted { sortKey($0) < sortKey($1) }
            for _ in 0..<2 {
                guard !pool.isEmpty else { break }
                let idx = engine.rng.nextInt(upperBound: pool.count)
                let pick = pool.remove(at: idx)
                if engine.board.piece(uid: pick.uid) != nil {
                    _ = applyDamageEffect(source: nil, targetUid: pick.uid, damage: 99, ignoreDefense: true, hitsKing: false, suppressOnDeath: false, in: engine)
                }
            }

        case 11:
            spawnList(["official:piece:shinjuu"], side: .enemy, in: engine)

        case 13:
            spawnList(["official:piece:shinryuu"], side: .enemy, in: engine)

        case 15:
            spawnList(["official:piece:seiryuu", "official:piece:jaryuu"], side: .enemy, in: engine)

        case 20:
            // 希望覚醒: 全味方駒破壊 → 王城HP +99回復(100) → 一撃/五条/葬送/勇次 召喚
            guard let kibou = engine.board.pieces.first(where: { $0.side == .player && $0.definitionId == "official:piece:kibou" }) else {
                return
            }
            let kibouPos = kibou.pos
            engine.emitVFX("warning", at: kibouPos, label: "希望覚醒")
            engine.emitAudio("SE", slot: "se_warning")
            setBGMOverride(trackId: "bgm_override_hope", sourcePieceId: kibou.definitionId, in: engine)

            // 全味方駒（王城と希望自身を除く）を破壊
            let alliesToClear = engine.board.pieces.filter {
                $0.side == .player && !$0.definition.isKing && $0.uid != kibou.uid
            }
            for ally in alliesToClear {
                engine.board.remove(uid: ally.uid)
            }

            // 王城HPを +99 回復（初期HP 1 想定で 100 へ、それ以上ならそのまま +99）
            if let kingIdx = engine.board.pieces.firstIndex(where: { $0.side == .player && $0.definition.isKing }) {
                let kingPos = engine.board.pieces[kingIdx].pos
                let targetHP = max(100, engine.board.pieces[kingIdx].hp + 99)
                engine.board.pieces[kingIdx].hp = targetHP
                engine.board.pieces[kingIdx].maxHP = max(engine.board.pieces[kingIdx].maxHP, targetHP)
                engine.emitVFX("heal", at: kingPos, label: "+99")
                engine.appendLog("希望が王城を99回復！（HP \(targetHP)）", side: .player)
            }

            // 希望周囲1マス優先 → 空きがなければ近接空きマス探索フォールバック
            let heroes = [
                "official:piece:ichigeki",
                "official:piece:gojou",
                "official:piece:sousou",
                "official:piece:yuuji"
            ]
            for heroId in heroes {
                if let spawnPos = firstEmptyAround(kibouPos, in: engine.board) ?? nearestEmptyTile(to: kibouPos, on: engine.board) {
                    _ = engine.board.spawn(definitionId: heroId, side: .player, at: spawnPos, repository: engine.pieceRepository)
                    engine.emitVFX("buff", at: spawnPos, label: "降臨")
                }
            }
            engine.appendLog("希望に満ち溢れた！一撃・五条・葬送・勇次が降臨！", side: .player)

        default:
            break
        }
    }

    private static func handleRegularSpawners(in engine: BattleEngine) {
        // 1ラウンドに1回（自手番開始時）のみ発火させるガード
        guard engine.currentSide == .player else { return }
        if engine.turn % 2 == 0 {
            let stables = engine.board.pieces.filter {
                $0.definitionId == "official:piece:stable" || $0.definitionId == "stable"
            }.sorted { sortKey($0) < sortKey($1) }
            for st in stables {
                if let open = firstEmptyCardinal(st.pos, in: engine.board) {
                    _ = engine.board.spawn(definitionId: "official:piece:wild_horse", side: st.side, at: open, repository: engine.pieceRepository)
                    engine.appendLog("厩舎が暴馬を生成！")
                }
            }
        }
        let cannons = engine.board.pieces.filter { $0.definitionId == "official:piece:cannon_platform" }.sorted { sortKey($0) < sortKey($1) }
        for c in cannons {
            let dy = c.side == .player ? -1 : 1
            let front = BoardPos(x: c.pos.x, y: c.pos.y + dy)
            if engine.board.isInside(front) && engine.board.piece(at: front) == nil {
                _ = engine.board.spawn(definitionId: "official:piece:lance", side: c.side, at: front, repository: engine.pieceRepository)
            }
        }
    }

    // MARK: - ターン終了時イベント（葬送ビーム・帯子・勇次・真銀・不沈）

    public static func runTurnEndEvents(in engine: BattleEngine) {
        guard engine.phase == .battle else { return }
        let snapshot = engine.board.pieces.sorted { sortKey($0) < sortKey($1) }

        for piece in snapshot {
            guard engine.phase == .battle else { return }
            guard let liveIdx = engine.board.pieces.firstIndex(where: { $0.uid == piece.uid }) else { continue }
            let live = engine.board.pieces[liveIdx]

            switch live.definitionId {
            case "official:piece:sousou":
                // 葬送: ターン終了時に前方直線の敵全て（敵王城にも命中）に 99 ダメージ効果
                let stepY = live.side == .player ? -1 : 1
                var cy = live.pos.y + stepY
                var hitAny = false
                while cy >= 0 && cy < engine.board.height {
                    let pos = BoardPos(x: live.pos.x, y: cy)
                    if let target = engine.board.piece(at: pos), target.side != live.side {
                        hitAny = true
                        _ = applyDamageEffect(
                            source: live,
                            targetUid: target.uid,
                            damage: 99,
                            ignoreDefense: true,
                            hitsKing: true,
                            suppressOnDeath: false,
                            vfxProfile: "beam_cyan_white",
                            in: engine
                        )
                    }
                    cy += stepY
                }
                if hitAny {
                    engine.checkMatchEndAfterAction(lastAttackerSide: live.side, lastDefenderSide: live.side.opposite)
                }

            case "official:piece:obiko":
                // 帯子: 毎ターン終了時、敵「聖帝」へ防御無視 2 ダメージ
                if let seitei = engine.board.pieces.first(where: { $0.side != live.side && $0.definitionId == "official:piece:seitei" }) {
                    _ = applyDamageEffect(source: live, targetUid: seitei.uid, damage: 2, ignoreDefense: true, hitsKing: false, suppressOnDeath: false, in: engine)
                    engine.checkMatchEndAfterAction(lastAttackerSide: live.side, lastDefenderSide: seitei.side)
                }

            case "official:piece:yuuji":
                // 勇次: 毎ターン終了時に全ステータス +1
                engine.board.pieces[liveIdx].atk += 1
                engine.board.pieces[liveIdx].def += 1
                engine.board.pieces[liveIdx].hp += 1
                engine.board.pieces[liveIdx].maxHP += 1
                engine.emitVFX("buff", at: live.pos, label: "+1")

            case "official:piece:shingin":
                // 真銀: 毎ターン終了時 HP +1（maxHP 上限）
                if live.hp < live.maxHP {
                    engine.board.pieces[liveIdx].hp += 1
                    engine.emitVFX("heal", at: live.pos, label: "+1")
                }

            case "official:piece:fuchin":
                // 不沈: 毎ターン HP +1（上限5）、ATK +1
                if live.hp < 5 {
                    engine.board.pieces[liveIdx].hp += 1
                }
                engine.board.pieces[liveIdx].atk += 1
                engine.emitVFX("heal", at: live.pos, label: "+1")

            default:
                break
            }
        }
    }

    // MARK: - BGM オーバーライド管理（後勝ち・破壊後維持）

    public static func setBGMOverride(trackId: String, sourcePieceId: String, in engine: BattleEngine) {
        engine.activeBGMOverride = BGMOverride(trackId: trackId, sourcePieceId: sourcePieceId, appliedAtTurn: engine.turn)
        engine.emitAudio("BGM", slot: trackId)
        engine.appendLog("BGM 変更: \(trackId)")
    }

    // MARK: - 座標ヘルパー

    private static func isAdjacent1(_ a: BoardPos, _ b: BoardPos) -> Bool {
        abs(a.x - b.x) <= 1 && abs(a.y - b.y) <= 1 && a != b
    }

    private static func emptyAround(_ center: BoardPos, in board: BoardState) -> [BoardPos] {
        around1Offsets.compactMap { off in
            let p = BoardPos(x: center.x + off.x, y: center.y + off.y)
            guard board.isInside(p), board.piece(at: p) == nil else { return nil }
            return p
        }
    }

    private static func firstEmptyAround(_ center: BoardPos, in board: BoardState) -> BoardPos? {
        emptyAround(center, in: board).first
    }

    private static func firstEmptyCardinal(_ center: BoardPos, in board: BoardState) -> BoardPos? {
        let offsets = [BoardPos(x: 0, y: -1), BoardPos(x: -1, y: 0), BoardPos(x: 1, y: 0), BoardPos(x: 0, y: 1)]
        return offsets.compactMap { off in
            let p = BoardPos(x: center.x + off.x, y: center.y + off.y)
            guard board.isInside(p), board.piece(at: p) == nil else { return nil }
            return p
        }.first
    }

    private static func firstEmptyTile(on board: BoardState, preferredSide: Side) -> BoardPos? {
        let ys = preferredSide == .player
            ? Array((0..<board.height).reversed())
            : Array(0..<board.height)
        for y in ys {
            for x in 0..<board.width {
                let p = BoardPos(x: x, y: y)
                if board.piece(at: p) == nil { return p }
            }
        }
        return nil
    }

    private static func nearestEmptyTile(to origin: BoardPos, on board: BoardState) -> BoardPos? {
        var candidates: [BoardPos] = []
        for y in 0..<board.height {
            for x in 0..<board.width {
                let p = BoardPos(x: x, y: y)
                if board.piece(at: p) == nil {
                    candidates.append(p)
                }
            }
        }
        return candidates.min { lhs, rhs in
            let dl = abs(lhs.x - origin.x) + abs(lhs.y - origin.y)
            let dr = abs(rhs.x - origin.x) + abs(rhs.y - origin.y)
            if dl != dr { return dl < dr }
            return (lhs.y, lhs.x) < (rhs.y, rhs.x)
        }
    }

    private static func spawnList(_ pieceIds: [String], side: Side, in engine: BattleEngine) {
        for pid in pieceIds {
            if let pos = firstEmptyTile(on: engine.board, preferredSide: side) {
                _ = engine.board.spawn(definitionId: pid, side: side, at: pos, repository: engine.pieceRepository)
            }
        }
    }

    private static func isInOwnTerritory(_ pos: BoardPos, relativeTo side: Side, height: Int) -> Bool {
        side == .enemy ? pos.y < 3 : pos.y >= height - 3
    }

    private static func isInOpponentTerritory(_ pos: BoardPos, relativeTo side: Side, height: Int) -> Bool {
        side == .enemy ? pos.y >= height - 3 : pos.y < 3
    }

    private static func sortKey(_ p: PieceInstance) -> (Int, Int, Int) {
        (p.pos.y, p.pos.x, p.uid)
    }

    private static func sideLabel(_ side: Side) -> String {
        side == .player ? "自軍" : "敵"
    }
}
