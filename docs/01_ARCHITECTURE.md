# 01. アーキテクチャ設計

## 1. 設計方針

`ShogiLike` は「**非脱獄 iOS で署名エラーを起こさず 100% 安定動作すること**」と「**Wiki 準拠の複雑な駒能力・17ステージ・妄想パック・Mod を破綻なく扱えること**」を最優先に、以下の4原則で構成する。

1. **スタンドアロン純 Swift 設計**: 外部 C/Objective-C フック基盤・既存ローダー（`ShogiModLoader`）・`CydiaSubstrate` を完全に排除し、Apple 標準フレームワーク（SwiftUI / Foundation / JavaScriptCore）のみで完結させる。
2. **Engine / App 厳格分離**: ゲームルール・状態遷移・AI・ドラフト・Mod 実行を `ShogiLikeEngine`（SwiftPM ライブラリ）に集約し、`ShogiLikeApp`（SwiftUI）は状態購読と描画・入力仲介のみを担当する。
3. **データ駆動（JSON パイプライン）**: 100種を超える公式駒・敵専用駒・派生駒・17ステージ・妄想パックをコード内ハードコードせず、スクリプト生成された JSON リソースから読み込む（詳細: [08_PIECE_DATA_PIPELINE_SPEC.md](08_PIECE_DATA_PIPELINE_SPEC.md)）。
4. **決定論的シミュレーション**: すべての乱数処理にシード付き PRNG を通し、ターン進行・能力連鎖・Mod フックの再現性と単体テスト性を担保する。

## 2. モジュール構成

```text
+---------------------------------------------------------------+
|                         ShogiLikeApp                          |
|  TitleView  /  BattleView  /  DraftView  /  ModManagerView    |
|                        GameViewModel                          |
+-------------------------------+-------------------------------+
                                | ObservableObject / Action dispatch
                                v
+---------------------------------------------------------------+
|                        ShogiLikeEngine                        |
|  +--------------+  +---------------+  +--------------------+  |
|  | BattleEngine |  | AbilityEngine |  |   StageRepository  |  |
|  | (Turn Loop)  |  | (Resolution)  |  | (Official/Fanmade) |  |
|  +------+-------+  +-------+-------+  +----------+---------+  |
|         |                  |                     |            |
|  +------v-------+  +-------v-------+  +----------v---------+  |
|  |  BoardState  |  |  DraftSystem  |  |  PieceRepository   |  |
|  | (5->7->9->11)|  | (Auto-Slot)   |  | (Official/Fanmade) |  |
|  +--------------+  +---------------+  +--------------------+  |
|         |                  |                                  |
|  +------v------------------v-------------------------------+  |
|  |                  SimpleAI / AutoMoveAI                  |  |
|  +---------------------------------------------------------+  |
|  +---------------------------------------------------------+  |
|  |        ModRuntime (JavaScriptCore / loaderApi 1.0)      |  |
|  +---------------------------------------------------------+  |
+-------------------------------+-------------------------------+
                                | Read JSON / JS / Config
                                v
+---------------------------------------------------------------+
|   Bundled Resources (Official / Fanmade) + Documents/Mods/    |
+---------------------------------------------------------------+
```

## 3. 各モジュール責務

### 3.1 `ShogiLikeEngine`（現在実装済み＋拡張予定）

| ファイル / コンポーネント | 状態 | 責務 |
|---|---|---|
| `PieceTypes.swift` | 実装済み | 駒ID、陣営、レアリティ、移動定義、ステータス、耐性フラグ、`PieceInstance` 定義 |
| `BoardState.swift` | 実装済み | 可変幅盤面（5→7→9筋、妄想拡張時最大19筋対応予定）、座標検証、配置・移動・除去 |
| `DraftSystem.swift` | 実装済み | レアリティ抽選（Lv2→Lv3銀確定、ハード金除外、シークレットON時初期3択）、自動配置スロット管理 |
| `BattleEngine.swift` | 実装済み | ターンループ（自手番→敵自動駒→自自動駒→相手手番）、`ATK - DEF` 計算、パス、2大勝利条件判定 |
| `SimpleAI.swift` | 実装済み | 敵手動AI、自動駒の「ランダム移動」と「敵感知移動（自動駒ヘイト対応）」 |
| `ModRuntime.swift` | 実装済み | `JavaScriptCore` コンテキスト初期化、シード付き PRNG、`loaderApi: "1.0"` グローバルAPI、`hookHitCounts` 記録 |
| `AbilityEngine.swift` | 計画中 | 破壊・変化・生成・ダメージ効果・防御無視・食いしばり・回避・死亡時効果等の厳密な解決順序エンジン |
| `StageRepository.swift` | 計画中 | Lv1〜16＋Lv17「終末」および妄想ステージ JSON の読込と盤面初期化・ターン別スポーン適用 |
| `PieceRepository.swift` | 計画中 | 公式駒・敵専用・シークレット・妄想駒の JSON 読込、ID名前空間衝突防止 |

