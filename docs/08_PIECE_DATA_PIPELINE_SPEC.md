# 08. 駒・ステージデータ生成パイプライン仕様

`docs/wiki/extracted/` の Markdown 一次データから、SwiftUI アプリが高速・安全に読み込む **バンドル JSON リソース** を自動生成・検証する Python パイプライン仕様である。

## 1. 方針

- Python **標準ライブラリのみ**で動作させる（`bs4` 等の外部依存を持ち込まない）。
- Windows 上でいつでも再実行・差分検証可能にする。
- 変換時の欠損・形式揺れ・未対応表記はすべて **レポートJSON** に記録し、黙殺しない。

## 2. 入出力構成

```text
shogihtml/*.html
  └─ scripts/parse_wiki_html.py
       └─ docs/wiki/extracted/*.md (+ fanmade/*.md)   【改変禁止アーカイブ】
            └─ scripts/build_game_data.py (計画中)
                 ├─ Resources/official_pieces.json
                 ├─ Resources/official_stages.json
                 ├─ Resources/fanmade_pieces.json
                 ├─ Resources/fanmade_stages.json
                 └─ Resources/data_import_report.json
```

## 3. 駒 JSON スキーマ（`PieceDefinitionDTO`）

```json
{
  "id": "official:piece:shujun",
  "name": "主盾",
  "source": "official",
  "rarity": "silver",
  "tier": "normal",
  "acquisition": "pickable",
  "appExclusive": false,
  "stats": {
    "atk": 2,
    "def": 9,
    "hp": 1,
    "atkIsInfinity": false,
    "defIsInfinity": false,
    "hpIsInfinity": false
  },
  "promotesTo": "official:piece:nuni",
  "resistances": [
    "ignoreEvasion",
    "ignoreDefenseImmune",
    "autoMoveHate"
  ],
  "abilities": [],
  "movementPattern": "shujun_custom",
  "notes": "一撃で9ダメージ受けると成る",
  "origin": "FF11二次創作 ブロントさん"
}
```

### フィールド規約
- `rarity`: `common` | `silver` | `gold` | `secret` | `special_color`
- `tier`: `normal` | `advanced`（上級コモン / 上級シルバー） | `enemy_only` | `derived` | `system`
- `acquisition`: `pickable` | `promoted` | `derived` | `enemy_only` | `special` | `unobtainable`
- `∞` は数値型を壊さないよう `atk: 0, atkIsInfinity: true` のように明示フラグで表現する（JSON に `Infinity` リテラルを出さない）。
- `source`: `official` | `fanmade`
- 詳細な列挙型・多段成り配列（`promotionChain`）・能力エントリ・検証レポート形式は [14_DATA_SCHEMA_SPEC.md](14_DATA_SCHEMA_SPEC.md) を正本とする。

## 4. ステージ JSON スキーマ（`StageDefinitionDTO`）

```json
{
  "id": "official:stage:03",
  "level": 3,
  "name": "女傑",
  "pack": "official",
  "boardWidth": 5,
  "boardHeight": 5,
  "playerDraftSlotAfterClear": { "row": "back", "x": 3, "pickIndex": 3 },
  "guaranteedDraftRarity": null,
  "enemyPlacements": [
    { "pieceId": "official:piece:joketsu", "x": 1, "y": 0 },
    { "pieceId": "official:piece:oujo", "x": 2, "y": 0 }
  ],
  "turnEvents": [],
  "hiddenRules": []
}
```

## 5. バリデーション基準（`data_import_report.json`）

ビルド時に以下を自動チェックし、エラー 0 を確認する:

1. **ID 一意性**: 同一ファイル内・ファイル間で `id` 重複がないこと。
2. **参照整合性**: `promotesTo` および `enemyPlacements[].pieceId` が存在する駒 ID を指していること。
3. **盤面境界**: すべての初期配置 `(x, y)` が `0 <= x < boardWidth`, `0 <= y < boardHeight` を満たすこと。
4. **王城存在**: ステージ勝利判定のため、通常ステージには原則として敵王城が含まれること（例外ステージは明示フラグ）。
5. **スキップ集計**: 妄想駒などで自動変換できなかった項目は `skipped: [{ "name": "...", "reason": "...", "line": 123 }]` に記録すること。

## 6. Swift 側ローダー（`PieceRepository` / `StageRepository`）

- `Package.swift` の `resources: [.process("Resources")]` または XcodeGen のバンドル設定で JSON を同梱する。
- 初回起動時にデコード結果をメモリキャッシュし、`official` と `fanmade` を辞書分離して O(1) 参照する。
- 未知の能力タグを含むデータはクラッシュさせず、警告ログを出して該当タグのみ無効化して読み込む。

## 7. 宣言的公式マップ＆妄想コンパイラ（`scripts/game_data_compiler.py`）

- `scripts/build_game_data.py` は `scripts/game_data_compiler.py` を読み込み、以下を自動生成・検証する:
  - **デュアルソース基準読込**: gitignore 対象の `shogihtml/` が不在の CI / Linux 環境では、コミット済み JSON の移動グリッド・ステージ初期配置を基準に再コンパイルを実行する。
  - **`isStatic` 誤判定の根絶**: 説明文中の「手動移動不可」やサブ駒解説の「移動不可」ではなく、`stepMoves` / `slideDirections` / `canMoveAnywhere` がすべて空のときのみ `isStatic: true` とする（`強歩`・`黒歩`・`白歩`・`鬼歩`・`魔獣`・`鉄華`・`罠師`・`小鳥`・`金船`・`不沈`・`開司`・`海豹`・`増殖`・`腐敗`・`貴腐`・`行扉` の誤不動を解消）。
  - **BGM スロット正規化**: `bgm_battle_normal` を廃止し Lv1–5=`bgm_battle_early` / Lv6–13=`bgm_battle_mid` / Lv14–16=`bgm_battle_boss` / Lv17=`bgm_battle_endgame` へ正規化。`bgm_override_*` も統一。
  - **妄想駒自動コンパイル**: 半角句読点・括弧正規化（`｡､｢｣` → `。、「」`）、条件付き勝敗誤爆除外、`transform` 空パラメータ根絶、`HP <= 0` の再パース／`>= 1` クランプ、意味別実効果フォールバックにより 3,163体（派生 `2` 含む）中 3,143体が実動（直接コンパイル 2,098・意味別フォールバック 1,045・`specialLogPulse` のみ **0体 / 0.00%**・`slideDirections` 179体・自動移動 361体）。純バニラ明記・データ削除済・純耐性のみの 20体は `abilities: []` として忠実に保持し、統計を `data_import_report.json` の `compilerStats` へ出力する。
