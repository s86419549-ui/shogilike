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
    case farthestForward(times: Int)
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

/// 能力解決時の実行コンテキスト。
private struct AbilityContext {
    var target: PieceInstance? = nil
    var killer: PieceInstance? = nil
    var originPos: BoardPos? = nil
    var deadPiece: PieceInstance? = nil
}

/// `docs/04_ABILITY_ENGINE_SPEC.md`・`docs/05`・`docs/11`・`docs/12` 準拠の純 Swift 能力解決エンジン。
/// 公式 205 駒および妄想 3,163 駒の `abilities: [AbilityEntryDTO]` をデータ駆動で統一解決する。
public enum AbilityEngine {
    /// 無限ループ・連鎖暴走ガード（`docs/16` 準拠）。
    public static let maxAbilityStepsPerTurn = 512
    public static let maxAbilityChainDepth = 16

    /// 周囲8マスの固定走査順（ハッシュランダム化排除）。
    private static let around1Offsets: [BoardPos] = [
        BoardPos(x: -1, y: -1), BoardPos(x: 0, y: -1), BoardPos(x: 1, y: -1),
        BoardPos(x: -1, y: 0),                         BoardPos(x: 1, y: 0),
        BoardPos(x: -1, y: 1),  BoardPos(x: 0, y: 1),  BoardPos(x: 1, y: 1)
    ]

    /// 攻撃時破壊効果を持つ代表公式駒 ID（SimpleAI 互換参照）。
    public static let destroyOnAttackIds: Set<String> = [
        "official:piece:evil_sword",
        "official:piece:seima",
        "official:piece:dokuryuu",
        "official:piece:majuu",
        "official:piece:shinjuu"
    ]

    /// 通常ダメージが 0 でも有効となる攻撃時効果（破壊・変化など）を持つ駒かどうか。
    public static func hasNonDamageAttackEffect(for piece: PieceInstance) -> Bool {
        if destroyOnAttackIds.contains(piece.definitionId) {
            return true
        }
        return piece.definition.abilities.contains {
            $0.trigger == "onAttack" && ($0.kind == "destroy" || $0.kind == "transform")
        }
    }

    /// `一撃` のログ表記ダメージ（`Int32.max`）。
    public static let ichigekiDamageValue = Int(Int32.max)

    // MARK: - ステップ上限ガード

    @discardableResult
    public static func consumeAbilityStep(in engine: BattleEngine, context: String) -> Bool {
        if engine.abilityStepsThisTurn >= maxAbilityStepsPerTurn {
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

        // 防御無視（主盾などの ignoreDefenseImmune は通常防御を適用）
        let wantsIgnoreDefense = ignoreDefenseOverride || attacker.resistances.contains(.ignoreDefense)
        if wantsIgnoreDefense && !target.resistances.contains(.ignoreDefenseImmune) {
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

        // 踏み込みアニメーション通知
        engine.emitAttackLunge(attackerUid: attacker.uid, from: originalFrom, to: to)

        // 2. 回避判定（空蝉）
        let ignoresAll = attacker.resistances.contains(.ignoreDefAndRes)
        let ignoresEvasion = ignoresAll || attacker.resistances.contains(.ignoreEvasion)
        if target.resistances.contains(.evasion) && !ignoresEvasion {
            if let escapePos = firstEmptyAround(target.pos, in: engine.board) {
                engine.board.pieces[targetIdx].pos = escapePos
                engine.emitVFX("evade", at: escapePos, label: "回避")
                engine.emitAudio("SE", slot: "se_evade")
                engine.appendLog("\(target.definition.displayName)は攻撃を回避した！", side: target.side)
                return DirectAttackResult(executed: true, evaded: true, damageDealt: 0, destroyedTarget: false, destroyedByEffect: false, attackerMoved: false)
            } else {
                engine.appendLog("\(target.definition.displayName)への攻撃は不成立となった", side: target.side)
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
            if let tIdx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) {
                engine.board.pieces[tIdx].hp = 0
            }
            destroyedByNormal = true
            engine.emitVFX("beam_cyan_white", at: target.pos, label: "2147483647")
            engine.emitAudio("SE", slot: "se_beam_fire")
            engine.appendLog("\(attacker.definition.displayName)が\(target.definition.displayName)に\(finalDamage)ダメージ", side: attacker.side)
        } else if finalDamage == 0 {
            engine.emitVFX("attack_hit", at: target.pos, label: "0")
            engine.emitAudio("SE", slot: "se_attack_hit")
            engine.appendLog("\(attacker.definition.displayName)が\(target.definition.displayName)に0ダメージ", side: attacker.side)
        } else if target.hpIsInfinity {
            engine.emitVFX("attack_hit", at: target.pos, label: "∞")
            engine.emitAudio("SE", slot: "se_attack_hit")
            engine.appendLog("\(attacker.definition.displayName)の攻撃を\(target.definition.displayName)は耐えた", side: attacker.side)
        } else if let tIdx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) {
            let beforeHP = engine.board.pieces[tIdx].hp
            var nextHP = beforeHP - finalDamage
            // 3.5 安西による王城致死回避
            if nextHP <= 0 && target.definition.isKing && tryTriggerAnzaiSave(forKingSide: target.side, in: engine) {
                nextHP = 1
            } else if nextHP <= 0 && beforeHP >= 2 && target.resistances.contains(.guts) {
                // 4. 食いしばり判定（回数制限なし）
                nextHP = 1
                engine.emitVFX("guts", at: target.pos, label: "食いしばり")
                engine.emitAudio("SE", slot: "se_guts")
                engine.appendLog("\(target.definition.displayName)は食いしばった！", side: target.side)
            } else {
                engine.emitVFX("attack_hit", at: target.pos, label: "-\(finalDamage)")
                engine.emitAudio("SE", slot: "se_attack_hit")
            }
            if let liveIdx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) {
                engine.board.pieces[liveIdx].hp = nextHP
            }
            engine.appendLog("\(attacker.definition.displayName)が\(target.definition.displayName)に\(finalDamage)ダメージ", side: attacker.side)
            destroyedByNormal = nextHP <= 0
        }

        // 5. 攻撃時効果（破壊・変化・デバフ・回復など）
        if let liveAttacker = engine.board.piece(uid: attackerUid),
           let liveTarget = engine.board.piece(uid: targetUid),
           !destroyedByNormal {
            let hasStructuredAttack = liveAttacker.definition.abilities.contains { $0.trigger == "onAttack" }
            if hasStructuredAttack {
                let targetExistedBefore = engine.board.piece(uid: targetUid) != nil
                let targetDefBefore = liveTarget.definitionId
                let targetSideBefore = liveTarget.side
                runAbilities(
                    trigger: "onAttack",
                    source: liveAttacker,
                    context: AbilityContext(target: liveTarget, killer: liveAttacker, originPos: originalFrom),
                    in: engine
                )
                if targetExistedBefore && engine.board.piece(uid: targetUid) == nil {
                    destroyedByEffect = true
                } else if let afterTarget = engine.board.piece(uid: targetUid),
                          (afterTarget.definitionId != targetDefBefore || afterTarget.side != targetSideBefore) {
                    destroyedByEffect = true
                }
            } else if destroyOnAttackIds.contains(liveAttacker.definitionId) {
                let suppress = ignoresAll || liveAttacker.resistances.contains(.suppressOnDeath)
                destroyedByEffect = applyDestroyEffect(
                    source: liveAttacker,
                    targetUid: targetUid,
                    suppressOnDeath: suppress,
                    ignoreResistances: false,
                    in: engine
                )
            }
        }

        // 5.5 被弾時効果（対象生存時: 超鞠/火鞠/開司/巨花 など）
        if !destroyedByNormal && !destroyedByEffect,
           let liveTarget = engine.board.piece(uid: targetUid),
           (finalDamage > 0 || liveTarget.definition.abilities.contains(where: { $0.trigger == "onDamaged" && $0.kind == "customHook" })) {
            runAbilities(
                trigger: "onDamaged",
                source: liveTarget,
                context: AbilityContext(target: attacker, killer: attacker),
                in: engine
            )
        }

        // 6. 通常攻撃で撃破した場合の死亡時効果
        if destroyedByNormal {
            let suppress = ignoresAll || attacker.resistances.contains(.suppressOnDeath)
            handleDestruction(deadUid: targetUid, killer: attacker, suppressOnDeath: suppress, emitDestroyVFX: true, in: engine)
        }

        // 6.5 撃破時効果（onKill: 魔化・火無・飛信・李信 等）
        if (destroyedByNormal || destroyedByEffect),
           let liveAttacker = engine.board.piece(uid: attackerUid) {
            runAbilities(
                trigger: "onKill",
                source: liveAttacker,
                context: AbilityContext(target: target, deadPiece: target),
                in: engine
            )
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
            } else {
                triggerOnStepOnEffects(moverUid: attackerUid, at: to, in: engine)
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

    // MARK: - 能動ターゲット能力（十三 / 洗脳 等）

    @discardableResult
    public static func executeActiveTargetAbility(
        sourceUid: Int,
        targetPos: BoardPos,
        in engine: BattleEngine
    ) -> Bool {
        guard let source = engine.board.piece(uid: sourceUid),
              let target = engine.board.piece(at: targetPos),
              target.side != source.side,
              let activeAb = source.definition.abilities.first(where: { $0.trigger == "onActiveTarget" }) else {
            return false
        }
        if activeAb.boolParam("oncePerBattle") && source.customState["_usedOnce"] == "1" {
            return false
        }
        let kingCost = activeAb.intParam("costAllyKingHP") ?? 0
        if kingCost > 0 {
            guard let kIdx = engine.board.pieces.firstIndex(where: { $0.side == source.side && $0.definition.isKing }),
                  engine.board.pieces[kIdx].hp > kingCost else {
                return false
            }
            engine.board.pieces[kIdx].hp -= kingCost
            engine.emitVFX("attack_hit", at: engine.board.pieces[kIdx].pos, label: "-\(kingCost)")
        }
        engine.emitAttackLunge(attackerUid: source.uid, from: source.pos, to: target.pos)
        executeAbility(activeAb, source: source, context: AbilityContext(target: target), in: engine)
        return true
    }

    // MARK: - 踏み込み・トラップ効果（地雷 / 現金 / 野菜 / 毒沼）

    public static func triggerOnStepOnEffects(moverUid: Int, at pos: BoardPos, in engine: BattleEngine) {
        let traps = engine.board.pieces.filter {
            $0.uid != moverUid && $0.pos == pos && $0.definition.isStepOnTrap
        }
        for trap in traps {
            if let mover = engine.board.piece(uid: moverUid) {
                runAbilities(
                    trigger: "onStepOn",
                    source: trap,
                    context: AbilityContext(target: mover, killer: mover),
                    in: engine
                )
            }
            if engine.board.piece(uid: trap.uid) != nil {
                engine.board.remove(uid: trap.uid)
            }
        }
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
        ignoreEvasionOverride: Bool = false,
        in engine: BattleEngine
    ) -> Bool {
        guard consumeAbilityStep(in: engine, context: "applyDamageEffect") else { return false }
        guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) else { return false }
        let target = engine.board.pieces[idx]

        if target.definition.isKing && !hitsKing {
            return false
        }

        // 回避判定（空蝉）
        let ignoresEvasion = ignoreEvasionOverride
            || source?.resistances.contains(.ignoreEvasion) == true
            || source?.resistances.contains(.ignoreDefAndRes) == true
        if target.resistances.contains(.evasion) && !ignoresEvasion {
            if let escapePos = firstEmptyAround(target.pos, in: engine.board) {
                engine.board.pieces[idx].pos = escapePos
                engine.emitVFX("evade", at: escapePos, label: "回避")
                engine.emitAudio("SE", slot: "se_evade")
                engine.appendLog("\(target.definition.displayName)は攻撃を回避した！", side: target.side)
                return false
            }
            return false
        }

        let ignoresAll = source?.resistances.contains(.ignoreDefAndRes) == true
        let effectiveIgnoreDefense = ignoreDefense && (ignoresAll || !target.resistances.contains(.ignoreDefenseImmune))
        let finalDamage: Int
        if !ignoresAll && target.resistances.contains(.damageImmune) {
            finalDamage = 0
        } else if effectiveIgnoreDefense {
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
            engine.appendLog("\(source?.definition.displayName ?? "効果")が\(target.definition.displayName)に\(target.hpIsInfinity ? "∞" : "0")ダメージ", side: source?.side)
            return false
        }

        let beforeHP = engine.board.pieces[idx].hp
        var nextHP = beforeHP - finalDamage
        if nextHP <= 0 && target.definition.isKing && tryTriggerAnzaiSave(forKingSide: target.side, in: engine) {
            nextHP = 1
        } else if nextHP <= 0 && beforeHP >= 2 && target.resistances.contains(.guts) {
            nextHP = 1
            engine.emitVFX("guts", at: target.pos, label: "食いしばり")
            engine.emitAudio("SE", slot: "se_guts")
            engine.appendLog("\(target.definition.displayName)は食いしばった！", side: target.side)
        }
        if let liveIdx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) {
            engine.board.pieces[liveIdx].hp = nextHP
        }
        engine.appendLog("\(source?.definition.displayName ?? "効果")が\(target.definition.displayName)に\(finalDamage)ダメージ", side: source?.side)

        if nextHP <= 0 {
            handleDestruction(deadUid: targetUid, killer: source, suppressOnDeath: suppressOnDeath, emitDestroyVFX: true, in: engine)
            return true
        } else if let liveTarget = engine.board.piece(uid: targetUid) {
            runAbilities(trigger: "onDamaged", source: liveTarget, context: AbilityContext(target: source, killer: source), in: engine)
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
    /// `intoDefinitionId` が `nil` / 空かつ `newSide` 指定時は陣営のみ切り替える寝返り処理を行う（歩兵化しない）。
    @discardableResult
    public static func applyTransformEffect(
        source: PieceInstance?,
        targetUid: Int,
        intoDefinitionId: String?,
        newSide: Side? = nil,
        alwaysTrigger: Bool = false,
        keepTargetDef: Bool = false,
        in engine: BattleEngine
    ) -> Bool {
        guard consumeAbilityStep(in: engine, context: "applyTransformEffect") else { return false }
        guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == targetUid }) else { return false }
        let target = engine.board.pieces[idx]

        if !alwaysTrigger && (target.resistances.contains(.transformImmune) || target.resistances.contains(.effectImmune)) {
            return false
        }

        let oldName = target.definition.displayName

        // intoPieceId 未指定の場合: 寝返り（陣営のみ切替）または元駒復元。歩兵には絶対にフォールバックしない。
        guard let intoId = intoDefinitionId, !intoId.isEmpty else {
            if let newSide {
                engine.board.pieces[idx].side = newSide
                engine.emitVFX("transform", at: target.pos, label: "寝返り")
                engine.emitAudio("SE", slot: "se_transform")
                engine.appendLog("\(oldName)が寝返った！", side: source?.side ?? newSide)
                if let flipped = engine.board.piece(uid: targetUid) {
                    triggerEnemyShinpanReaction(target: flipped, in: engine)
                }
                return true
            }
            if let origId = target.customState["_origDefId"],
               let origDef = engine.pieceRepository.findDefinition(for: origId) {
                engine.board.pieces[idx].replaceDefinition(origDef, markPromoted: false)
                engine.board.pieces[idx].customState.removeValue(forKey: "_origDefId")
                engine.board.pieces[idx].customState["_bornTurn"] = String(engine.turn)
                engine.emitVFX("transform", at: target.pos, label: origDef.displayName)
                engine.emitAudio("SE", slot: "se_transform")
                engine.appendLog("\(oldName)が\(origDef.displayName)に戻った", side: source?.side ?? target.side)
                if let restored = engine.board.piece(uid: targetUid) {
                    triggerEnemyShinpanReaction(target: restored, in: engine)
                }
                return true
            }
            return false
        }

        guard let newDef = engine.pieceRepository.findDefinition(for: intoId) else {
            return false
        }
        let oldDefStat = target.def
        if engine.board.pieces[idx].customState["_origDefId"] == nil {
            engine.board.pieces[idx].customState["_origDefId"] = target.definitionId
        }
        engine.board.pieces[idx].replaceDefinition(newDef, markPromoted: false)
        engine.board.pieces[idx].customState["_bornTurn"] = String(engine.turn)
        if keepTargetDef {
            engine.board.pieces[idx].def = oldDefStat
        }
        if let newSide {
            engine.board.pieces[idx].side = newSide
        }
        engine.emitVFX("transform", at: target.pos, label: newDef.displayName)
        engine.emitAudio("SE", slot: "se_transform")
        engine.appendLog("\(oldName)が\(newDef.displayName)に変化した", side: source?.side ?? newSide ?? target.side)

        if let transformed = engine.board.piece(uid: targetUid) {
            triggerEnemyShinpanReaction(target: transformed, in: engine)
        }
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
            engine.appendLog("\(curDef.displayName)は成りの代償で破壊された", side: piece.side)
            handleDestruction(deadUid: uid, killer: nil, suppressOnDeath: false, emitDestroyVFX: true, in: engine)
            return true
        }

