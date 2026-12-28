# 04. 能力エンジン仕様（`abilities.md` 完全準拠）

本ドキュメントは `docs/wiki/extracted/abilities.md` に収録された全能力キーワード・耐性・隠し仕様・エッジケースを、`ShogiLikeEngine`（`AbilityEngine` / `PieceTypes`）へ正確に実装するための仕様書である。

## 1. 攻撃・効果の分類と解決順序

直接攻撃または移動後・開始時・終了時の能力発火は、以下の厳格な優先順で解決する。

1. **対象選択可能性チェック**
   - プレイヤー手動操作: `manualAttackBlocked`（手動攻撃不可: 帯子・魔性）が立っている敵は選択不可。
   - 敵 AI 手動操作: `aiHidden`（AI隠蔽: 漁師・海・藤井）が立っている味方は選択不可。`aiMisread`（AI誤認: 葬送）は脅威度をコモン未満として評価。
   - 敵感知型自動駒: 攻撃範囲内に `autoMoveHate`（自動駒ヘイト: 主盾・ぬに・隠輝・福袋・秘宝・一撃・五条）がいる場合、**王城より優先して必ずヘイト持ちを攻撃**する。
2. **回避判定 (`evasion`)**
   - `空蝉` のみが保持。通常攻撃またはダメージ効果を受ける際、攻撃側に `ignoreEvasion`（回避無効）がなければ周囲1マスの空きマスへ移動して回避する。
   - 周囲が埋まっている場合はその攻撃自体を成立させない。
   - 効果（破壊・変化）は回避不可。
3. **ダメージ計算と無効化**
   - `ignoreDefenseAndResistance`（防御・耐性無視: 一撃）: DEF・ダメージ無効・効果無効・回避・食いしばりをすべて無視して破壊する（ただし `manualAttackBlocked` は対象外）。
   - `damageImmune`（ダメージ無効）: 通常攻撃および **ダメージ効果** を 0 にする。
   - `ignoreDefense`（防御無視）: 対象の DEF を引かずに直接 HP を減算。
   - 通常: `max(0, ATK - DEF)`。
4. **食いしばり判定 (`guts`)**
   - 攻撃によって致死ダメージを受けたとき、`HP >= 2` であれば `HP = 1` で耐える。
   - **回数制限なし**（回復すれば何度でも発動）。
   - `破壊`・`変化`・`食いしばり無効` に対しては耐えられない（ただし `現金` 等 `効果無効 + 食いしばり` の組み合わせは破壊も弾く）。
5. **破壊判定 (`destroy`)**
   - 通常攻撃の**後**に行われる。
   - **重要**: 破壊効果によって対象を破壊した場合、発動元の駒は相手マスへ**移動しない**。
   - `destroyImmune`（破壊無効）または `effectImmune`（効果無効）を持つ対象には無効。
6. **死亡時効果判定 (`onDeath`)**
   - 攻撃側が `suppressOnDeath`（死亡時効果無効: 審判・全能・真の将棋駒・一撃・五条・乙変）を持たない場合のみ、怨霊・地雷・龍頭・天使等の死亡時効果を発火する。
7. **移動確定 & 移動後効果**
   - 対象が通常攻撃で撃破され、かつ移動可能な場合のみ駒を移動し、その後で移動後効果（毒沼生成、移動後ダメージ、追加移動等）を解決する。
   - 2回目の追加移動（自動駒の能力由来移動）の後は、原則として移動後効果を再発火させない。

## 2. 全能力キーワード一覧

