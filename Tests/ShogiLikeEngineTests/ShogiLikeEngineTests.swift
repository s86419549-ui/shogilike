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

    // MARK: - 公式205駒 移動＆能力検証 / 妄想コンパイラ検証 / BGM & ログ検証

    func testOfficial205MovementAndCompiledAbilities() {
        let repo = PieceRepository.shared
        let formerlyBrokenIds = [
            "official:piece:kyoufu", "official:piece:kurofu", "official:piece:shirofu",
            "official:piece:onifu", "official:piece:majuu", "official:piece:tekka",
            "official:piece:wanashi", "official:piece:kotori", "official:piece:kinsen",
            "official:piece:fuchin", "official:piece:kaiji", "official:piece:azarashi",
            "official:piece:zoushoku", "official:piece:fuhai", "official:piece:kifu"
        ]
        for id in formerlyBrokenIds {
            let def = repo.definition(for: id)
            XCTAssertFalse(def.isStatic, "\(id) must not be static")
            XCTAssertTrue(!def.moves.isEmpty || !def.slideDirections.isEmpty, "\(id) must have move offsets")
        }

        // 教師: 3ターン目に自陣の成り可能味方（歩兵）を成らせる
        let eTeacher = BattleEngine(seed: 1)
        eTeacher.board = BoardState(width: 5, height: 5)
        eTeacher.phase = .battle
        eTeacher.currentSide = .player
        _ = eTeacher.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eTeacher.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        _ = eTeacher.board.spawn(definitionId: "official:piece:kyoushi", side: .player, at: BoardPos(x: 0, y: 4))
        let student = eTeacher.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 1, y: 4))
        eTeacher.advanceToTurnForTesting(3)
        XCTAssertTrue(eTeacher.board.piece(uid: student.uid)?.isPromotedRedText == true)

        // 紳士: 毎ターンHP2消費で4ターン後に海＋漁師へ転生
        let eShinshi = BattleEngine(seed: 2)
        eShinshi.board = BoardState(width: 5, height: 5)
        eShinshi.phase = .battle
        eShinshi.currentSide = .player
        _ = eShinshi.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eShinshi.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        _ = eShinshi.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 4, y: 0))
        _ = eShinshi.board.spawn(definitionId: "official:piece:shinshi", side: .player, at: BoardPos(x: 0, y: 4))
        for t in 1...4 {
            eShinshi.advanceToTurnForTesting(t)
        }
        XCTAssertTrue(eShinshi.board.pieces.contains { $0.definitionId == "official:piece:ryoushi" && $0.side == .player })
        XCTAssertTrue(eShinshi.board.pieces.contains { $0.definitionId == "official:piece:umi" && $0.side == .player })

        // 火鞠: 移動後に周囲2マス敵へ1ダメージ & 被弾生存で超鞠に変化
        let eMario = BattleEngine(seed: 3)
        eMario.board = BoardState(width: 5, height: 5)
        eMario.phase = .battle
        eMario.currentSide = .player
        _ = eMario.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eMario.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let hiMario = eMario.board.spawn(definitionId: "official:piece:hi_mario", side: .player, at: BoardPos(x: 0, y: 3))
        let dummy = eMario.board.spawn(definitionId: "official:piece:tekka", side: .enemy, at: BoardPos(x: 0, y: 1))
        let dummyHPBefore = dummy.hp
        AbilityEngine.triggerAfterMoveEffects(piece: hiMario, from: BoardPos(x: 0, y: 4), in: eMario)
        XCTAssertEqual(eMario.board.piece(uid: dummy.uid)?.hp, dummyHPBefore - 1)
        let ePawn = eMario.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 0, y: 2))
        _ = AbilityEngine.resolveDirectAttack(attackerUid: ePawn.uid, targetUid: hiMario.uid, to: hiMario.pos, in: eMario, isManualPlayer: false)
        XCTAssertEqual(eMario.board.piece(uid: hiMario.uid)?.definitionId, "official:piece:chou_mario")

        // 博之 -> 3ターン目に論破へ成り、敵非王駒を廃人へ変化させる
        let eHiroyuki = BattleEngine(seed: 4)
        eHiroyuki.board = BoardState(width: 5, height: 5)
        eHiroyuki.phase = .battle
        eHiroyuki.currentSide = .player
        _ = eHiroyuki.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eHiroyuki.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let hiro = eHiroyuki.board.spawn(definitionId: "official:piece:hiroyuki", side: .player, at: BoardPos(x: 0, y: 4))
        let targetEnemy = eHiroyuki.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 4, y: 1))
        eHiroyuki.advanceToTurnForTesting(3)
        XCTAssertEqual(eHiroyuki.board.piece(uid: hiro.uid)?.definitionId, "official:piece:ronpa")
        XCTAssertEqual(eHiroyuki.board.piece(uid: targetEnemy.uid)?.definitionId, "official:piece:haijin")

        // 十三: 能動ターゲット能力で王城HP1消費し敵非王駒へ99ダメージ
        let e13 = BattleEngine(seed: 5)
        e13.board = BoardState(width: 5, height: 5)
        e13.phase = .battle
        e13.currentSide = .player
        let pKing13 = e13.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = e13.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let juusan = e13.board.spawn(definitionId: "official:piece:juusan", side: .player, at: BoardPos(x: 0, y: 4))
        let enemyTarget = e13.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 4, y: 1))
        XCTAssertTrue(e13.legalMoves(for: juusan, isManualPlayerAction: true).contains { $0.to == enemyTarget.pos })
        XCTAssertTrue(e13.executeMove(from: juusan.pos, to: enemyTarget.pos))
        XCTAssertNil(e13.board.piece(uid: enemyTarget.uid))
        XCTAssertEqual(e13.board.piece(uid: pKing13.uid)?.hp, pKing13.hp - 1)

        // 洗脳: 1バトル1回、王城HP1消費で敵非王駒を味方に寝返らせる
        let eBrain = BattleEngine(seed: 6)
        eBrain.board = BoardState(width: 5, height: 5)
        eBrain.phase = .battle
        eBrain.currentSide = .player
        _ = eBrain.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eBrain.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let sennou = eBrain.board.spawn(definitionId: "official:piece:sennou", side: .player, at: BoardPos(x: 0, y: 4))
        let brainTarget = eBrain.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 4, y: 1))
        XCTAssertTrue(eBrain.executeMove(from: sennou.pos, to: brainTarget.pos))
        XCTAssertEqual(eBrain.board.piece(uid: brainTarget.uid)?.side, .player)
        if let updatedSennou = eBrain.board.piece(uid: sennou.uid) {
            XCTAssertTrue(eBrain.legalMoves(for: updatedSennou, isManualPlayerAction: true).isEmpty)
        }

        // 神風: バトル開始時、成功（敵王城HP1）または失敗（自壊）のいずれかを発動
        let eKami = BattleEngine(seed: 7)
        eKami.board = BoardState(width: 5, height: 5)
        eKami.phase = .battle
        _ = eKami.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        let eKamiKing = eKami.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let kami = eKami.board.spawn(definitionId: "official:piece:kamikaze", side: .player, at: BoardPos(x: 0, y: 4))
        AbilityEngine.runBattleStartEvents(in: eKami)
        let kamiTriggered = (eKami.board.piece(uid: eKamiKing.uid)?.hp == 1) || (eKami.board.piece(uid: kami.uid) == nil)
        XCTAssertTrue(kamiTriggered)
    }

    func testFanmadeCompilerSlideAndAbilities() throws {
        let repo = PieceRepository.shared
        repo.ensureFanmadeLoaded()

        let sliders = repo.fanmadePieces.filter { !$0.slideDirections.isEmpty && $0.supportTier != .tierC && !$0.isManualMoveDisabled }
        XCTAssertGreaterThanOrEqual(sliders.count, 100)

        // スライド持ち妄想駒の複数マス移動を確認
        let sliderDef = try XCTUnwrap(sliders.first)
        let eSlide = BattleEngine(seed: 10)
        eSlide.board = BoardState(width: 5, height: 5)
        eSlide.phase = .battle
        eSlide.currentSide = .player
        _ = eSlide.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 0, y: 4))
        _ = eSlide.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 4, y: 0))
        let sliderInst = eSlide.board.spawn(definitionId: sliderDef.id, side: .player, at: BoardPos(x: 2, y: 4), repository: repo)
        let slideMoves = eSlide.legalMoves(for: sliderInst, isManualPlayerAction: true)
        XCTAssertGreaterThanOrEqual(slideMoves.count, 2)

        // 偽死: 開幕自死して墓地へ -> 味方死亡時に加害者を破壊して復活
        let gishiDef = try XCTUnwrap(repo.findDefinitionByName("偽死"))
        let eGishi = BattleEngine(seed: 11)
        eGishi.board = BoardState(width: 5, height: 5)
        eGishi.phase = .battle
        eGishi.currentSide = .player
        _ = eGishi.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eGishi.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let gishi = eGishi.board.spawn(definitionId: gishiDef.id, side: .player, at: BoardPos(x: 0, y: 4), repository: repo)
        let allyPawn = eGishi.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 1, y: 3))
        let enemyRook = eGishi.board.spawn(definitionId: "official:piece:rook", side: .enemy, at: BoardPos(x: 1, y: 2))
        AbilityEngine.runBattleStartEvents(in: eGishi)
        XCTAssertNil(eGishi.board.piece(uid: gishi.uid))
        XCTAssertTrue(eGishi.graveyardPieces.contains { $0.definitionId == gishiDef.id })
        _ = AbilityEngine.resolveDirectAttack(attackerUid: enemyRook.uid, targetUid: allyPawn.uid, to: allyPawn.pos, in: eGishi, isManualPlayer: false)
        XCTAssertNil(eGishi.board.piece(uid: enemyRook.uid))
        XCTAssertTrue(eGishi.board.pieces.contains { $0.definitionId == gishiDef.id && $0.side == .player })

        // 行扉: 自動移動 + 周囲への一時防御+1バフ + 次ラウンドで解除
        let gyobiDef = try XCTUnwrap(repo.findDefinitionByName("行扉"))
        let eGyobi = BattleEngine(seed: 12)
        eGyobi.board = BoardState(width: 5, height: 5)
        eGyobi.phase = .battle
        eGyobi.currentSide = .player
        _ = eGyobi.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eGyobi.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let gyobi = eGyobi.board.spawn(definitionId: gyobiDef.id, side: .player, at: BoardPos(x: 2, y: 2), repository: repo)
        XCTAssertNotEqual(AbilityEngine.autoMoveKind(for: gyobi), .none)
        let neighbor = eGyobi.board.spawn(definitionId: "official:piece:pawn", side: .player, at: BoardPos(x: 1, y: 2))
        AbilityEngine.triggerAfterMoveEffects(piece: gyobi, from: BoardPos(x: 2, y: 3), in: eGyobi)
        XCTAssertEqual(eGyobi.board.piece(uid: neighbor.uid)?.def, 1)
        eGyobi.advanceToTurnForTesting(2)
        XCTAssertEqual(eGyobi.board.piece(uid: neighbor.uid)?.def, 0)

        // 1+1: 成り変化（2 または 田）
        let onePlusOneDef = try XCTUnwrap(repo.findDefinitionByName("1+1"))
        let eCalc = BattleEngine(seed: 13)
        eCalc.board = BoardState(width: 5, height: 5)
        eCalc.phase = .battle
        _ = eCalc.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
        _ = eCalc.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
        let calc = eCalc.board.spawn(definitionId: onePlusOneDef.id, side: .player, at: BoardPos(x: 0, y: 1), repository: repo)
        XCTAssertTrue(AbilityEngine.promotePiece(uid: calc.uid, in: eCalc))
        let promotedCalc = try XCTUnwrap(eCalc.board.piece(uid: calc.uid))
        XCTAssertTrue(promotedCalc.definitionId == "fanmade:piece:answer_2" || promotedCalc.definition.displayName == "田")
        XCTAssertGreaterThan(promotedCalc.hp, 0)

        // 50体の妄想駒ストレステスト（無限ループ・クラッシュなし）
        let sampleFan = Array(repo.fanmadePieces.filter { $0.supportTier != .tierC }.prefix(50))
        for (i, fp) in sampleFan.enumerated() {
            let eStress = BattleEngine(seed: UInt64(100 + i))
            eStress.board = BoardState(width: 5, height: 5)
            eStress.phase = .battle
            eStress.currentSide = .player
            _ = eStress.board.spawn(definitionId: "official:piece:king_castle", side: .player, at: BoardPos(x: 2, y: 4))
            _ = eStress.board.spawn(definitionId: "official:piece:king_castle", side: .enemy, at: BoardPos(x: 2, y: 0))
            _ = eStress.board.spawn(definitionId: fp.id, side: .player, at: BoardPos(x: 1, y: 3), repository: repo)
            _ = eStress.board.spawn(definitionId: "official:piece:pawn", side: .enemy, at: BoardPos(x: 1, y: 2))
            AbilityEngine.runBattleStartEvents(in: eStress)
            for t in 1...3 {
                if eStress.phase != .battle { break }
                eStress.currentSide = .player
                eStress.advanceToTurnForTesting(t)
                XCTAssertLessThanOrEqual(eStress.abilityStepsThisTurn, AbilityEngine.maxAbilityStepsPerTurn)
                AbilityEngine.runAutoMovePhase(for: .player, in: eStress)
                AbilityEngine.runTurnEndEvents(in: eStress)
            }
        }
    }

    func testBGMSlotsCleanLogsAndDefaultOfficialMode() {
        // 初回起動デフォルトは本家公式モード
        XCTAssertFalse(AppSettings().enableFanmadePieces)

        // 全公式・妄想ステージの BGM スロットが実在 11 BGM に含まれること
        for stage in StageRepository.shared.officialStages {
            XCTAssertTrue(PieceDefinition.validBGMSlots.contains(stage.bgmTrackId), "Invalid official BGM: \(stage.bgmTrackId)")
        }
        for stage in StageRepository.shared.fanmadeStages {
            XCTAssertTrue(PieceDefinition.validBGMSlots.contains(stage.bgmTrackId), "Invalid fanmade BGM: \(stage.bgmTrackId)")
        }

        // バトルログに (x,y) 座標や "BGM 変更:" が混入しないこと
        let engine = BattleEngine(seed: 555)
        engine.setupStage(level: 1)
        AbilityEngine.setBGMOverride(trackId: "bgm_override_shining_star", sourcePieceId: "official:piece:kisei_star", in: engine)
        engine.passTurn()
        engine.passTurn()
        let coordPattern = try? NSRegularExpression(pattern: #"\(\d+,\d+\)"#)
        for entry in engine.battleLogEntries {
            XCTAssertFalse(entry.text.contains("BGM 変更:"), "Unexpected debug BGM log: \(entry.text)")
            let range = NSRange(entry.text.startIndex..<entry.text.endIndex, in: entry.text)
            XCTAssertNil(coordPattern?.firstMatch(in: entry.text, range: range), "Unexpected coord log: \(entry.text)")
        }
    }
}