        // 成り先定義がないが onPromote 能力（王騎・大谷などの自壊等）がある場合
        guard let nextId = curDef.promotesTo ?? curDef.promotionChain.first,
              let nextDef = engine.pieceRepository.findDefinition(for: nextId) else {
            let hasOwnPromote = curDef.abilities.contains { $0.trigger == "onPromote" }
            guard hasOwnPromote else { return false }
            runAbilities(trigger: "onPromote", source: piece, context: AbilityContext(), in: engine)
            return true
        }

        engine.board.pieces[idx].replaceDefinition(nextDef, markPromoted: true)
        engine.board.pieces[idx].customState["_bornTurn"] = String(engine.turn)
        engine.emitVFX("promote", at: piece.pos, label: nextDef.displayName)
        engine.emitAudio("SE", slot: "se_promote")
        engine.appendLog("\(curDef.displayName)が\(nextDef.displayName)に成った！", side: piece.side)

        // 元駒の onPromote 能力（例: 1+1 の 5% 田 変化）
        if let updated = engine.board.piece(uid: uid) {
            for ab in curDef.abilities where ab.trigger == "onPromote" {
                executeAbility(ab, source: updated, context: AbilityContext(), in: engine)
            }
        }
        // 成り先駒の onPromote 能力（例: 星鞠BGM、成兵、論破、爆魔、東海、ボ）
        if let updated = engine.board.piece(uid: uid), updated.definitionId == nextDef.id {
            runAbilities(trigger: "onPromote", source: updated, context: AbilityContext(), in: engine)
        }
        return true
    }

    // MARK: - 破壊 & 死亡時効果 / 味方死亡時効果（墓地・偽死対応）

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
        engine.appendLog("\(deadPiece.definition.displayName)を撃破！", side: killer?.side ?? deadPiece.side.opposite)

        if !suppressOnDeath {
            engine.modRuntime.invokeDead(piece: deadPiece)
            triggerOnDeathEffects(deadPiece: deadPiece, killer: killer, in: engine)
        }

        // 味方死亡時イベント（生存中の味方 + 墓地登録済みの偽死など）
        let isSelfDestructOfDead = (killer?.uid == deadPiece.uid)
        if !isSelfDestructOfDead {
            let livingAllies = engine.board.pieces
                .filter { $0.side == deadPiece.side }
                .sorted { sortKey($0) < sortKey($1) }
            for ally in livingAllies {
                guard let liveAlly = engine.board.piece(uid: ally.uid) else { continue }
                if liveAlly.definition.abilities.contains(where: { $0.trigger == "onAllyDeath" }) {
                    runAbilities(
                        trigger: "onAllyDeath",
                        source: liveAlly,
                        context: AbilityContext(target: killer, killer: killer, deadPiece: deadPiece),
                        in: engine
                    )
                }
            }

            let graveyardMatches = engine.graveyardPieces.filter {
                $0.side == deadPiece.side && $0.definition.abilities.contains(where: { $0.trigger == "onAllyDeath" && $0.boolParam("fromGraveyard") })
            }
            for deadWatcher in graveyardMatches {
                var consumed = false
                for ab in deadWatcher.definition.abilities where ab.trigger == "onAllyDeath" && ab.boolParam("fromGraveyard") {
                    if ab.boolParam("consumeGraveyard") {
                        consumed = true
                    }
                    executeAbility(ab, source: deadWatcher, context: AbilityContext(target: killer, killer: killer, deadPiece: deadPiece), in: engine)
                }
                if consumed {
                    engine.graveyardPieces.removeAll { $0.uid == deadWatcher.uid }
                }
            }
        }
    }

    private static func triggerOnDeathEffects(
        deadPiece: PieceInstance,
        killer: PieceInstance?,
        in engine: BattleEngine
    ) {
        guard consumeAbilityStep(in: engine, context: "onDeath:\(deadPiece.definitionId)") else { return }
        runAbilities(
            trigger: "onDeath",
            source: deadPiece,
            context: AbilityContext(target: killer, killer: killer, deadPiece: deadPiece),
            in: engine
        )
    }

    // MARK: - 移動後効果（2回目の追加移動後は原則再発火なし）

    public static func triggerAfterMoveEffects(
        piece: PieceInstance,
        from: BoardPos,
        in engine: BattleEngine
    ) {
        guard consumeAbilityStep(in: engine, context: "afterMove:\(piece.definitionId)") else { return }
        runAbilities(
            trigger: "onAfterMove",
            source: piece,
            context: AbilityContext(originPos: from),
            in: engine
        )
    }

    // MARK: - 自動移動駒の分類 & フェーズ実行（docs/11 準拠）

    public static func autoMoveKind(for piece: PieceInstance) -> AutoMoveKind {
        if let ab = piece.definition.abilities.first(where: { $0.kind == "autoMove" }) {
            let mode = ab.stringParam("mode") ?? "random"
            let times = max(1, min(4, ab.value == 0 ? 1 : ab.value))
            switch mode {
            case "forwardOnly": return .forwardOnly
            case "farthestForward": return .farthestForward(times: times)
            case "detectEnemy": return .detectEnemy(times: times, excludesKing: ab.boolParam("excludesKing"))
            default: return .random(times: times)
            }
        }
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

    private static func autoMovePreferKeyword(for piece: PieceInstance) -> String? {
        guard let kw = piece.definition.abilities.first(where: { $0.kind == "autoMove" })?.stringParam("preferTargetKeyword"),
              !kw.isEmpty else {
            return nil
        }
        return kw
    }

    private static func stopsOnEffectDestroy(for piece: PieceInstance) -> Bool {
        if piece.definition.abilities.contains(where: { $0.kind == "autoMove" && $0.boolParam("stopOnEffectDestroy") }) {
            return true
        }
        return piece.definitionId == "official:piece:majuu" || piece.definitionId == "official:piece:shinjuu"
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
            case .farthestForward(let t): steps = t
            }

            for stepIndex in 0..<steps {
                guard engine.phase == .battle else { return }
                guard let currentPiece = engine.board.piece(uid: livePiece.uid) else { break }
                let isSecondMove = stepIndex > 0

                let chosenMove = chooseAutoMove(for: currentPiece, kind: kind, in: engine)
                guard let move = chosenMove else { break }

                if let target = engine.board.piece(at: move.to), target.side != currentPiece.side, !target.definition.isStepOnTrap {
                    let result = resolveDirectAttack(
                        attackerUid: currentPiece.uid,
                        targetUid: target.uid,
                        to: move.to,
                        in: engine,
                        isManualPlayer: false,
                        isSecondAutoMove: isSecondMove
                    )
                    engine.checkMatchEndAfterAction(lastAttackerSide: currentPiece.side, lastDefenderSide: target.side)
                    if result.destroyedByEffect && stopsOnEffectDestroy(for: currentPiece) {
                        break
                    }
                } else if let pIdx = engine.board.pieces.firstIndex(where: { $0.uid == currentPiece.uid }) {
                    let oldPos = engine.board.pieces[pIdx].pos
                    engine.board.pieces[pIdx].pos = move.to
                    engine.emitAudio("SE", slot: "se_move")
                    engine.modRuntime.invokeMove(piece: engine.board.pieces[pIdx], from: oldPos, to: move.to)
                    if let tile = engine.board.tileStatus(at: move.to), tile.name == "毒沼" {
                        _ = applyDestroyEffect(source: nil, targetUid: currentPiece.uid, suppressOnDeath: false, ignoreResistances: false, in: engine)
                    } else {
                        triggerOnStepOnEffects(moverUid: currentPiece.uid, at: move.to, in: engine)
                        if !isSecondMove, let moved = engine.board.piece(uid: currentPiece.uid) {
                            triggerAfterMoveEffects(piece: moved, from: oldPos, in: engine)
                        }
                    }
                    engine.checkMatchEndAfterAction(lastAttackerSide: currentPiece.side, lastDefenderSide: currentPiece.side.opposite)
                }

                // 自動移動後の通常成り（最奥到達）
                if let pAfter = engine.board.piece(uid: currentPiece.uid) {
                    let reachedEnd = (pAfter.side == .player && pAfter.pos.y == 0)
                        || (pAfter.side == .enemy && pAfter.pos.y == engine.board.height - 1)
                    if reachedEnd && (pAfter.definition.promotesTo != nil || pAfter.definition.abilities.contains(where: { $0.trigger == "onPromote" })) {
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

        // 特定キーワード優先移動（行扉 -> 金関連の駒へ優先接近/攻撃）
        if let kw = autoMovePreferKeyword(for: piece) {
            let preferredPieces = engine.board.pieces.filter {
                $0.uid != piece.uid && ($0.definition.displayName.contains(kw) || $0.definition.rarity == .gold)
            }
            if !preferredPieces.isEmpty {
                let adjOrHit = allMoves.filter { move in
                    preferredPieces.contains { p in
                        p.pos == move.to || isAdjacent1(move.to, p.pos)
                    }
                }
                if !adjOrHit.isEmpty {
                    return engine.rng.pick(from: adjOrHit)
                }
            }
        }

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

        case .farthestForward:
            let bestY = piece.side == .player
                ? (allMoves.map { $0.to.y }.min() ?? piece.pos.y)
                : (allMoves.map { $0.to.y }.max() ?? piece.pos.y)
            let farthest = allMoves.filter { $0.to.y == bestY }
            let attacks = farthest.filter { $0.isAttack }
            return engine.rng.pick(from: attacks.isEmpty ? farthest : attacks)

        case .random:
            return engine.rng.pick(from: allMoves)

        case .detectEnemy(_, let excludesKing):
            let attackMoves = allMoves.filter { move in
                guard move.isAttack, let target = engine.board.piece(at: move.to) else { return false }
                if excludesKing && target.definition.isKing { return false }
                return true
            }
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

    // MARK: - バトル開始時イベント（全駒データ駆動）

    public static func runBattleStartEvents(in engine: BattleEngine) {
        let beforeSides = Dictionary(uniqueKeysWithValues: engine.board.pieces.map { ($0.uid, $0.side) })
        let snapshot = engine.board.pieces.sorted { sortKey($0) < sortKey($1) }
        for piece in snapshot {
            guard engine.phase == .battle else { return }
            guard let live = engine.board.piece(uid: piece.uid) else { continue }
            runAbilities(trigger: "onBattleStart", source: live, context: AbilityContext(), in: engine)
        }
        let afterSides = Dictionary(uniqueKeysWithValues: engine.board.pieces.map { ($0.uid, $0.side) })
        let boardAffected = beforeSides.contains { uid, side in afterSides[uid] != side }
        if boardAffected {
            engine.checkMatchEndAfterAction(lastAttackerSide: .player, lastDefenderSide: .enemy)
        }
    }

    // MARK: - ターン開始時イベント（1ラウンド1回・一時バフ解除・ステージ固有ギミック）

    public static func runTurnStartEvents(in engine: BattleEngine) {
        guard engine.phase == .battle, engine.currentSide == .player else { return }

        // 前ラウンドの一時バフ（行扉の周囲防御+1 など）を解除
        for idx in engine.board.pieces.indices {
            if let tmpAtk = engine.board.pieces[idx].customState.removeValue(forKey: "_tmpAtk"),
               let delta = Int(tmpAtk) {
                engine.board.pieces[idx].atk = max(0, engine.board.pieces[idx].atk - delta)
            }
            if let tmpDef = engine.board.pieces[idx].customState.removeValue(forKey: "_tmpDef"),
               let delta = Int(tmpDef) {
                engine.board.pieces[idx].def = max(0, engine.board.pieces[idx].def - delta)
            }
        }

        // ステージ固有ギミック1: Lv15 聖帝 20ターン目の味方「帯子」出現
        if engine.turn == 20 && engine.board.pieces.contains(where: { $0.side == .enemy && $0.definitionId == "official:piece:seitei" }) {
            if let spot = firstEmptyTile(on: engine.board, preferredSide: .player) {
                _ = engine.board.spawn(definitionId: "official:piece:obiko", side: .player, at: spot, repository: engine.pieceRepository)
                engine.emitVFX("buff", at: spot, label: "帯子")
                engine.appendLog("帯子が出現した！", side: .player)
            }
        }

        // ステージ固有ギミック2: Lv17「終末」ターン別スポーン（2〜15T、20Tは希望の能力側で実行）
        if engine.currentStage?.id == "official:stage:17" {
            runShuumatsuStageSpawns(in: engine)
        }

        // 全駒のデータ駆動 onTurnStart 能力実行
        let snapshot = engine.board.pieces.sorted { sortKey($0) < sortKey($1) }
        for piece in snapshot {
            guard engine.phase == .battle else { return }
            guard let live = engine.board.piece(uid: piece.uid) else { continue }
            runAbilities(trigger: "onTurnStart", source: live, context: AbilityContext(), in: engine)
        }

        engine.checkMatchEndAfterAction(lastAttackerSide: .player, lastDefenderSide: .enemy)
        engine.checkMatchEndAfterAction(lastAttackerSide: .enemy, lastDefenderSide: .player)
    }

    private static func runShuumatsuStageSpawns(in engine: BattleEngine) {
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
            engine.appendLog("強歩が出現し、味方の審判が破壊された", side: .enemy)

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

        default:
            break
        }
    }

    // MARK: - ターン終了時イベント（全駒データ駆動）

    public static func runTurnEndEvents(in engine: BattleEngine) {
        guard engine.phase == .battle else { return }
        let beforeSides = Dictionary(uniqueKeysWithValues: engine.board.pieces.map { ($0.uid, $0.side) })
        let snapshot = engine.board.pieces.sorted { sortKey($0) < sortKey($1) }
        for piece in snapshot {
            guard engine.phase == .battle else { return }
            guard let live = engine.board.piece(uid: piece.uid) else { continue }
            runAbilities(trigger: "onTurnEnd", source: live, context: AbilityContext(), in: engine)
        }
        let afterSides = Dictionary(uniqueKeysWithValues: engine.board.pieces.map { ($0.uid, $0.side) })
        let boardAffected = beforeSides.contains { uid, side in afterSides[uid] != side }
        if boardAffected {
            engine.checkMatchEndAfterAction(lastAttackerSide: .player, lastDefenderSide: .enemy)
        }
    }

    // MARK: - 汎用データ駆動能力ディスパッチャ

    private static func runAbilities(
        trigger: String,
        source: PieceInstance,
        context: AbilityContext,
        in engine: BattleEngine
    ) {
        guard engine.phase == .battle else { return }
        guard engine.abilityChainDepth < maxAbilityChainDepth else { return }
        let matching = source.definition.abilities.filter { $0.trigger == trigger }
        guard !matching.isEmpty else { return }

        engine.abilityChainDepth += 1
        defer { engine.abilityChainDepth -= 1 }

        for ab in matching {
            guard engine.phase == .battle else { return }
            let liveSource = engine.board.piece(uid: source.uid) ?? source
            if trigger == "onTurnStart" || trigger == "onTurnEnd" {
                let forceSameTurn = ab.boolParam("forceEvenIfSameTurn")
                if !forceSameTurn, liveSource.customState["_bornTurn"] == String(engine.turn) {
                    continue
                }
                if let tt = ab.intParam("triggerTurn") {
                    if forceSameTurn {
                        if engine.turn < tt { continue }
                    } else if engine.turn != tt {
                        continue
                    }
                }
                if let interval = ab.intParam("intervalTurns"), interval > 0,
                   (engine.turn < interval || engine.turn % interval != 0) {
                    continue
                }
            }
            executeAbility(ab, source: liveSource, context: context, in: engine)
        }
    }

    private static func executeAbility(
        _ ab: AbilityEntryDTO,
        source: PieceInstance,
        context: AbilityContext,
        in engine: BattleEngine
    ) {
        guard consumeAbilityStep(in: engine, context: "\(ab.trigger):\(ab.kind):\(source.definitionId)") else { return }

        switch ab.kind {
        case "noop", "autoMove", "blockAttackTarget", "loseIfOnlySurvivor", "draftGoldRateUp", "unlimitedRetry":
            break

        case "bgmOverride":
            if let trackId = ab.stringParam("trackId"), !trackId.isEmpty {
                setBGMOverride(trackId: trackId, sourcePieceId: source.definitionId, in: engine)
            }

        case "forceWin":
            if let denom = ab.intParam("chanceDenominator"), denom > 1 {
                let num = max(1, ab.intParam("chanceNumerator") ?? 1)
                if engine.rng.nextInt(upperBound: denom) >= num {
                    return
                }
            }
            if let pct = ab.intParam("chancePercent"), pct < 100 {
                if engine.rng.nextInt(upperBound: 100) >= pct {
                    return
                }
            }
            if ab.boolParam("oncePerRun") {
                if engine.usedOncePerRunPieceIds.contains(source.definitionId) {
                    return
                }
                engine.usedOncePerRunPieceIds.insert(source.definitionId)
            }
            if source.side == .player {
                engine.forceVictory(reason: "\(source.definition.displayName)の力により勝利！")
            } else {
                engine.forceDefeat(reason: "敵の\(source.definition.displayName)により敗北…")
            }

        case "forceLose":
            if let denom = ab.intParam("chanceDenominator"), denom > 1 {
                let num = max(1, ab.intParam("chanceNumerator") ?? 1)
                if engine.rng.nextInt(upperBound: denom) >= num {
                    return
                }
            }
            if let pct = ab.intParam("chancePercent"), pct < 100 {
                if engine.rng.nextInt(upperBound: 100) >= pct {
                    return
                }
            }
            if ab.boolParam("oncePerRun") {
                if engine.usedOncePerRunPieceIds.contains(source.definitionId) {
                    return
                }
                engine.usedOncePerRunPieceIds.insert(source.definitionId)
            }
            if source.side == .player {
                engine.forceDefeat(reason: "\(source.definition.displayName)の力により敗北…")
            } else {
                engine.forceVictory(reason: "敵の\(source.definition.displayName)により勝利！")
            }

        case "selfDestruct":
            guard let live = engine.board.piece(uid: source.uid) else { return }
            if ab.boolParam("registerGraveyard") {
                engine.graveyardPieces.append(live)
            }
            engine.appendLog("\(live.definition.displayName)は姿を消した", side: live.side)
            handleDestruction(deadUid: live.uid, killer: live, suppressOnDeath: false, emitDestroyVFX: true, in: engine)

        case "damageEffect":
            let targets = resolveTargets(rule: ab.targetRule, params: ab.params, source: source, context: context, in: engine)
            let ignoreDef = ab.boolParam("ignoreDefense") || ab.stringParam("ignoreDefense") == nil
            let hitsKing = ab.stringParam("hitsKing") != "false" && !ab.boolParam("excludeKing")
            let alsoDestroy = ab.boolParam("alsoDestroy")
            let suppress = ab.boolParam("suppressOnDeath")
            let vfx = ab.stringParam("vfx")
            let ignoreEv = ab.boolParam("ignoreEvasion")
            let isSelfCost = ab.boolParam("isSelfCost")
            for t in targets {
                if alsoDestroy {
                    let destroyed = applyDestroyEffect(source: source, targetUid: t.uid, suppressOnDeath: suppress, ignoreResistances: false, in: engine)
                    if !destroyed && engine.board.piece(uid: t.uid) != nil {
                        _ = applyDamageEffect(source: source, targetUid: t.uid, damage: max(1, ab.value), ignoreDefense: true, hitsKing: hitsKing, suppressOnDeath: suppress, vfxProfile: vfx, ignoreEvasionOverride: ignoreEv, in: engine)
                    } else if let vfx {
                        engine.emitVFX(vfx, at: t.pos, label: "\(ab.value)")
                        if vfx.contains("beam") { engine.emitAudio("SE", slot: "se_beam_fire") }
                    }
                } else {
                    _ = applyDamageEffect(
                        source: isSelfCost ? nil : source,
                        targetUid: t.uid,
                        damage: max(1, ab.value),
                        ignoreDefense: ignoreDef,
                        hitsKing: hitsKing,
                        suppressOnDeath: suppress,
                        vfxProfile: vfx,
                        ignoreEvasionOverride: ignoreEv,
                        in: engine
                    )
                }
            }

        case "destroy":
            let targets = resolveTargets(rule: ab.targetRule, params: ab.params, source: source, context: context, in: engine)
            let suppress = ab.boolParam("suppressOnDeath")
            let ignoreRes = ab.boolParam("ignoreResistances")
            for t in targets {
                if engine.board.piece(uid: t.uid) != nil {
                    _ = applyDestroyEffect(source: source, targetUid: t.uid, suppressOnDeath: suppress, ignoreResistances: ignoreRes, in: engine)
                }
            }

        case "heal":
            let targets = resolveTargets(rule: ab.targetRule, params: ab.params, source: source, context: context, in: engine)
            let overMax = ab.boolParam("overMax")
            let capMax = ab.intParam("capMax")
            let amount = max(1, ab.value)
            for t in targets {
                guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == t.uid }),
                      !engine.board.pieces[idx].hpIsInfinity else { continue }
                let oldHP = engine.board.pieces[idx].hp
                if overMax {
                    engine.board.pieces[idx].hp += amount
                    engine.board.pieces[idx].maxHP = max(engine.board.pieces[idx].maxHP, engine.board.pieces[idx].hp)
                } else if let capMax {
                    engine.board.pieces[idx].hp = min(max(capMax, oldHP), oldHP + amount)
                } else {
                    engine.board.pieces[idx].hp = min(engine.board.pieces[idx].maxHP, oldHP + amount)
                }
                let gained = engine.board.pieces[idx].hp - oldHP
                if gained > 0 {
                    engine.emitVFX("heal", at: engine.board.pieces[idx].pos, label: "+\(gained)")
                    engine.appendLog("\(source.definition.displayName)が\(engine.board.pieces[idx].definition.displayName)を\(gained)回復", side: source.side)
                }
            }

        case "fullHeal":
            let targets = resolveTargets(rule: ab.targetRule, params: ab.params, source: source, context: context, in: engine)
            for t in targets {
                guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == t.uid }),
                      !engine.board.pieces[idx].hpIsInfinity else { continue }
                let diff = engine.board.pieces[idx].maxHP - engine.board.pieces[idx].hp
                if diff > 0 {
                    engine.board.pieces[idx].hp = engine.board.pieces[idx].maxHP
                    engine.emitVFX("heal", at: engine.board.pieces[idx].pos, label: "+\(diff)")
                    engine.appendLog("\(engine.board.pieces[idx].definition.displayName)が全回復した", side: engine.board.pieces[idx].side)
                }
            }

        case "modifyStats":
            let targets = resolveTargets(rule: ab.targetRule, params: ab.params, source: source, context: context, in: engine)
            let atkDelta = ab.intParam("atk") ?? 0
            let defDelta = ab.intParam("def") ?? 0
            let hpDelta = ab.intParam("hp") ?? 0
            let maxHpDelta = ab.intParam("maxHp") ?? 0
            let isTemp = ab.boolParam("temporary")
            for t in targets {
                guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == t.uid }) else { continue }
                if atkDelta != 0 && !engine.board.pieces[idx].atkIsInfinity {
                    engine.board.pieces[idx].atk = max(0, engine.board.pieces[idx].atk + atkDelta)
                    if isTemp {
                        let prev = Int(engine.board.pieces[idx].customState["_tmpAtk"] ?? "0") ?? 0
                        engine.board.pieces[idx].customState["_tmpAtk"] = String(prev + atkDelta)
                    }
                }
                if defDelta != 0 && !engine.board.pieces[idx].defIsInfinity {
                    engine.board.pieces[idx].def = max(0, engine.board.pieces[idx].def + defDelta)
                    if isTemp {
                        let prev = Int(engine.board.pieces[idx].customState["_tmpDef"] ?? "0") ?? 0
                        engine.board.pieces[idx].customState["_tmpDef"] = String(prev + defDelta)
                    }
                }
                if maxHpDelta != 0 && !engine.board.pieces[idx].hpIsInfinity {
                    engine.board.pieces[idx].maxHP = max(1, engine.board.pieces[idx].maxHP + maxHpDelta)
                }
                if hpDelta != 0 && !engine.board.pieces[idx].hpIsInfinity {
                    engine.board.pieces[idx].hp = max(1, engine.board.pieces[idx].hp + hpDelta)
                }
                let badge = defDelta > 0 ? "防+\(defDelta)" : (atkDelta > 0 ? "攻+\(atkDelta)" : (hpDelta > 0 ? "体+\(hpDelta)" : "変化"))
                engine.emitVFX("buff", at: engine.board.pieces[idx].pos, label: badge)
            }
            if !targets.isEmpty {
                engine.appendLog("\(source.definition.displayName)が周囲の能力を変化させた", side: source.side)
            }

        case "spawn":
            executeSpawn(ab, source: source, context: context, in: engine)

        case "transform":
            if let chance = ab.intParam("chancePercent"), chance < 100 {
                if engine.rng.nextInt(upperBound: 100) >= chance {
                    return
                }
            }
            let targets = resolveTargets(rule: ab.targetRule, params: ab.params, source: source, context: context, in: engine)
            let rawInto = ab.stringParam("intoPieceId")
            let intoId: String? = (rawInto?.isEmpty == false)
                ? (rawInto == "same" ? source.definitionId : rawInto)
                : nil
            let sideParam = ab.stringParam("newSide")
            let keepDef = ab.boolParam("keepTargetDef")
            let always = ab.boolParam("alwaysTrigger") || ab.boolParam("forceEvenIfSameTurn")
            for t in targets {
                let targetSide: Side?
                if ab.boolParam("keepSide") {
                    targetSide = t.side
                } else if sideParam == "self" {
                    targetSide = source.side
                } else if sideParam == "enemy" {
                    targetSide = source.side.opposite
                } else {
                    targetSide = nil
                }
                _ = applyTransformEffect(
                    source: source,
                    targetUid: t.uid,
                    intoDefinitionId: intoId,
                    newSide: targetSide,
                    alwaysTrigger: always,
                    keepTargetDef: keepDef,
                    in: engine
                )
            }

        case "forcePromote":
            let targets = resolveTargets(rule: ab.targetRule, params: ab.params, source: source, context: context, in: engine)
            for t in targets {
                _ = applyForcePromote(targetUid: t.uid, in: engine)
            }

        case "specialLogPulse":
            if let interval = ab.intParam("intervalTurns"), interval > 0, engine.turn % interval != 0 {
                return
            }
            engine.emitVFX("buff", at: source.pos, label: "発動")
            engine.appendLog("\(source.definition.displayName)の特殊能力が発動した", side: source.side)

        case "customHook":
            executeCustomHook(ab, source: source, context: context, in: engine)

        default:
            break
        }
    }

    private static func executeSpawn(
        _ ab: AbilityEntryDTO,
        source: PieceInstance,
        context: AbilityContext,
        in engine: BattleEngine
    ) {
        let count = max(1, min(8, ab.value == 0 ? 1 : ab.value))
        let sideParam = ab.stringParam("side")
        let spawnSide: Side = (sideParam == "enemy") ? source.side.opposite : source.side

        if let cost = ab.intParam("costHighestAllyHP"), cost > 0 {
            let allies = engine.board.pieces.filter { $0.side == source.side && !$0.definition.isKing && !$0.hpIsInfinity }
            if let idx = allies.max(by: { $0.hp < $1.hp }).flatMap({ cand in engine.board.pieces.firstIndex(where: { $0.uid == cand.uid }) }) {
                engine.board.pieces[idx].hp = max(1, engine.board.pieces[idx].hp - cost)
            }
        }

        let maxOnBoard = ab.intParam("maxOnBoard")
        var spawnedCount = 0
        for _ in 0..<count {
            let resolvedId: String
            if let pool = ab.stringParam("pool") {
                if pool == "randomGold" {
                    let golds = engine.pieceRepository.officialPieces.filter { $0.rarity == .gold && $0.acquisition == .pickable }
                    resolvedId = engine.rng.pick(from: golds)?.id ?? "official:piece:gold"
                } else {
                    let pickables = engine.pieceRepository.officialPieces.filter { $0.acquisition == .pickable && !$0.isKing }
                    resolvedId = engine.rng.pick(from: pickables)?.id ?? "official:piece:pawn"
                }
            } else {
                let raw = ab.stringParam("pieceId") ?? "official:piece:pawn"
                let targetRaw = (raw == "same") ? source.definitionId : raw
                resolvedId = engine.pieceRepository.findDefinition(for: targetRaw)?.id ?? "official:piece:pawn"
            }

            if let maxOnBoard {
                let currentCount = engine.board.pieces.filter { $0.definitionId == resolvedId }.count
                if currentCount >= maxOnBoard { break }
            }

            guard let spot = resolveSpawnPosition(rule: ab.targetRule, source: source, spawnSide: spawnSide, originPos: context.originPos, in: engine) else {
                break
            }
            let spawned = engine.board.spawn(definitionId: resolvedId, side: spawnSide, at: spot, repository: engine.pieceRepository)
            engine.emitVFX("buff", at: spot, label: spawned.definition.displayName)
            spawnedCount += 1
            triggerEnemyShinpanReaction(target: spawned, in: engine)
        }
        if spawnedCount > 0 {
            let defName = ab.stringParam("pieceId").flatMap { engine.pieceRepository.findDefinition(for: $0)?.displayName } ?? "駒"
            if ab.stringParam("pool") == nil {
                engine.appendLog("\(source.definition.displayName)が\(defName)を\(spawnedCount)体生成した", side: source.side)
            } else {
                engine.appendLog("\(source.definition.displayName)が駒を\(spawnedCount)体召喚した", side: source.side)
            }
        }
    }

    private static func executeCustomHook(
        _ ab: AbilityEntryDTO,
        source: PieceInstance,
        context: AbilityContext,
        in engine: BattleEngine
    ) {
        let eventId = ab.stringParam("eventId") ?? ""
        switch eventId {
        case "umaya_kyuusei":
            if let pos = firstEmptyAround(source.pos, in: engine.board) ?? firstEmptyTile(on: engine.board, preferredSide: source.side) {
                _ = engine.board.spawn(definitionId: "official:piece:kyuusei", side: source.side, at: pos, repository: engine.pieceRepository)
            }
            engine.emitVFX("warning", at: source.pos, label: "救世")
            engine.emitAudio("SE", slot: "se_warning")
            if source.side == .enemy {
                engine.forceDefeat(reason: "敵の馬屋が救世を生成！敗北…")
            } else {
                engine.forceVictory(reason: "自軍の馬屋が救世を生成！勝利！")
            }

        case "ippei_all_in":
            let pct = max(1, min(99, ab.value == 0 ? 50 : ab.value))
            if engine.rng.nextInt(upperBound: 100) < pct {
                _ = applyTransformEffect(source: source, targetUid: source.uid, intoDefinitionId: "official:piece:naripei", newSide: source.side, alwaysTrigger: true, in: engine)
            } else {
                handleDestruction(deadUid: source.uid, killer: nil, suppressOnDeath: false, emitDestroyVFX: true, in: engine)
            }

        case "nabeatsu_switch":
            let triggerNum = ab.value == 0 ? 3 : ab.value
            let matches = (engine.turn % triggerNum == 0) || String(engine.turn).contains("3")
            if matches, let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                let bonus = triggerNum
                engine.board.pieces[idx].atk += bonus
                engine.board.pieces[idx].customState["_nabeBonus"] = String(bonus)
                engine.emitVFX("buff", at: source.pos, label: "攻+\(bonus)")
            }

        case "nabeatsu_reset":
            if let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }),
               let raw = engine.board.pieces[idx].customState.removeValue(forKey: "_nabeBonus"),
               let bonus = Int(raw) {
                engine.board.pieces[idx].atk = max(0, engine.board.pieces[idx].atk - bonus)
            }

        case "shuushiki_set_kings_1":
            for idx in engine.board.pieces.indices where engine.board.pieces[idx].definition.isKing {
                engine.board.pieces[idx].hp = 1
                engine.emitVFX("warning", at: engine.board.pieces[idx].pos, label: "HP1")
            }
            engine.appendLog("両王城の体力が1になった", side: source.side)

        case "kamikaze_70pct":
            let pct = max(1, min(99, ab.value == 0 ? 70 : ab.value))
            if engine.rng.nextInt(upperBound: 100) < pct,
               let ek = engine.board.pieces.first(where: { $0.side != source.side && $0.definition.isKing }) {
                let dmg = max(1, ek.hp - 1)
                _ = applyDamageEffect(source: source, targetUid: ek.uid, damage: dmg, ignoreDefense: true, hitsKing: true, suppressOnDeath: false, in: engine)
                engine.appendLog("神風が敵王城に大打撃を与えた！", side: source.side)
            } else {
                engine.appendLog("神風は失敗に終わった", side: source.side)
                handleDestruction(deadUid: source.uid, killer: nil, suppressOnDeath: false, emitDestroyVFX: true, in: engine)
            }

        case "bakuma_attach_bombs":
            for idx in engine.board.pieces.indices where engine.board.pieces[idx].side != source.side && !engine.board.pieces[idx].definition.isKing {
                engine.board.pieces[idx].customState["_bomb"] = "1"
                engine.emitVFX("warning", at: engine.board.pieces[idx].pos, label: "爆弾")
            }

        case "bakuma_detonate_bombs":
            let targets = engine.board.pieces.filter { $0.side != source.side && $0.customState["_bomb"] == "1" }
            for t in targets {
                _ = applyDamageEffect(source: source, targetUid: t.uid, damage: 2, ignoreDefense: true, hitsKing: false, suppressOnDeath: false, in: engine)
            }

        case "bakuma_clear_bombs":
            for idx in engine.board.pieces.indices where engine.board.pieces[idx].side != source.side {
                engine.board.pieces[idx].customState.removeValue(forKey: "_bomb")
            }

        case "bakudan_explode":
            let targets = engine.board.pieces.filter { $0.uid != source.uid && isAdjacent1($0.pos, source.pos) }
            for t in targets {
                _ = applyDamageEffect(source: source, targetUid: t.uid, damage: 3, ignoreDefense: true, hitsKing: true, suppressOnDeath: false, in: engine)
            }
            handleDestruction(deadUid: source.uid, killer: nil, suppressOnDeath: false, emitDestroyVFX: true, in: engine)

        case "anzai_save":
            _ = tryTriggerAnzaiSave(forKingSide: source.side, in: engine)

        case "kaiji_check_promote":
            if source.hp <= 1 || engine.turn >= 4 {
                _ = applyForcePromote(targetUid: source.uid, in: engine)
            }

        case "tokai_zero_numadai_def":
            for idx in engine.board.pieces.indices where engine.board.pieces[idx].side != source.side && engine.board.pieces[idx].definitionId == "official:piece:numadai" {
                engine.board.pieces[idx].def = 0
                engine.emitVFX("buff", at: engine.board.pieces[idx].pos, label: "防0")
            }

        case "gon_janken":
            if engine.turn >= 5 {
                _ = applyForcePromote(targetUid: source.uid, in: engine)
            } else if let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                let roll = engine.rng.nextInt(upperBound: 3)
                if roll == 0 {
                    engine.board.pieces[idx].atk += 1
                    engine.emitVFX("buff", at: source.pos, label: "攻+1")
                }
            }

        case "iwami_cashout":
            if let kIdx = engine.board.pieces.firstIndex(where: { $0.side == source.side && $0.definition.isKing }) {
                engine.board.pieces[kIdx].hp += 3
                engine.board.pieces[kIdx].maxHP = max(engine.board.pieces[kIdx].maxHP, engine.board.pieces[kIdx].hp)
                engine.emitVFX("heal", at: engine.board.pieces[kIdx].pos, label: "+3")
            }

        case "tekkou_randomize":
            if let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                engine.board.pieces[idx].atk = 1 + engine.rng.nextInt(upperBound: 5)
                engine.board.pieces[idx].def = 1 + engine.rng.nextInt(upperBound: 5)
                engine.emitVFX("buff", at: source.pos, label: "変動")
            }

        case "maka_buff":
            if engine.turn % 3 == 0, let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                engine.board.pieces[idx].atk += 1
                engine.board.pieces[idx].def += 1
                engine.emitVFX("buff", at: source.pos, label: "+1")
            }

        case "shinpan_bribe_and_duel":
            if let enemyJudge = engine.board.pieces.first(where: { $0.side != source.side && $0.definitionId == "official:piece:shinpan" }) {
                engine.board.remove(uid: enemyJudge.uid)
                engine.board.remove(uid: source.uid)
                engine.appendLog("審判同士が対決し相打ちになった", side: source.side)
            }

        case "onin_ambush":
            if let spot = firstEmptyTile(on: engine.board, preferredSide: source.side.opposite),
               let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                engine.board.pieces[idx].pos = spot
                engine.emitVFX("buff", at: spot, label: "潜伏")
            }

        case "pay_highest_ally_hp":
            let cost = max(1, ab.value)
            let allies = engine.board.pieces.filter { $0.side == source.side && $0.uid != source.uid && !$0.hpIsInfinity }
            if let target = allies.filter({ !$0.definition.isKing }).max(by: { $0.hp < $1.hp }) ?? allies.max(by: { $0.hp < $1.hp }),
               let idx = engine.board.pieces.firstIndex(where: { $0.uid == target.uid }) {
                engine.board.pieces[idx].hp = max(1, engine.board.pieces[idx].hp - cost)
                engine.emitVFX("attack_hit", at: engine.board.pieces[idx].pos, label: "-\(cost)")
            }

        case "univa_upkeep":
            let usagimeCount = engine.board.pieces.filter { $0.side == source.side && $0.definitionId == "official:piece:usagime" }.count
            let upkeep = 1 + usagimeCount
            if let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                engine.board.pieces[idx].hp -= upkeep
                if engine.board.pieces[idx].hp <= 0 {
                    handleDestruction(deadUid: source.uid, killer: nil, suppressOnDeath: false, emitDestroyVFX: true, in: engine)
                }
            }

        case "univa_collapse":
            let shinshis = engine.board.pieces.filter { $0.side == source.side && $0.definitionId == "official:piece:shinshi" }
            for s in shinshis {
                _ = applyTransformEffect(source: source, targetUid: s.uid, intoDefinitionId: "official:piece:haijin", newSide: source.side.opposite, alwaysTrigger: true, in: engine)
            }
            let fishers = engine.board.pieces.filter { $0.side == source.side && ($0.definitionId == "official:piece:ryoushi" || $0.definitionId == "official:piece:usagime") }
            for f in fishers {
                _ = applyDestroyEffect(source: source, targetUid: f.uid, suppressOnDeath: false, ignoreResistances: true, in: engine)
            }

        case "shinshi_donate":
            let cost = max(1, ab.value == 0 ? 2 : ab.value)
            guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) else { return }
            if let univaIdx = engine.board.pieces.firstIndex(where: { $0.side == source.side && $0.definitionId == "official:piece:univa" }) {
                engine.board.pieces[univaIdx].hp += cost
                engine.board.pieces[univaIdx].maxHP = max(engine.board.pieces[univaIdx].maxHP, engine.board.pieces[univaIdx].hp)
                engine.emitVFX("heal", at: engine.board.pieces[univaIdx].pos, label: "+\(cost)")
            }
            engine.board.pieces[idx].hp -= cost
            if engine.board.pieces[idx].hp <= 0 {
                let deathPos = engine.board.pieces[idx].pos
                let side = engine.board.pieces[idx].side
                engine.board.remove(uid: source.uid)
                // 漁師と海を生成（海が存在しない場合のみ）
                if !engine.board.pieces.contains(where: { $0.side == side && $0.definitionId == "official:piece:umi" }),
                   let seaSpot = firstEmptyAround(deathPos, in: engine.board) ?? firstEmptyTile(on: engine.board, preferredSide: side) {
                    _ = engine.board.spawn(definitionId: "official:piece:umi", side: side, at: seaSpot, repository: engine.pieceRepository)
                }
                let fisherSpot = engine.board.piece(at: deathPos) == nil ? deathPos : (firstEmptyAround(deathPos, in: engine.board) ?? firstEmptyTile(on: engine.board, preferredSide: side))
                if let fisherSpot {
                    _ = engine.board.spawn(definitionId: "official:piece:ryoushi", side: side, at: fisherSpot, repository: engine.pieceRepository)
                    engine.emitVFX("transform", at: fisherSpot, label: "漁師")
                    engine.appendLog("紳士が漁師に転生した！", side: side)
                }
            }

        case "ryoushi_check_sea":
            let hasSea = engine.board.pieces.contains { $0.side == source.side && $0.definitionId == "official:piece:umi" }
            if !hasSea {
                handleDestruction(deadUid: source.uid, killer: nil, suppressOnDeath: false, emitDestroyVFX: true, in: engine)
            }

        case "roukyuu_flip_side":
            if let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                engine.board.pieces[idx].side = source.side.opposite
                engine.emitVFX("transform", at: source.pos, label: "反転")
            }

        case "curse_chain_vanish":
            let others = engine.board.pieces.filter { $0.side == source.side && $0.definitionId == "official:piece:curse" }
            for o in others {
                engine.board.remove(uid: o.uid)
            }

        case "oppen_doom":
            engine.emitVFX("warning", at: source.pos, label: "最終兵器")
            engine.emitAudio("SE", slot: "se_warning")
            engine.appendLog("乙変の最終兵器が発動した！", side: source.side)
            let targets = engine.board.pieces.filter { $0.side != source.side && !$0.definition.isKing }.sorted { sortKey($0) < sortKey($1) }
            for t in targets {
                let destroyed = applyDestroyEffect(source: source, targetUid: t.uid, suppressOnDeath: true, ignoreResistances: false, in: engine)
                if !destroyed && engine.board.piece(uid: t.uid) != nil {
                    _ = applyDamageEffect(source: source, targetUid: t.uid, damage: 99, ignoreDefense: true, hitsKing: false, suppressOnDeath: true, in: engine)
                }
            }

        case "sennou_convert":
            guard let target = context.target,
                  let tIdx = engine.board.pieces.firstIndex(where: { $0.uid == target.uid }),
                  !target.definition.isKing,
                  !target.resistances.contains(.effectImmune),
                  !target.resistances.contains(.transformImmune) else { return }
            if let sIdx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                engine.board.pieces[sIdx].customState["_usedOnce"] = "1"
            }
            engine.board.pieces[tIdx].side = source.side
            engine.emitVFX("transform", at: target.pos, label: "洗脳")
            engine.emitAudio("SE", slot: "se_transform")
            engine.appendLog("\(target.definition.displayName)を味方に引き込んだ！", side: source.side)

        case "fujii_awaken_honshogi":
            let map: [String: String] = [
                "official:piece:pawn": "official:piece:true_pawn",
                "official:piece:lance": "official:piece:true_lance",
                "official:piece:knight": "official:piece:true_knight",
                "official:piece:silver": "official:piece:true_silver",
                "official:piece:gold": "official:piece:true_gold",
                "official:piece:bishop": "official:piece:true_bishop",
                "official:piece:rook": "official:piece:true_rook"
            ]
            let candidates = engine.board.pieces.filter { $0.side == source.side && map[$0.definitionId] != nil }
            if let pick = engine.rng.pick(from: candidates), let nextId = map[pick.definitionId] {
                _ = applyTransformEffect(source: source, targetUid: pick.uid, intoDefinitionId: nextId, newSide: source.side, alwaysTrigger: true, in: engine)
            }

        case "genkin_pickup":
            if let mover = context.target,
               let mIdx = engine.board.pieces.firstIndex(where: { $0.uid == mover.uid }) {
                engine.board.pieces[mIdx].atk += 1
                engine.board.pieces[mIdx].hp += 2
                engine.board.pieces[mIdx].maxHP = max(engine.board.pieces[mIdx].maxHP, engine.board.pieces[mIdx].hp)
                engine.board.remove(uid: source.uid)
                engine.emitVFX("heal", at: mover.pos, label: "+2")
            }

        case "cannon_charm_female":
            if engine.rng.nextInt(upperBound: 100) < 50 {
                let adj = engine.board.pieces.filter { $0.side != source.side && !$0.definition.isKing && isAdjacent1($0.pos, source.pos) && !$0.resistances.contains(.effectImmune) }
                if let victim = engine.rng.pick(from: adj), let vIdx = engine.board.pieces.firstIndex(where: { $0.uid == victim.uid }) {
                    engine.board.pieces[vIdx].side = source.side
                    engine.emitVFX("transform", at: victim.pos, label: "魅了")
                }
            }

        case "spawn_poison_swamp":
            if let pos = context.originPos {
                engine.board.setTileStatus("毒沼", at: pos, turns: 99)
                engine.appendLog("毒沼が発生した", side: source.side)
            }

        case "mashou_charm_males":
            if engine.rng.nextInt(upperBound: 100) < 30 {
                let nearby = engine.board.pieces.filter {
                    $0.side != source.side && !$0.definition.isKing && chebyshev($0.pos, source.pos) <= 3 && !$0.resistances.contains(.effectImmune)
                }
                if let victim = engine.rng.pick(from: nearby), let vIdx = engine.board.pieces.firstIndex(where: { $0.uid == victim.uid }) {
                    engine.board.pieces[vIdx].side = source.side
                    engine.emitVFX("transform", at: victim.pos, label: "魅了")
                }
            }

        case "jashin_sacrifice":
            let sacrifices = engine.board.pieces.filter { $0.side == source.side && $0.uid != source.uid && isAdjacent1($0.pos, source.pos) }
            for s in sacrifices { engine.board.remove(uid: s.uid) }
            if !sacrifices.isEmpty, let ek = engine.board.pieces.first(where: { $0.side != source.side && $0.definition.isKing }) {
                _ = applyDamageEffect(source: source, targetUid: ek.uid, damage: 10, ignoreDefense: true, hitsKing: true, suppressOnDeath: false, in: engine)
            }

        case "seishin_sacrifice":
            let sacrifices = engine.board.pieces.filter { $0.side == source.side && $0.uid != source.uid && isAdjacent1($0.pos, source.pos) }
            for s in sacrifices { engine.board.remove(uid: s.uid) }
            if !sacrifices.isEmpty, let kIdx = engine.board.pieces.firstIndex(where: { $0.side == source.side && $0.definition.isKing }) {
                engine.board.pieces[kIdx].hp += 10
                engine.board.pieces[kIdx].maxHP = max(engine.board.pieces[kIdx].maxHP, engine.board.pieces[kIdx].hp)
                engine.emitVFX("heal", at: engine.board.pieces[kIdx].pos, label: "+10")
            }

        case "kibou_awaken":
            guard source.customState["_awakened"] != "1" else { return }
            if let kIdx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) {
                engine.board.pieces[kIdx].customState["_awakened"] = "1"
            }
            let kibouPos = source.pos
            engine.emitVFX("warning", at: kibouPos, label: "希望覚醒")
            engine.emitAudio("SE", slot: "se_warning")
            setBGMOverride(trackId: "bgm_override_hope", sourcePieceId: source.definitionId, in: engine)

            let alliesToClear = engine.board.pieces.filter {
                $0.side == source.side && !$0.definition.isKing && $0.uid != source.uid
            }
            for ally in alliesToClear {
                engine.board.remove(uid: ally.uid)
            }

            if let kingIdx = engine.board.pieces.firstIndex(where: { $0.side == source.side && $0.definition.isKing }) {
                let kingPos = engine.board.pieces[kingIdx].pos
                let targetHP = max(100, engine.board.pieces[kingIdx].hp + 99)
                engine.board.pieces[kingIdx].hp = targetHP
                engine.board.pieces[kingIdx].maxHP = max(engine.board.pieces[kingIdx].maxHP, targetHP)
                engine.emitVFX("heal", at: kingPos, label: "+99")
                engine.appendLog("希望が王城を99回復した！", side: source.side)
            }

            let heroes = [
                "official:piece:ichigeki",
                "official:piece:gojou",
                "official:piece:sousou",
                "official:piece:yuuji"
            ]
            for heroId in heroes {
                if let spawnPos = firstEmptyAround(kibouPos, in: engine.board) ?? nearestEmptyTile(to: kibouPos, on: engine.board) {
                    _ = engine.board.spawn(definitionId: heroId, side: source.side, at: spawnPos, repository: engine.pieceRepository)
                    engine.emitVFX("buff", at: spawnPos, label: "降臨")
                }
            }
            engine.appendLog("希望に満ち溢れた！四英雄が降臨した！", side: source.side)

        case "kyoka_6hits_strip":
            guard let idx = engine.board.pieces.firstIndex(where: { $0.uid == source.uid }) else { return }
            let hits = (Int(engine.board.pieces[idx].customState["_hitsTaken"] ?? "0") ?? 0) + 1
            engine.board.pieces[idx].customState["_hitsTaken"] = String(hits)
            if hits >= max(1, ab.value) {
                engine.board.pieces[idx].resistances.remove(.damageImmune)
                engine.board.pieces[idx].resistances.remove(.effectImmune)
                engine.emitVFX("warning", at: source.pos, label: "装甲解除")
                engine.appendLog("\(source.definition.displayName)の耐性が解除された！", side: source.side)
            }

        default:
            break
        }
    }

    private static func tryTriggerAnzaiSave(forKingSide side: Side, in engine: BattleEngine) -> Bool {
        guard let anzai = engine.board.pieces.first(where: { $0.side == side && $0.definitionId == "official:piece:anzai" }) else {
            return false
        }
        engine.board.remove(uid: anzai.uid)
        engine.emitVFX("guts", at: anzai.pos, label: "身代わり")
        engine.emitAudio("SE", slot: "se_guts")
        engine.appendLog("安西が王城の身代わりとなった！", side: side)
        return true
    }

    private static func triggerEnemyShinpanReaction(target: PieceInstance, in engine: BattleEngine) {
        if target.definition.isKing || target.resistances.contains(.effectImmune) { return }
        if let enemyJudge = engine.board.pieces.first(where: { $0.side != target.side && $0.definitionId == "official:piece:shinpan" }) {
            runAbilities(trigger: "onEnemySpawnOrTransform", source: enemyJudge, context: AbilityContext(target: target), in: engine)
        }
    }

    // MARK: - ターゲット・配置解決

    private static func resolveTargets(
        rule: String,
        params: [String: String]?,
        source: PieceInstance,
        context: AbilityContext,
        in engine: BattleEngine
    ) -> [PieceInstance] {
        let sideFilter = params?["side"]
        let onlyName = params?["onlyName"]
        let targetName = params?["targetName"]
        let excludeKing = params?["excludeKing"] == "true" || params?["excludeKing"] == "1"
        let onlyKing = params?["onlyKing"] == "true" || params?["onlyKing"] == "1"
        let excludeSelf = params?["excludeSelf"] == "true" || params?["excludeSelf"] == "1"
        let includeSelf = params?["includeSelf"] == "true" || params?["includeSelf"] == "1"
        let includeKing = params?["includeKing"] == "true" || params?["includeKing"] == "1"
        let inOwnZone = params?["inOwnZone"] == "true" || params?["inOwnZone"] == "1"
        let onlyPromotable = params?["onlyPromotable"] == "true" || params?["onlyPromotable"] == "1"
        let blockedByAlly = params?["blockedByAlly"] == "true" || params?["blockedByAlly"] == "1"
        let pickHighestHP = params?["pickHighestHP"] == "true" || params?["pickHighestHP"] == "1"
        let randomCount = params?["randomCount"].flatMap { Int($0) }

        var list: [PieceInstance] = []
        let forwardY = source.side == .player ? -1 : 1

        switch rule {
        case "self":
            if let live = engine.board.piece(uid: source.uid) { list = [live] }

        case "target":
            if let t = context.target, let live = engine.board.piece(uid: t.uid) { list = [live] }

        case "killer", "attacker":
            if let k = context.killer ?? context.target, let live = engine.board.piece(uid: k.uid) { list = [live] }

        case "allyKing":
            if let k = engine.board.pieces.first(where: { $0.side == source.side && $0.definition.isKing }) { list = [k] }

        case "enemyKing":
            if let k = engine.board.pieces.first(where: { $0.side != source.side && $0.definition.isKing }) { list = [k] }

        case "around1", "around2", "around3", "around4":
            let r = Int(rule.suffix(1)) ?? 1
            list = engine.board.pieces.filter { p in
                if p.uid == source.uid && !includeSelf { return false }
                return chebyshev(p.pos, source.pos) <= r
            }

        case "cardinal1":
            list = engine.board.pieces.filter { p in
                let d = abs(p.pos.x - source.pos.x) + abs(p.pos.y - source.pos.y)
                return d == 1
            }

        case "front1":
            let pos = BoardPos(x: source.pos.x, y: source.pos.y + forwardY)
            if let p = engine.board.piece(at: pos) { list = [p] }

        case "leftRight1":
            for dx in [-1, 1] {
                if let p = engine.board.piece(at: BoardPos(x: source.pos.x + dx, y: source.pos.y)) { list.append(p) }
            }

        case "forward2":
            for k in 1...2 {
                if let p = engine.board.piece(at: BoardPos(x: source.pos.x, y: source.pos.y + forwardY * k)) { list.append(p) }
            }

        case "forwardRow3":
            for dx in -1...1 {
                if let p = engine.board.piece(at: BoardPos(x: source.pos.x + dx, y: source.pos.y + forwardY)) { list.append(p) }
            }

        case "forwardFirstEnemy":
            var cy = source.pos.y + forwardY
            while cy >= 0 && cy < engine.board.height {
                if let p = engine.board.piece(at: BoardPos(x: source.pos.x, y: cy)) {
                    if p.side == source.side && blockedByAlly { break }
                    if p.side != source.side { list = [p]; break }
                }
                cy += forwardY
            }

        case "forwardLine":
            var cy = source.pos.y + forwardY
            while cy >= 0 && cy < engine.board.height {
                if let p = engine.board.piece(at: BoardPos(x: source.pos.x, y: cy)) {
                    if params?["hitsAllies"] == "true" || sideFilter == "all" || p.side != source.side {
                        list.append(p)
                    }
                }
                cy += forwardY
            }

        case "orthogonal":
            let dirs = [(0, -1), (0, 1), (-1, 0), (1, 0)]
            for (dx, dy) in dirs {
                var cx = source.pos.x + dx
                var cy = source.pos.y + dy
                while engine.board.isInside(BoardPos(x: cx, y: cy)) {
                    if let p = engine.board.piece(at: BoardPos(x: cx, y: cy)) { list.append(p) }
                    cx += dx; cy += dy
                }
            }

        case "diagonal":
            let dirs = [(-1, -1), (1, -1), (-1, 1), (1, 1)]
            for (dx, dy) in dirs {
                var cx = source.pos.x + dx
                var cy = source.pos.y + dy
                while engine.board.isInside(BoardPos(x: cx, y: cy)) {
                    if let p = engine.board.piece(at: BoardPos(x: cx, y: cy)) { list.append(p) }
                    cx += dx; cy += dy
                }
            }

        case "effectRange":
            for off in source.definition.effectRange {
                let dx = source.side == .enemy ? -off.dx : off.dx
                let dy = source.side == .enemy ? -off.dy : off.dy
                if let p = engine.board.piece(at: BoardPos(x: source.pos.x + dx, y: source.pos.y + dy)) { list.append(p) }
            }

        case "allAllies":
            list = engine.board.pieces.filter { $0.side == source.side && (includeKing || !$0.definition.isKing) }

        case "allEnemies":
            list = engine.board.pieces.filter { $0.side != source.side }

        case "allNonKings":
            list = engine.board.pieces.filter { !$0.definition.isKing }

        case "randomAlly":
            list = engine.board.pieces.filter { $0.side == source.side && $0.uid != source.uid }

        case "randomEnemy":
            list = engine.board.pieces.filter { $0.side != source.side }

        case "namedEnemy":
            if let name = targetName {
                list = engine.board.pieces.filter { $0.side != source.side && $0.definition.displayName == name }
            }

        case "ownZoneEnemies":
            list = engine.board.pieces.filter { $0.side != source.side && isInOwnTerritory($0.pos, relativeTo: source.side, height: engine.board.height) }

        case "enemyZoneAll":
            list = engine.board.pieces.filter { isInOpponentTerritory($0.pos, relativeTo: source.side, height: engine.board.height) }

        case "allyZone":
            list = engine.board.pieces.filter { isInOwnTerritory($0.pos, relativeTo: source.side, height: engine.board.height) }

        case "enemyZone":
            list = engine.board.pieces.filter { isInOpponentTerritory($0.pos, relativeTo: source.side, height: engine.board.height) }

        case "frontLine":
            let lineY = source.side == .player ? max(0, source.pos.y - 2) : min(engine.board.height - 1, source.pos.y + 2)
            list = engine.board.pieces.filter { abs($0.pos.y - lineY) <= 1 }

        default:
            break
        }

        // 共通フィルタ適用
        if let sideFilter {
            if sideFilter == "enemy" {
                list = list.filter { $0.side != source.side }
            } else if sideFilter == "ally" {
                list = list.filter { $0.side == source.side }
            }
        }
        if let onlyName {
            list = list.filter { $0.definition.displayName == onlyName }
        }
        if excludeKing {
            list = list.filter { !$0.definition.isKing }
        }
        if onlyKing {
            list = list.filter { $0.definition.isKing }
        }
        if excludeSelf {
            list = list.filter { $0.uid != source.uid }
        }
        if inOwnZone {
            list = list.filter { isInOwnTerritory($0.pos, relativeTo: source.side, height: engine.board.height) }
        }
        if onlyPromotable {
            list = list.filter { $0.definition.promotesTo != nil && !$0.resistances.contains(.promoteImmune) }
        }

        list.sort { sortKey($0) < sortKey($1) }

        if pickHighestHP, let maxHP = list.max(by: { $0.hp < $1.hp }) {
            return [maxHP]
        }
        if let randomCount, randomCount > 0 {
            var pool = list
            var picked: [PieceInstance] = []
            for _ in 0..<min(randomCount, pool.count) {
                let idx = engine.rng.nextInt(upperBound: pool.count)
                picked.append(pool.remove(at: idx))
            }
            return picked
        }
        if (rule == "randomAlly" || rule == "randomEnemy") && !list.isEmpty {
            return engine.rng.pick(from: list).map { [$0] } ?? []
        }
        return list
    }

    private static func resolveSpawnPosition(
        rule: String,
        source: PieceInstance,
        spawnSide: Side,
        originPos: BoardPos?,
        in engine: BattleEngine
    ) -> BoardPos? {
        let board = engine.board
        switch rule {
        case "originPos":
            if let originPos, board.isInside(originPos), board.piece(at: originPos) == nil { return originPos }
            return firstEmptyAround(source.pos, in: board)
        case "front1":
            let dy = source.side == .player ? -1 : 1
            let p = BoardPos(x: source.pos.x, y: source.pos.y + dy)
            return (board.isInside(p) && board.piece(at: p) == nil) ? p : nil
        case "leftRight1":
            for dx in [-1, 1] {
                let p = BoardPos(x: source.pos.x + dx, y: source.pos.y)
                if board.isInside(p) && board.piece(at: p) == nil { return p }
            }
            return nil
        case "cardinal1":
            return firstEmptyCardinal(source.pos, in: board)
        case "around1":
            return firstEmptyAround(source.pos, in: board)
        case "around2":
            return firstEmptyRadius(source.pos, radius: 2, in: board)
        case "allyKingAround":
            if let king = board.pieces.first(where: { $0.side == spawnSide && $0.definition.isKing }) {
                return firstEmptyAround(king.pos, in: board) ?? firstEmptyTile(on: board, preferredSide: spawnSide)
            }
            return firstEmptyTile(on: board, preferredSide: spawnSide)
        case "allyZone":
            return firstEmptyTile(on: board, preferredSide: source.side)
        case "enemyZone":
            return firstEmptyTile(on: board, preferredSide: source.side.opposite)
        case "randomEmpty":
            var empties: [BoardPos] = []
            for y in 0..<board.height {
                for x in 0..<board.width {
                    let p = BoardPos(x: x, y: y)
                    if board.piece(at: p) == nil { empties.append(p) }
                }
            }
            return engine.rng.pick(from: empties)
        default:
            return firstEmptyAround(source.pos, in: board) ?? firstEmptyTile(on: board, preferredSide: spawnSide)
        }
    }

    // MARK: - BGM オーバーライド管理（後勝ち・破壊後維持）

    public static func setBGMOverride(trackId: String, sourcePieceId: String, in engine: BattleEngine) {
        engine.activeBGMOverride = BGMOverride(trackId: trackId, sourcePieceId: sourcePieceId, appliedAtTurn: engine.turn)
        engine.emitAudio("BGM", slot: trackId)
    }

    // MARK: - 座標ヘルパー

    private static func chebyshev(_ a: BoardPos, _ b: BoardPos) -> Int {
        max(abs(a.x - b.x), abs(a.y - b.y))
    }

    private static func isAdjacent1(_ a: BoardPos, _ b: BoardPos) -> Bool {
        chebyshev(a, b) == 1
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

    private static func firstEmptyRadius(_ center: BoardPos, radius: Int, in board: BoardState) -> BoardPos? {
        for dy in -radius...radius {
            for dx in -radius...radius {
                if dx == 0 && dy == 0 { continue }
                let p = BoardPos(x: center.x + dx, y: center.y + dy)
                if board.isInside(p) && board.piece(at: p) == nil { return p }
            }
        }
        return nil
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