| キーワード | 区分 | 定義・エッジケース | 主な所持駒 |
|---|---|---|---|
| **破壊** | 攻撃/効果 | 対象を破壊。直接攻撃後に判定。破壊時は発動元が移動しない | 邪剣・全能・瀬込・魔獣 |
| **変化** | 効果 | 別駒へ置換。旧ステータス・旧能力は**一切引き継がない**。洗脳・魔性等の寝返りもここに含まれる | 魔女・兎女・腐敗・洗脳 |
| **生成** | 効果 | 空きマスに特定駒を生成。空きがなければ不発。審判に妨害される | 張角・錬金・呪怨・砲台・馬屋 |
| **ダメージ効果** | 攻撃扱い | 能力だが**通常攻撃扱い**。`効果無効` を貫通するが、`ダメージ無効` には防がれる | 火鞠・大谷・弓兵・葬送・神龍 |
| **防御無視** | 攻撃/効果 | DEF を無視して HP を直接減算。十三・洗脳等の**味方HP支払い**も内部的には防御無視扱い | 汚忍・火雷・帯子・神龍・洗脳 |
| **食いしばり** | 生存 | HP 2 以上で致死ダメージを受けると HP 1 で耐える。**何度でも発動可** | 邪徒・来羅・逝魔・金船・黒歩系 |
| **回復** | 支援 | 原則 maxHP が上限（明記がある場合のみ上限超過可）。王城は原則対象外（大工・異論・聖女・福音等は例外） | 黒男・大工・異論・五条・福音 |
| **自動移動** | 行動 | **ランダム移動**と**敵感知移動**（範囲内の敵を最優先攻撃）の2系統。瀬込に破壊される | 機兵・金船・聖獣・魔獣・邪龍・聖龍 |
| **バフ** | 強化 | 能力値を上昇。HP バフは **maxHP も同時に上昇**。`効果無効` には適用されない | 修造・前澤・大工・勇次 |
| **デバフ** | 弱体 | 能力値を減少。**HP は 1 未満にはならない** | 巨車・李信・生扉 |
| **ダメージ無効** | 無効系 | 通常攻撃・ダメージ効果を 0 化。盤面 HP 表記は `-`（Unityroom版は `∞`） | 小鳥・全能・一撃・五条・魔獣・邪龍 |
| **破壊無効** | 無効系 | 破壊効果のみ無効化。変化や通常ダメージは通る | 不沈・空蝉・勇次・魔王 |
| **変化無効** | 無効系 | 変化効果（寝返り含む）のみ無効化 | 兎庭・小鳥・全能 |
| **効果無効** | 無効系 | ダメージ効果を除くすべての能力効果を無効化。`成らせる` は例外的に貫通する | 王城・人柱・地雷・聖シリーズ・葬送 |
| **防御無視無効** | 無効系 | アプリ版更新で削除されたレガシー耐性（互換フラグとして定義のみ維持） | 主盾（旧） |
| **回避無効** | 無効系 | ゲーム内未明記の隠し能力。空蝉の回避を無視する | 主盾・十三・洗脳・五条・一撃 |
| **死亡時効果無効** | 無効系 | 撃破対象の死亡時効果（道連れ・分裂・福音生成等）を封じる | 審判・全能・真の将棋駒・一撃・五条 |
| **成らせ無効** | 無効系 | 師匠・教師・安西等の強制成り効果のみ無効（敵陣進入による通常成りは可能） | 爆男 |
| **回避** | 生存 | 空蝉固有。通常攻撃・ダメージ効果時に周囲1マス空きへ逃げる | 空蝉 |
| **成らせる** | 強化 | **効果耐性を無視**して対象を1段階だけ強制的に成らせる。隠輝は成ると即死する | 師匠・教師・安西 |
| **AI誤認** | 隠し/AI | 敵AIからコモンレア未満の脅威と誤認される（自動駒には無効） | 葬送 |
| **AI隠蔽** | AI | 敵AIの手動攻撃対象にならない（自動駒には感知され、効果・ダメージ効果は受ける） | 漁師・海・藤井・刺客 |
| **手動攻撃不可** | 入力制限 | プレイヤーの手動攻撃対象にできない（AI隠蔽の対プレイヤー版） | 帯子・魔性 |
| **自動駒ヘイト** | 隠し/AI | 敵感知型自動駒の攻撃範囲に入ると、王城等より優先して必ず狙われる | 主盾・ぬに・隠輝・福袋・秘宝・一撃・五条 |
| **完全無敵** | 複合 | `（ダメージ無効 OR HP == ∞） AND 効果無効` を満たす状態の総称。例外は一撃・隠輝成り・小鳥の来羅死亡 | ぬに・隠輝・星鞠・如来・論破・希望・毒龍・終末・双神・神獣・神龍・一撃・五条 |
| **防御・耐性無視** | 特殊 | 一撃固有。DEF・ダメージ無効・効果無効・回避・食いしばりをすべて無視して破壊する | 一撃 |
| **BGM変更** | 演出 | バトル BGM を切り替える。複数いる場合は**後からの変更が優先** | 輝星・星鞠・希望 |
| **強制勝利** | 特殊 | 救世固有。無敵駒の有無を問わず即勝利。無効化手段なし | 救世（馬屋33ターン目生成） |

