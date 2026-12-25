import Foundation

/// 敵手動AI（`docs/11_AI_BEHAVIOR_SPEC.md` 準拠）。
/// ダメージ評価は `AbilityEngine.computeAttackDamage` を共有し、同点時は `engine.rng` で決定論的タイブレークする。
public enum SimpleAI {
    public static func chooseMove(in engine: BattleEngine, side: Side) -> MoveOption? {
        let moves = engine.allLegalMoves(for: side)
            .filter { move in
                guard let target = engine.board.piece(at: move.to) else { return true }
                // AI隠蔽（漁師・海・藤井・刺客・帯子）は敵AI手動攻撃の対象外
                if side == .enemy && target.resistances.contains(.aiHidden) {
                    return false
                }
                return true
            }
            .sorted { lhs, rhs in
                (lhs.from.y, lhs.from.x, lhs.to.y, lhs.to.x) < (rhs.from.y, rhs.from.x, rhs.to.y, rhs.to.x)
            }

        guard !moves.isEmpty else { return nil }

        var bestScore = Int.min
        var bestMoves: [MoveOption] = []

        for move in moves {
            let s = score(move: move, in: engine, side: side)
            if s > bestScore {
                bestScore = s
                bestMoves = [move]
            } else if s == bestScore {
                bestMoves.append(move)
            }
        }

        // 同点時は共有 PRNG で決定論的に 1 手選択
        return engine.rng.pick(from: bestMoves)
    }

    public static func score(move: MoveOption, in engine: BattleEngine, side: Side) -> Int {
        var s = 0
        guard let mover = engine.board.piece(at: move.from) else { return -999 }
        if let target = engine.board.piece(at: move.to) {
            let dmg = AbilityEngine.computeAttackDamage(
                attacker: mover,
                target: target,
                stageLevel: engine.level
            )
            // 無意味な 0 ダメージ特攻を減点（ただし攻撃時破壊効果持ちで破壊が通る対象は有効評価）
            if dmg == 0 {
                let canDestroyByEffect = AbilityEngine.hasNonDamageAttackEffect(for: mover)
                    && !target.resistances.contains(.destroyImmune)
                    && !target.resistances.contains(.effectImmune)
                if canDestroyByEffect {
                    s += 30
                } else {
                    s -= 10
                }
            } else {
                s += 20 + min(dmg, 50) * 5
            }
            if target.definition.isKing && dmg > 0 { s += 200 }
            if dmg > 0 && !target.hpIsInfinity && dmg >= target.hp {
                s += 40
                switch target.definition.rarity {
                case .secret: s += 30
                case .gold: s += 20
                case .silver: s += 10
                default: break
                }
            }
            // AI誤認（葬送）は脅威度をコモン未満として低く見積もる
            if target.resistances.contains(.aiMisread) {
                s -= 80
            }
        }
        // 前進ボーナス
        if side == .enemy {
            s += (move.to.y - move.from.y) * 4
        } else {
            s += (move.from.y - move.to.y) * 4
        }
        return s
    }
}
