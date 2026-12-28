# 14. JSON データスキーマ・バリデーション詳細仕様

本ドキュメントは、`docs/08_PIECE_DATA_PIPELINE_SPEC.md` で定義したビルドパイプラインが出力する 5 つの JSON リソース（`official_pieces.json` / `official_stages.json` / `fanmade_pieces.json` / `fanmade_stages.json` / `data_import_report.json`）の **厳密な型定義・制約・エラー処理** を規定する。

- すべてのファイルは UTF-8（BOM なし）・改行 LF・インデント 2 スペースで出力する。
- ルートに `schemaVersion: 1` と `generatedAtISO8601` を必ず付与する。
- JSON リテラルとして `NaN`・`Infinity`・`-Infinity` を出力することを禁止する（無限値は明示フラグで表現）。

## 1. 共通列挙型

| 列挙型 | 許容値 | 備考 |
|---|---|---|
| `SourceNamespace` | `"official"` / `"fanmade"` | 外部 Mod はランタイムで `"mod:<packId>"` を付与 |
| `Rarity` | `"common"` / `"silver"` / `"gold"` / `"secret"` / `"special_color"` | 描画色は [09_UI_UX_SPEC.md](09_UI_UX_SPEC.md) |
| `PieceTier` | `"normal"` / `"advanced"` / `"enemy_only"` / `"derived"` / `"system"` | 上級コモン/シルバーは `"advanced"` |
| `Acquisition` | `"pickable"` / `"promoted"` / `"derived"` / `"enemy_only"` / `"special"` / `"unobtainable"` | 図鑑表示区分と連動 |
| `SupportTier` | `"A"` / `"B"` / `"C"` | 妄想駒用。`C` は図鑑閲覧専用・抽選除外 |
| `DraftRow` | `"front"` / `"back"` | 2段目（前衛）/ 最下段（王城列） |

## 2. 駒ファイル (`official_pieces.json` / `fanmade_pieces.json`)

```json
{
  "schemaVersion": 1,
  "source": "official",
  "generatedAtISO8601": "2026-12-25T12:00:00Z",
  "pieces": [
    {
      "id": "official:piece:ichigeki",
      "name": "一撃",
      "source": "official",
      "rarity": "secret",
      "tier": "normal",
      "acquisition": "special",
      "supportTier": "A",
      "appExclusive": false,
      "stats": {
        "atk": 0,
        "def": 0,
        "hp": 0,
        "atkIsInfinity": true,
        "defIsInfinity": true,
        "hpIsInfinity": true
      },
      "promotionChain": [],
      "promotesTo": null,
      "movementPattern": "ichigeki_custom",
      "resistances": [
        "damageImmune",
        "effectImmune",
        "ignoreDefAndRes",
        "ignoreEvasion",
        "suppressOnDeath",
        "autoMoveHate"
      ],
      "abilities": [],
      "vfxProfile": "beam_cyan_white",
      "bgmOverride": null,
      "description": "...",
      "notes": "ログ表記ダメージは 2147483647 (Int32.max)",
      "origin": null
    }
  ]
}
```

### 2.1 多段成りフィールド規約
- 単段階成り（例: `主盾` → `ぬに`）: `promotesTo: "official:piece:nuni"`, `promotionChain: ["official:piece:nuni"]`
- 多段成り（例: `鞠男` → `超鞠` → `火鞠` → `甲鞠` → `巨鞠` → `小鞠` → `星鞠`）:
  - 起点の `鞠男` に `promotionChain` 全段階を順序配列で格納する。
  - `DraftView` / `BattleView` の縦書き **`▼ 成りを見る`** ボタンは `promotionChain` を巡回表示する（末尾の次は元駒へ戻る）。

### 2.2 能力エントリ (`abilities[]`)
```json
{
  "trigger": "onTurnEnd",
  "kind": "damageEffect",
  "targetRule": "forwardLine",
  "value": 99,
  "params": {
    "hitsKing": true,
    "vfx": "beam_cyan_white"
  }
}
```
- `trigger`: `onBattleStart` / `onTurnStart` / `onMove` / `onAfterMove` / `onAttack` / `onDamaged` / `onPromote` / `onDeath` / `onTurnEnd` / `passive`
- `kind`: `destroy` / `transform` / `spawn` / `damageEffect` / `heal` / `buff` / `debuff` / `autoMove` / `forcePromote` / `bgmOverride` / `forceWin` / `forceLose` / `customHook`

## 3. ステージファイル (`official_stages.json` / `fanmade_stages.json`)

