import XCTest
@testable import ShogiLikeEngine

final class ShogiLikeEngineTests: XCTestCase {
    // MARK: - 既存互換テスト

    func testInitialBoardIs5x5WithKings() {
        let engine = BattleEngine()
        engine.startNewRun()
        XCTAssertEqual(engine.board.width, 5)
        XCTAssertEqual(engine.board.height, 5)
        XCTAssertEqual(engine.phase, .battle)
        XCTAssertEqual(engine.board.pieces.filter { $0.definition.isKing }.count, 2)
    }

    func testModOnAttackAndOnTakeDamageModifyRealBattleDamage() {
        let runtime = ModRuntime()
        runtime.evaluateScript(modId: "test.damage_boost", source: """
        registerPiece("pawn", {
            onAttack: function(ctx, self, target, dmg) {
                ctx.setState(target.uid, "shock", "2");
                return dmg + 2;
            }
        });
        """)

        let engine = BattleEngine(modRuntime: runtime)
        engine.board = BoardState(width: 5, height: 5)
        engine.phase = .battle
        engine.currentSide = .player

        _ = engine.board.spawn(definitionId: "king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        let enemyKing = engine.board.spawn(definitionId: "king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        _ = engine.board.spawn(definitionId: "pawn", side: .player, at: BoardPos(x: 2, y: 1))

        let moved = engine.executeMove(from: BoardPos(x: 2, y: 1), to: BoardPos(x: 2, y: 0))
        XCTAssertTrue(moved)
        XCTAssertEqual(engine.phase, .draft)
        XCTAssertNil(engine.board.piece(uid: enemyKing.uid))
        XCTAssertGreaterThanOrEqual(runtime.hookHitCounts["onAttack"] ?? 0, 1)
        XCTAssertGreaterThanOrEqual(runtime.hookHitCounts["onDead"] ?? 0, 1)
    }

    func testDraftAndNextLevelTransition() {
        let engine = BattleEngine()
        engine.startNewRun()
        engine.phase = .draft
        engine.draftChoices = DraftSystem.rollChoices(count: 3, seed: 42)
        engine.selectedDraftChoice = engine.draftChoices.first
        engine.placeDraftPiece(at: BoardPos(x: 0, y: 4))
        XCTAssertEqual(engine.level, 2)
        XCTAssertEqual(engine.phase, .battle)
    }

    // MARK: - CORE-01..10

    func testCoreDamageCalculationAndTurnOrder() {
        let engine = BattleEngine(seed: 123)
        engine.board = BoardState(width: 5, height: 5)
        engine.phase = .battle
        engine.currentSide = .player

        // CORE-01: ATK=5, DEF=2, HP=4 -> 3 damage, remaining HP 1
        var attacker = engine.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 0, y: 2))
        attacker.atk = 5
        var target = engine.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 0, y: 1))
        target.def = 2
        target.hp = 4
        XCTAssertEqual(AbilityEngine.computeAttackDamage(attacker: attacker, target: target, stageLevel: 1), 3)

        // CORE-02: ATK=1, DEF=5 -> 0 damage (no negative healing)
        attacker.atk = 1
        target.def = 5
        XCTAssertEqual(AbilityEngine.computeAttackDamage(attacker: attacker, target: target, stageLevel: 1), 0)

        // CORE-03: ignoreDefense -> ATK=3, DEF=99 -> 3 damage
        attacker.atk = 3
        target.def = 99
        attacker.resistances.insert(.ignoreDefense)
        XCTAssertEqual(AbilityEngine.computeAttackDamage(attacker: attacker, target: target, stageLevel: 1), 3)

        // SimpleAI 整合: defIsInfinity -> 0 damage
        attacker.resistances.remove(.ignoreDefense)
        target.defIsInfinity = true
        XCTAssertEqual(AbilityEngine.computeAttackDamage(attacker: attacker, target: target, stageLevel: 1), 0)

        // CORE-04: damageImmune -> 0 damage
        target.defIsInfinity = false
        target.def = 0
        target.resistances.insert(.damageImmune)
        XCTAssertEqual(AbilityEngine.computeAttackDamage(attacker: attacker, target: target, stageLevel: 1), 0)
        XCTAssertEqual(target.displayHP(notation: .infinity), "∞")
        XCTAssertEqual(target.displayHP(notation: .hyphen), "-")

        // CORE-10: ターン順序（playerMove -> enemyAuto -> playerAuto -> enemyMove）
        engine.startNewRun()
        engine.passTurn()
        engine.passTurn()
        XCTAssertEqual(engine.turnPhaseHistory, ["playerMove", "enemyAuto", "playerAuto", "enemyMove"])
    }

    func testCoreBoardExpansionAndVictoryConditions() {
        let engine = BattleEngine()
        // CORE-05: 5x5 -> 7x7 -> 9x9
        engine.startOfficialRun(config: GameModeConfig(), seed: 7)
        guard let firstChoice = engine.draftChoices.first else {
            return XCTFail("Expected initial draft choice")
        }
        engine.confirmAutoDraftChoice(firstChoice)
        XCTAssertEqual(engine.board.width, 5)
        XCTAssertEqual(engine.board.pieces.filter { $0.side == .player && $0.definitionId == "official:piece:pawn" }.count, 5)

        engine.setupStage(level: 4)
        XCTAssertEqual(engine.board.width, 7)
        XCTAssertEqual(engine.board.pieces.filter { $0.side == .player && $0.definitionId == "official:piece:pawn" }.count, 7)

        engine.setupStage(level: 6)
        XCTAssertEqual(engine.board.width, 9)
        XCTAssertEqual(engine.board.pieces.filter { $0.side == .player && $0.definitionId == "official:piece:pawn" }.count, 9)

        // CORE-08: 敵の非王駒全滅で勝利判定
        engine.board = BoardState(width: 5, height: 5)
        engine.phase = .battle
        engine.currentSide = .player
        _ = engine.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = engine.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        _ = engine.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 0, y: 2))
        _ = engine.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 0, y: 3))
        XCTAssertTrue(engine.executeMove(from: BoardPos(x: 0, y: 3), to: BoardPos(x: 0, y: 2)))
        XCTAssertEqual(engine.phase, .draft)
    }

    // MARK: - ABL-01..14

    func testAbilityEvasionDestroyNoMoveAndSuppressOnDeath() {
        let engine = BattleEngine(seed: 10)
        engine.board = BoardState(width: 5, height: 5)
        engine.phase = .battle
        engine.currentSide = .player
        _ = engine.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = engine.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))

        // ABL-01: 空蝉の回避（周囲空きマスあり）
        let utsusemi = engine.board.spawn(definitionId: "official:piece:utsusemi", side: .enemy, at: BoardPos(x: 0, y: 2))
        let pawn = engine.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 0, y: 3))
        let evadeRes = AbilityEngine.resolveDirectAttack(attackerUid: pawn.uid, targetUid: utsusemi.uid, to: utsusemi.pos, in: engine, isManualPlayer: true)
        XCTAssertTrue(evadeRes.evaded)
        XCTAssertFalse(evadeRes.destroyedTarget)
        XCTAssertNotEqual(engine.board.piece(uid: utsusemi.uid)?.pos, BoardPos(x: 0, y: 2))

        // ABL-02: ignoreEvasion（主盾）は空蝉を貫通
        let shujun = engine.board.spawn(definitionId: "official:piece:shujun", side: .player, at: BoardPos(x: 4, y: 3))
        let utsusemi2 = engine.board.spawn(definitionId: "official:piece:utsusemi", side: .enemy, at: BoardPos(x: 4, y: 2))
        let pierceRes = AbilityEngine.resolveDirectAttack(attackerUid: shujun.uid, targetUid: utsusemi2.uid, to: utsusemi2.pos, in: engine, isManualPlayer: true)
        XCTAssertFalse(pierceRes.evaded)
        XCTAssertTrue(pierceRes.destroyedTarget)

        // ABL-05: 破壊効果で撃破した場合は攻撃側は移動しない
        let evilSword = engine.board.spawn(definitionId: "official:piece:evil_sword", side: .player, at: BoardPos(x: 1, y: 3))
        let tank = engine.board.spawn(definitionId: "official:piece:tekka", side: .enemy, at: BoardPos(x: 1, y: 2))
        let destroyRes = AbilityEngine.resolveDirectAttack(attackerUid: evilSword.uid, targetUid: tank.uid, to: tank.pos, in: engine, isManualPlayer: true)
        XCTAssertTrue(destroyRes.destroyedByEffect)
        XCTAssertFalse(destroyRes.attackerMoved)
        XCTAssertEqual(engine.board.piece(uid: evilSword.uid)?.pos, BoardPos(x: 1, y: 3))

        // ABL-06: effectImmune に対する成らせるは例外貫通、promoteImmune は防ぐ
        let shujun2 = engine.board.spawn(definitionId: "official:piece:shujun", side: .player, at: BoardPos(x: 3, y: 3))
        if let sIdx = engine.board.pieces.firstIndex(where: { $0.uid == shujun2.uid }) {
            engine.board.pieces[sIdx].resistances.insert(.effectImmune)
        }
        XCTAssertTrue(AbilityEngine.applyForcePromote(targetUid: shujun2.uid, in: engine))
        XCTAssertEqual(engine.board.piece(uid: shujun2.uid)?.definitionId, "official:piece:nuni")
        XCTAssertTrue(engine.board.piece(uid: shujun2.uid)?.isPromotedRedText == true)

        // ABL-07: suppressOnDeath で龍頭の分裂を封止
        let ryuutou = engine.board.spawn(definitionId: "official:piece:ryuutou", side: .enemy, at: BoardPos(x: 3, y: 1))
        let beforeCount = engine.board.pieces.filter { $0.definitionId == "official:piece:ryuutou" }.count
        XCTAssertTrue(AbilityEngine.applyDestroyEffect(source: nil, targetUid: ryuutou.uid, suppressOnDeath: true, in: engine))
        let afterCount = engine.board.pieces.filter { $0.definitionId == "official:piece:ryuutou" }.count
        XCTAssertEqual(afterCount, beforeCount - 1)
    }

    func testAutoMoveHateAndAIMisreadAndPromotionChain() {
        // ABL-11: autoMoveHate（王城より主盾を最優先攻撃）
        let engine = BattleEngine(seed: 55)
        engine.board = BoardState(width: 5, height: 5)
        engine.phase = .battle
        _ = engine.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 3))
        let shujun = engine.board.spawn(definitionId: "official:piece:shujun", side: .player, at: BoardPos(x: 1, y: 3))
        let kihei = engine.board.spawn(definitionId: "official:piece:kihei", side: .enemy, at: BoardPos(x: 2, y: 2))
        AbilityEngine.runAutoMovePhase(for: .enemy, in: engine)
        XCTAssertEqual(engine.board.piece(uid: kihei.uid)?.pos, BoardPos(x: 2, y: 2))
        // 主盾は防御9で0ダメージだが、攻撃対象に選ばれた結果として王城のHPは3のまま
        XCTAssertEqual(engine.board.pieces.first(where: { $0.side == .player && $0.definition.isKing })?.hp, 3)
        XCTAssertNotNil(engine.board.piece(uid: shujun.uid))

        // ABL-12: AI誤認（葬送の脅威評価を低くする）
        let enemyPawn = engine.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 4, y: 2))
        let sousou = engine.board.spawn(definitionId: "official:piece:sousou", side: .player, at: BoardPos(x: 4, y: 3))
        let pawnTarget = engine.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 3, y: 3))
        let sScore = SimpleAI.score(move: MoveOption(from: enemyPawn.pos, to: sousou.pos, isAttack: true), in: engine, side: .enemy)
        let pScore = SimpleAI.score(move: MoveOption(from: enemyPawn.pos, to: pawnTarget.pos, isAttack: true), in: engine, side: .enemy)
        XCTAssertLessThan(sScore, pScore)

        // ABL-14: 鞠男 7段階（元駒+6段成り）チェーン
        let mario = PieceRepository.shared.definition(for: "official:piece:mario")
        XCTAssertEqual(mario.promotionChain.count, 6)
        XCTAssertEqual(mario.promotionChain.last, "official:piece:hoshi_mario")
    }

    // MARK: - SEC-01..05 & STG-04..09

    func testSecretPiecesIchigekiGojouSousouKisei() {
        // SEC-01: 一撃 -> 2147483647 ダメージ + beam_cyan_white VFX
        let e1 = BattleEngine(seed: 1)
        e1.board = BoardState(width: 5, height: 5)
        e1.phase = .battle
        e1.currentSide = .player
        var vfxCaptured: [String] = []
        e1.onVFXEvent = { kind, _, _ in vfxCaptured.append(kind) }
        _ = e1.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = e1.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let ichigeki = e1.board.spawn(definitionId: "official:piece:ichigeki", side: .player, at: BoardPos(x: 3, y: 1))
        let shuumatsu = e1.board.spawn(definitionId: "official:piece:shuumatsu", side: .enemy, at: BoardPos(x: 3, y: 0))
        let res = AbilityEngine.resolveDirectAttack(attackerUid: ichigeki.uid, targetUid: shuumatsu.uid, to: shuumatsu.pos, in: e1, isManualPlayer: true)
        XCTAssertEqual(res.damageDealt, 2147483647)
        XCTAssertTrue(vfxCaptured.contains("beam_cyan_white"))

        // SEC-02: 五条開幕前方ビーム 999 ダメージで Lv1 敵王城即破壊
        let e2 = BattleEngine(seed: 2)
        e2.board = BoardState(width: 5, height: 5)
        e2.phase = .battle
        _ = e2.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        let eKing = e2.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        _ = e2.board.spawn(definitionId: "official:piece:gojou", side: .player, at: BoardPos(x: 2, y: 3))
        AbilityEngine.runBattleStartEvents(in: e2)
        XCTAssertNil(e2.board.piece(uid: eKing.uid))
        XCTAssertEqual(e2.phase, .draft)

        // SEC-03: 葬送 開幕「花畑」生成 + ターン終了時前方直線99ダメが敵王城にも命中
        let e3 = BattleEngine(seed: 3)
        e3.board = BoardState(width: 5, height: 5)
        e3.phase = .battle
        _ = e3.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        let e3King = e3.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 0, y: 0))
        _ = e3.board.spawn(definitionId: "official:piece:sousou", side: .player, at: BoardPos(x: 0, y: 4))
        AbilityEngine.runBattleStartEvents(in: e3)
        XCTAssertTrue(e3.board.pieces.contains { $0.definitionId == "official:piece:hanabatake" })
        AbilityEngine.runTurnEndEvents(in: e3)
        XCTAssertNil(e3.board.piece(uid: e3King.uid))

        // SEC-04: 輝星 BGM 変更は破壊後も維持され、星鞠で後勝ち上書き可能
        let e4 = BattleEngine(seed: 4)
        e4.board = BoardState(width: 5, height: 5)
        e4.phase = .battle
        _ = e4.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = e4.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let kisei = e4.board.spawn(definitionId: "official:piece:kisei_star", side: .player, at: BoardPos(x: 0, y: 4))
        AbilityEngine.runBattleStartEvents(in: e4)
        XCTAssertEqual(e4.currentBGMTrackID, "bgm_override_shining_star")
        e4.board.remove(uid: kisei.uid)
        XCTAssertEqual(e4.currentBGMTrackID, "bgm_override_shining_star")
        AbilityEngine.setBGMOverride(trackId: "bgm_override_hoshi_mari", sourcePieceId: "official:piece:hoshi_mario", in: e4)
        XCTAssertEqual(e4.currentBGMTrackID, "bgm_override_hoshi_mari")
    }

    func testStageGimmicksUmayaHydraOppenMaouSeiteiAndShuumatsu20T() {
        // STG-04: Lv8 敵「馬屋」33ターン目 -> 救世生成で強制敗北
        let eUmaya = BattleEngine(seed: 8)
        eUmaya.setupStage(level: 8)
        eUmaya.advanceToTurnForTesting(33)
        XCTAssertEqual(eUmaya.phase, .defeat)

        // STG-05: Lv9 龍頭の死亡時分裂（通常は周囲2体生成）
        let eHydra = BattleEngine(seed: 9)
        eHydra.board = BoardState(width: 5, height: 5)
        eHydra.phase = .battle
        _ = eHydra.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eHydra.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let head = eHydra.board.spawn(definitionId: "official:piece:ryuutou", side: .enemy, at: BoardPos(x: 2, y: 2))
        XCTAssertTrue(AbilityEngine.applyDestroyEffect(source: nil, targetUid: head.uid, suppressOnDeath: false, in: eHydra))
        XCTAssertEqual(eHydra.board.pieces.filter { $0.definitionId == "official:piece:ryuutou" }.count, 2)

        // STG-08: Lv15 聖帝 20T -> 味方帯子出現 & 聖杯が敵王城 HP+20
        let eSeitei = BattleEngine(seed: 15)
        eSeitei.setupStage(level: 15)
        let enemyKingBefore = eSeitei.board.pieces.first(where: { $0.side == .enemy && $0.definition.isKing })?.hp ?? 0
        eSeitei.advanceToTurnForTesting(20)
        XCTAssertTrue(eSeitei.board.pieces.contains { $0.side == .player && $0.definitionId == "official:piece:obiko" })
        let enemyKingAfter = eSeitei.board.pieces.first(where: { $0.side == .enemy && $0.definition.isKing })?.hp ?? 0
        XCTAssertEqual(enemyKingAfter, enemyKingBefore + 20)

        // STG-09: Lv17 終末 20T 希望覚醒 -> 王城HP 100 / 一撃・五条・葬送・勇次 召喚 / 終末撃破後も残敵全滅まで継続
        let eEnd = BattleEngine(seed: 17)
        eEnd.setupStage(level: 17)
        if let pKingIdx = eEnd.board.pieces.firstIndex(where: { $0.side == .player && $0.definition.isKing }) {
            eEnd.board.pieces[pKingIdx].hp = 1
        }
        eEnd.advanceToTurnForTesting(20)
        XCTAssertEqual(eEnd.board.pieces.first(where: { $0.side == .player && $0.definition.isKing })?.hp, 100)
        XCTAssertTrue(eEnd.board.pieces.contains { $0.definitionId == "official:piece:ichigeki" })
        XCTAssertTrue(eEnd.board.pieces.contains { $0.definitionId == "official:piece:gojou" })
        XCTAssertTrue(eEnd.board.pieces.contains { $0.definitionId == "official:piece:sousou" })
        XCTAssertTrue(eEnd.board.pieces.contains { $0.definitionId == "official:piece:yuuji" })
        // 終末を破壊しても使徒が残っているため勝利しない
        if let boss = eEnd.board.pieces.first(where: { $0.definitionId == "official:piece:shuumatsu" }) {
            eEnd.board.remove(uid: boss.uid)
            eEnd.checkMatchEndAfterAction(lastAttackerSide: .player, lastDefenderSide: .enemy)
        }
        XCTAssertEqual(eEnd.phase, .battle)
    }

    // MARK: - SYS-01..05 & 遅延ロード / セーブ復元

    func testLazyFanmadeLoadAndSaveRestoreAndPureUnlock() throws {
        // 遅延ロード確認
        let repo = PieceRepository(loadBundledResources: true)
        XCTAssertEqual(repo.officialPieces.count, 205)
        XCTAssertFalse(repo.isFanmadeLoaded)
        repo.ensureFanmadeLoaded()
        XCTAssertTrue(repo.isFanmadeLoaded)
        XCTAssertGreaterThan(repo.fanmadePieces.count, 0)

        // SYS-03: 途中保存（rngState + activeBGMOverride）復元
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ShogiLikeTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let saveMgr = SaveManager(baseDirectory: tmpDir)

        let engine = BattleEngine(seed: 999)
        engine.startOfficialRun(config: GameModeConfig(), seed: 999)
        AbilityEngine.setBGMOverride(trackId: "bgm_override_shining_star", sourcePieceId: "official:piece:kisei_star", in: engine)
        _ = engine.rng.next()
        let savedState = engine.rng.state
        let save = engine.makeMidRunSave(activeModPackIDs: [])
        saveMgr.saveMidRun(save)

        let loaded = try XCTUnwrap(saveMgr.loadMidRun())
        let restored = BattleEngine(seed: 1)
        restored.restore(from: loaded)
        XCTAssertEqual(restored.rng.state, savedState)
        XCTAssertEqual(restored.currentBGMTrackID, "bgm_override_shining_star")

        // SYS-04: 妄想/Modクリアは公式アンロックフラグを更新しない
        let fanProg = saveMgr.recordClear(
            config: GameModeConfig(difficulty: .hard, includeFanmadePieces: true),
            activeModPackIDs: [],
            seed: 1,
            totalTurns: 20,
            totalMoves: 40,
            playerName: "テスト"
        )
        XCTAssertFalse(fanProg.secretRareUnlocked)
        XCTAssertFalse(fanProg.backFlag1Unlocked)

        let officialProg = saveMgr.recordClear(
            config: GameModeConfig(difficulty: .hard),
            activeModPackIDs: [],
            seed: 2,
            totalTurns: 20,
            totalMoves: 40,
            playerName: "テスト"
        )
        XCTAssertTrue(officialProg.secretRareUnlocked)
        XCTAssertTrue(officialProg.backFlag1Unlocked)
        XCTAssertTrue(officialProg.backFlag2Unlocked)
    }

    func testDraftGuaranteedRaritiesAndModeExclusivity() {
        let hardWithSecret = GameModeConfig(difficulty: .hard, enableSecretDraft: true)
        XCTAssertFalse(hardWithSecret.enableSecretDraft)
        let backWithSecret = GameModeConfig(backFlagEnemyCastleHP: true, enableSecretDraft: true)
        XCTAssertFalse(backWithSecret.enableSecretDraft)

        let silverChoices = DraftSystem.rollChoices(pickIndex: 2, completedLevel: 2, config: GameModeConfig(), seed: 101)
        XCTAssertEqual(silverChoices.count, 3)
        XCTAssertTrue(silverChoices.allSatisfy { $0.definition.rarity == .silver })

        let goldChoices = DraftSystem.rollChoices(pickIndex: 9, completedLevel: 9, config: GameModeConfig(difficulty: .normal), seed: 202)
        XCTAssertEqual(goldChoices.count, 3)
        XCTAssertTrue(goldChoices.allSatisfy { $0.definition.rarity == .gold })

        let hardPool = PieceRepository.shared.draftPool(for: GameModeConfig(difficulty: .hard), completedLevel: 8, pickIndex: 8)
        XCTAssertFalse(hardPool.contains { $0.rarity == .gold })

        let backConfig = GameModeConfig(backFlagEnemyCastleHP: true, backFlagPlayerCastleCarryOver: true)
        let hopeChoices = DraftSystem.rollChoices(pickIndex: 16, completedLevel: 16, config: backConfig, seed: 303)
        XCTAssertEqual(hopeChoices.count, 1)
        XCTAssertEqual(hopeChoices.first?.definition.id, "official:piece:kibou")
    }

    func testReviewFixesNonReplacementDestroyAIScoreAndSingleRoundSpawner() {
        // 1. SimpleAI: 攻撃時破壊効果を持つ邪剣は damageImmune 相手（dmg == 0）でも -10 減点されない
        let e1 = BattleEngine(seed: 12)
        e1.board = BoardState(width: 5, height: 5)
        e1.phase = .battle
        let evilSword = e1.board.spawn(definitionId: "official:piece:evil_sword", side: .enemy, at: BoardPos(x: 2, y: 1))
        let majuu = e1.board.spawn(definitionId: "official:piece:majuu", side: .player, at: BoardPos(x: 2, y: 2))
        let aiScore = SimpleAI.score(move: MoveOption(from: evilSword.pos, to: majuu.pos, isAttack: true), in: e1, side: .enemy)
        XCTAssertGreaterThan(aiScore, 0)

        // 2. 砲台の定期生成は 1 ラウンド 1 回（currentSide == .player 時のみ）
        let e2 = BattleEngine(seed: 13)
        e2.board = BoardState(width: 5, height: 5)
        e2.phase = .battle
        e2.currentSide = .enemy
        _ = e2.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = e2.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        _ = e2.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 2, y: 1))
        _ = e2.board.spawn(definitionId: "official:piece:cannon_platform", side: .player, at: BoardPos(x: 0, y: 4))
        AbilityEngine.runTurnStartEvents(in: e2)
        XCTAssertNil(e2.board.piece(at: BoardPos(x: 0, y: 3)))
        e2.currentSide = .player
        AbilityEngine.runTurnStartEvents(in: e2)
        XCTAssertEqual(e2.board.piece(at: BoardPos(x: 0, y: 3))?.definitionId, "official:piece:lance")
    }

    func testFanmadeSecretExcludedFromNormalDraft() {
        let config = GameModeConfig(difficulty: .normal, includeFanmadePieces: true)
        let pool = PieceRepository.shared.draftPool(
            for: config,
            completedLevel: 8,
            pickIndex: 8
        )
        XCTAssertFalse(pool.contains { $0.source == .fanmade && $0.rarity == .secret })
        let silverPool = PieceRepository.shared.draftPool(
            for: config,
            completedLevel: 2,
            pickIndex: 2
        )
        XCTAssertFalse(silverPool.contains { $0.source == .fanmade && $0.rarity == .secret })
    }

    // MARK: - 敵攻撃圏・警告マス・陣営別ログ・速度定数

    func testEnemyThreatenedPositionsAndWarningTiles() {
        let engine = BattleEngine(seed: 77)
        engine.board = BoardState(width: 5, height: 5)
        engine.phase = .battle
        engine.currentSide = .player

        _ = engine.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = engine.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        _ = engine.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 1, y: 1))
        _ = engine.board.spawn(definitionId: "official:piece:rook", side: .enemy, at: BoardPos(x: 0, y: 0))
        _ = engine.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 0, y: 2))
        _ = engine.board.spawn(definitionId: "official:piece:jirai", side: .enemy, at: BoardPos(x: 4, y: 1))
        engine.board.setTileStatus("毒沼", at: BoardPos(x: 3, y: 3), turns: 5)

        // 敵歩兵の前方 (1, 2) は脅威圏
        let threatenedNow = engine.enemyThreatenedPositions
        XCTAssertTrue(threatenedNow.contains(BoardPos(x: 1, y: 2)))
        // 自軍歩兵が (0, 2) を塞いでいるため (0, 3) は現在非脅威
        XCTAssertFalse(threatenedNow.contains(BoardPos(x: 0, y: 3)))
        // 自軍歩兵 (0, 2) が動いた場合、敵飛車のスライド貫通で (0, 3) も脅威圏に入る
        let threatenedVacating = engine.enemyThreatenedPositions(vacating: BoardPos(x: 0, y: 2))
        XCTAssertTrue(threatenedVacating.contains(BoardPos(x: 0, y: 3)))

        // 用途B: 地雷と毒沼が警告マス集合に入る
        let warnings = engine.warningTilePositions
        XCTAssertTrue(warnings.contains(BoardPos(x: 3, y: 3)))
        XCTAssertTrue(warnings.contains(BoardPos(x: 4, y: 1)))
    }

    func testBattleLogEntriesSideColoringAndSaveRestore() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ShogiLikeLogTest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let saveMgr = SaveManager(baseDirectory: tmpDir)

        let engine = BattleEngine(seed: 88)
        engine.startOfficialRun(config: GameModeConfig(), seed: 88)
        engine.appendLog("味方の攻撃ログ", side: .player)
        engine.appendLog("敵の出現ログ", side: .enemy)

        XCTAssertEqual(engine.battleLogEntries.last?.side, .enemy)
        XCTAssertEqual(engine.battleLogEntries.dropLast().last?.side, .player)

        let save = engine.makeMidRunSave(activeModPackIDs: [])
        saveMgr.saveMidRun(save)
        let loaded = try XCTUnwrap(saveMgr.loadMidRun())
        let restored = BattleEngine(seed: 1)
        restored.restore(from: loaded)
        XCTAssertEqual(restored.battleLogEntries.last?.text, "敵の出現ログ")
        XCTAssertEqual(restored.battleLogEntries.last?.side, .enemy)
        XCTAssertEqual(restored.battleLogEntries.dropLast().last?.side, .player)
    }

    func testAnimationSpeedConstants() {
        XCTAssertEqual(AnimationSpeed.normal.displayName, "普通")
        XCTAssertEqual(AnimationSpeed.fast.displayName, "高速")
        XCTAssertEqual(AnimationSpeed.normal.aiThinkDelay, 0.45, accuracy: 0.001)
        XCTAssertEqual(AnimationSpeed.fast.aiThinkDelay, 0.12, accuracy: 0.001)
        XCTAssertEqual(AnimationSpeed.normal.autoMoveDelay, 0.25, accuracy: 0.001)
        XCTAssertEqual(AnimationSpeed.fast.autoMoveDelay, 0.08, accuracy: 0.001)
    }
}