## 3. ステージ固有の隠し・複合ルール

- **馬屋の 33 ターンルール**: 敵側に馬屋が居る場合、33 ターン目開始時に敵の「救世」が生成され**強制敗北**となる（Lv8）。自軍馬屋で 33 ターン耐えれば自軍の強制勝利。
- **聖龍 / 神龍の対本将棋弱点**:
  - 聖龍: 王城に攻撃不可。歩兵以外の本将棋の駒から攻撃を受けると即死。
  - 神龍: 歩兵以外の本将棋の駒へダメージを与えられない（移動後ダメージは防御無視）。
- **魔王ステージ特効**: 邪剣・逝魔は邪徒・使徒を除く敵からのダメージ・破壊・魔性の寝返りを受けない（逝魔は魔王以外の破壊効果は受ける）。
- **聖帝ステージ特効**: 聖剣・月空は聖徒・使徒・聖帝を除く敵からのダメージを受けない。
- **帯子**: 聖帝ステージの 20 ターン目開始時に味方として出現。AI隠蔽＋完全無敵＋手動攻撃不可。毎ターン終了時に聖帝へ 2 ダメージ。
- **シークレットレア実機検証仕様（Unityroom録画確認済み）**:
  - **`輝星`**: BGM変更（「シャイニングスター」）は **`輝星` 自身が破壊・撃破された後もそのバトル中は維持**される。
  - **`葬送`**: 開幕に **`花畑`（`0/0/1`、「きれい。」）** を生成。ターン終了時に前方直線の敵へ `99` ダメージのビームを発射し、敵 **王城** にも直接命中する。
  - **`一撃`**: ダメージログには **`2147483647`**（`Int32.max`）が記録され、垂直シアン〜白のビーム演出で撃破する。
  - **`五条`**: 開幕の前方ビームで敵を攻撃（Lv1では敵 `王城` を即破壊し、`999` ダメージログを確認）。盤面どこへでも移動可能で、周囲1マス以内の敵全てに破壊効果と `99` ダメージを与える。
  - **`希望`**: 裏ボス戦（`終末`）の **20ターン目** に発動し、`一撃`・`五条`・`葬送`（アプリ版 Wiki では `勇次` も）を召喚した上で、自軍 **王城 HP を 100 まで回復**（ログ: `希望が王城を99回復`）。
- **多段成りチェーン（実機確認例: `鞠男`）**: `鞠男` → `超鞠` → `火鞠` → `甲鞠` → `巨鞠` → `小鞠` → `星鞠` のように複数段階へ成る駒が存在するため、成り先は単一参照ではなくチェーンとして保持する。
- **未検証の実装確認ポイント**: 複数の自動駒が同一フェーズに存在する場合の厳密な走査順（右上→左下 / 左上→右下 / 配置順）、および `ignoreDefenseImmune` の削除済み互換フラグの扱いは実装フェーズ着手前にテストケースと併せて確定する。

## 4. Swift データモデル推奨設計（`AbilityTag`）

```swift
public struct ResistanceFlags: OptionSet, Codable, Sendable {
    public let rawValue: UInt32
    public static let damageImmune       = ResistanceFlags(rawValue: 1 << 0)
    public static let destroyImmune      = ResistanceFlags(rawValue: 1 << 1)
    public static let transformImmune    = ResistanceFlags(rawValue: 1 << 2)
    public static let effectImmune       = ResistanceFlags(rawValue: 1 << 3)
    public static let ignoreDefenseImmune = ResistanceFlags(rawValue: 1 << 4) // legacy
    public static let ignoreEvasion      = ResistanceFlags(rawValue: 1 << 5)
    public static let suppressOnDeath    = ResistanceFlags(rawValue: 1 << 6)
    public static let promoteImmune      = ResistanceFlags(rawValue: 1 << 7)
    public static let guts               = ResistanceFlags(rawValue: 1 << 8)
    public static let evasion            = ResistanceFlags(rawValue: 1 << 9)
    public static let aiMisread          = ResistanceFlags(rawValue: 1 << 10)
    public static let aiHidden           = ResistanceFlags(rawValue: 1 << 11)
    public static let manualAttackBlocked = ResistanceFlags(rawValue: 1 << 12)
    public static let autoMoveHate       = ResistanceFlags(rawValue: 1 << 13)
    public static let ignoreDefAndRes    = ResistanceFlags(rawValue: 1 << 14) // 一撃
    public static let ignoreDefense      = ResistanceFlags(rawValue: 1 << 15)
}
```
- `isTrulyInvincible` は `(resistances.contains(.damageImmune) || hp == .infinity) && resistances.contains(.effectImmune)` の計算プロパティとして定義する。