### 3.2 `ShogiLikeApp`

| ファイル | 責務 |
|---|---|
| `ShogiLikeApp.swift` | アプリエントリ、`Documents/Mods/` 初期化、画面遷移ルート |
| `GameViewModel.swift` | `ShogiLikeEngine` の状態保持、ユーザー操作の委譲、モードフラグ（表/裏・ノーマル/ハード・シークレット・敵専用・妄想切替）管理 |
| `TitleView.swift` | ゲームモード選択、裏フラグトグル、シークレット/トップシークレット、妄想モード切替、新規開始、Mod 管理への導線 |
| `BattleView.swift` | 可変幅盤面描画（5/7/9筋）、駒ステータス・耐性アイコン、`ダメージ無効` の `-`/`∞` 表記、パスボタン、ターン表示 |
| `DraftView.swift` | 3択ピック画面、レアリティ枠（コモン/シルバー/ゴールド/シークレット/専用色）、自動配置予定スロット表示 |
| `ModManagerView.swift` | `Documents/Mods/` 内のパック一覧、有効/無効切替、シード設定、`hookHitCounts` デバッグ確認 |
| `Info.plist` | `UIFileSharingEnabled = YES`, `LSSupportsOpeningDocumentsInPlace = YES` |

## 4. データ分離と名前空間

公式データと妄想データ・Mod データのID衝突を構造的に防ぐため、IDプレフィックスを統一する。

- 本家公式駒 / ステージ: `official:piece:<slug>` / `official:stage:<01..17>`
- 妄想駒 / 妄想ステージ: `fanmade:piece:<slug>` / `fanmade:stage:<series>:<slug>`
- 外部 Mod パック: `mod:<packId>:piece:<slug>` / `mod:<packId>:mode:<slug>`

同一漢字名（例: 本家「鍋熱」と妄想駒大全「鍋熱」）が存在するため、**表示名ではなくIDを主キー**とし、UIでは必要に応じてバッジ（`公式` / `妄想` / `Mod`）を表示する。

## 5. ターンループとイベント順序

Wiki の実測知見（`top_secret.md` コメント・`abilities.md`・`hidden_boss.md`）に基づく標準ターン進行順序:

1. **ターン開始イベント**: ターン数に応じたステージスポーン（終末等）、ターン開始時能力（自動移動1回目・回復・寿命判定・BGM変更）。
2. **プレイヤー手番**: 駒の手動移動／攻撃／能力選択、または **パス**。
3. **敵自動駒フェーズ**: 敵側の自動移動（ランダム / 敵感知・自動駒ヘイト判定）。
4. **自軍自動駒フェーズ**: 味方側の自動移動。
5. **相手手番（敵手動AI）**: 敵 AI による手動駒の移動・攻撃（`AI隠蔽` / `AI誤認` 考慮）。
6. **ターン終了イベント**: 終了時ダメージ効果・自動移動2回目（神龍・勇次等）・バフ・回復・勝敗再判定。

## 6. エラーハンドリング・安全性

- `JavaScriptCore` 例外は `exceptionHandler` で捕捉し、ログに記録した上でアプリ本体をクラッシュさせない。
- JSON デコード失敗や未対応能力タグはサイレント無視せず、ロードレポート（`skippedEntries`）に件数・理由を記録する。
- Mod スクリプトからネイティブファイルシステムやネットワークへの直接アクセス権は与えない。