```json
{
  "schemaVersion": 1,
  "packId": "official",
  "stages": [
    {
      "id": "official:stage:17",
      "level": 17,
      "unityroomLevel": 15,
      "name": "終末",
      "boardWidth": 9,
      "boardHeight": 9,
      "backgroundTheme": "endgame_white_sakura",
      "bgmTrackId": "bgm_battle_endgame",
      "requiresBackFlags": true,
      "preStageForcedDraft": "official:piece:kibou",
      "clearRequiresAllEnemiesDestroyed": true,
      "enemyPlacements": [
        { "pieceId": "official:piece:shuumatsu", "x": 4, "y": 0 },
        { "pieceId": "official:piece:shito", "x": 3, "y": 1 },
        { "pieceId": "official:piece:shito", "x": 5, "y": 1 }
      ],
      "turnEvents": [
        { "turn": 20, "eventId": "kibou_awaken", "description": "希望発動→王城HP+99回復(100)＆一撃・五条・葬送（アプリ版は勇次も）召喚" }
      ],
      "hiddenRules": []
    }
  ]
}
```

### 3.1 `backgroundTheme` 許容値（[09_UI_UX_SPEC.md](09_UI_UX_SPEC.md) 準拠）
- `pink_magenta`（Lv1〜3）
- `purple_lavender`（Lv4〜5）
- `blue_violet`（Lv6〜10）
- `deep_indigo`（Lv11〜13）
- `crimson_sakura`（Lv14 / ボス戦）
- `endgame_white_sakura`（最終戦「終末」）

## 4. 検証レポート (`data_import_report.json`)

```json
{
  "schemaVersion": 1,
  "generatedAtISO8601": "2026-12-25T12:00:00Z",
  "counts": {
    "officialPieces": 0,
    "officialStages": 17,
    "fanmadePiecesTierA": 0,
    "fanmadePiecesTierB": 0,
    "fanmadePiecesTierC": 0,
    "fanmadeStages": 0
  },
  "errors": [],
  "warnings": [],
  "skipped": [
    { "source": "fanmade_pieces", "name": "...", "reason": "status_unknown", "line": 123 }
  ]
}
```

- `errors` が 1 件以上ある場合、`scripts/build_game_data.py` は非ゼロ終了コードを返す（CI ブロック基準）。
- `validate_all` で追加検証する必須不変条件:
  - `invalid_non_positive_hp`: 全公式・妄想駒で `hpIsInfinity == false && hp <= 0` が 0 件。
  - `empty_transform_params` / `invalid_transform_target`: `transform` で `intoPieceId`・`newSide` 両方空が 0 件、かつ指定時は実在 ID または `"same"`。
  - `invalid_spawn_target`: `pool` 未指定の `spawn` の `pieceId` が実在 ID または `"same"`。
  - `unconditional_force_win_lose`: 条件なし（`triggerTurn` / `intervalTurns` / `oncePerRun` / `chancePercent` / `chanceDenominator` なし）の `onBattleStart` / `onTurnStart` `forceWin`・`forceLose` が 0 件（公式 `official:piece:kyuusei` のみ例外）。
  - `conflicting_win_lose`: 同一駒・同一トリガーの `forceWin` / `forceLose` 同時存在が 0 件。
  - `unimplemented_custom_hook`: 全 `customHook` の `eventId` が `AbilityEngine.swift` の `executeCustomHook` 内に実装済み。
  - `excessive_special_log_pulse`: `specialLogPulse` のみの妄想駒比率が 5% 未満（現行 0.00%）。
- `skipped` はエラーではなく可視化ログであり、`Tier C` 駒を図鑑の「閲覧専用」バッジ表示に利用する。

## 5. ID スラッグ規約
- 公式ID: `official:piece:<ascii_snake_case>` / `official:stage:<01..17>`
- 妄想ID: `fanmade:piece:<ascii_snake_case>` / `fanmade:stage:<series>:<slug>`
- 外部Mod ID: `mod:<packId>:piece:<slug>` / `mod:<packId>:mode:<slug>`
- 同名漢字が存在しても ID は絶対に重複させない（重複時はビルドエラー）。

## 6. 拡張フィールド同期（Swift `AbilityEntryDTO` & `compilerStats`）
- `AbilityEntryDTO`（`Sources/ShogiLikeEngine/PieceTypes.swift`）は JSON `params` 内の文字列・整数・真偽値スカラーを `JSONScalar` でデコードし、`stringParam(_:)` / `intParam(_:)` / `boolParam(_:)` で型安全に取得する。
- `PieceDefinition.validBGMSlots` はバンドル同梱の 11 BGM スロット（`bgm_title`, `bgm_battle_early/mid/boss/endgame`, `bgm_override_shining_star/hoshi_mari/hope`, `bgm_victory`, `bgm_defeat`, `bgm_credits`）を厳密に定義し、全ステージの `bgmTrackId` はこの集合に属する必要がある。
- `data_import_report.json` には公式／妄想の移動解析・能力コンパイル・`isStatic`・スライド数を記録する `compilerStats` を含める。