## 5. 汎用データ駆動能力ディスパッチャ（`AbilityEngine` 実装済み）

- 公式 205 駒（非バニラ 148 駒定義済み）および妄想 3,163 駒（構造化／フォールバック計 3,058 駒）の `abilities: [AbilityEntryDTO]` を、`AbilityEngine.runAbilities(trigger:source:context:in:)` で統一解決する。
- 対応トリガー: `onBattleStart`, `onTurnStart`（`triggerTurn` / `intervalTurns` 対応・1ラウンド1回）, `onTurnEnd`, `onAfterMove`, `onAttack`, `onDamaged`, `onKill`, `onDeath`, `onAllyDeath`（墓地登録済み `fromGraveyard` / `consumeGraveyard` 対応：`偽死` 等）, `onPromote`, `onEnemySpawnOrTransform`, `onKingLethal`, `onStepOn`, `onActiveTarget`（`十三`・`洗脳`）, `passive`。
- 一時バフ（`temporary: true`）は `customState["_tmpAtk"]` / `["_tmpDef"]` で追跡し、次ラウンド開始時に自動解除する（`行扉` の周囲防御+1 等）。
- 無限ループ・暴走ガード: `maxAbilityStepsPerTurn = 512` に加えて `maxAbilityChainDepth = 16` を強制し、未知の生成駒 ID は `official:piece:pawn` へ安全フォールバックする。
- `loseIfOnlySurvivor`（`五条`・`論破`・`全能`・`増殖`・`隠者`・`藤井` および妄想駒の単独生存敗北系）は `BattleEngine.isDefeated(side:)` の生存非王城カウントから除外する。
- `isStepOnTrap`（`trigger == "onStepOn"`: `地雷`・`野菜`・`現金`・`毒沼`）: `BattleEngine.legalMoves` で敵味方問わず踏める移動先（`isAttack: false`）として許可し、`executeMove` / `runAutoMovePhase` の移動分岐で `triggerOnStepOnEffects` を発火・消費する（`destroyImmune` で生存した場合も消費）。
- `ignoreDefenseImmune`（`主盾` 等）: `computeAttackDamage` および `applyDamageEffect` において、攻撃側が `ignoreDefAndRes`（`一撃` 等）を持たない限り `ignoreDefense` / `ignoreDefenseOverride` を無効化して通常防御力を適用する（`火雷` の `ignoreDefense` 耐性も正規化済み）。
- `unlimitedRetry`（`凶真`・妄想 `決意` 等）: 生存・所持時に `BattleEngine.hasUnlimitedRetry == true` となり、敗北時に途中保存を維持して `retryCurrentStage()` で同ステージへ無制限再挑戦できる（`DefeatOverlayHost` に「凶真効果：リトライ無制限」バッジと再挑戦ボタンを表示）。
- `forceEvenIfSameTurn`（`ボ` 等）: `promotePiece` / `applyTransformEffect` で `_bornTurn` を記録し、`forceEvenIfSameTurn == true` の場合のみ同ターン生成・変身済み駒でも指定ターン条件（`engine.turn >= triggerTurn`）を満たせば強制発動する。
- `transform` の寝返り・安全化: `intoPieceId` 未指定かつ `newSide` 指定時は陣営のみを切り替える寝返り処理（駒種別・ステータス維持）、両方未指定時は `_origDefId` 復元または安全スキップとし、絶対に `official:piece:pawn` へ誤変換しない。
- `forceWin` / `forceLose`: `oncePerRun`（`usedOncePerRunPieceIds` 管理、`超神` 等）および `chanceNumerator` / `chanceDenominator` / `chancePercent`（`ボブ`・`強負` 等）に対応。
- `PieceInstance` は `hpIsInfinity == false` の場合に `hp` / `maxHP` を必ず `>= 1` にクランプする。
