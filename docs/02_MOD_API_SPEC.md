# 02. Mod API 仕様（`loaderApi: "1.0"` / `ShogiModPack` v3.1.0 互換）

## 1. 概要

`Sources/ShogiLikeEngine/ModRuntime.swift` は、標準 `JavaScriptCore` (`JSContext`) 上に軽量サンドボックスを構築し、**`ShogiModPack` v3.1.0**（`loaderApi: "1.0"`）のパックを読み込んで実行する。

- ネイティブコード注入・`CydiaSubstrate`・メモリパッチは一切使用しない。
- `sandbox_free_5x5.js` 等の `5×5` 盤面スタート系モードスクリプトと整合する。
- 実行は常に決定論的 PRNG と `hookHitCounts` 計測の下で行う。

## 2. パック配置場所と読み込み手順

iOS 実機での配置パス:
`Documents/Mods/<pack_id>/`

推奨ディレクトリ構造:
```text
Documents/Mods/<pack_id>/
├── manifest.json          # パックメタデータ（id, version, loaderApi, entry scripts）
├── config_schema.json     # 任意: UI設定項目スキーマ
├── profiles/              # 任意: プリセット設定 JSON
├── pieces/                # 任意: 追加駒定義 JS / JSON
└── modes/                 # 任意: ルール変更・カスタムモード JS（例: sandbox_free_5x5.js）
```

### `manifest.json` 必須フィールド

| フィールド | 型 | 説明 |
|---|---|---|
| `id` | `String` | パック一意識別子（例: `mode.sandbox_lab`） |
| `name` | `String` | 表示名 |
| `version` | `String` | セマンティックバージョン（例: `3.1.0`） |
| `loaderApi` | `String` | 互換APIバージョン（`"1.0"` 必須） |
| `scripts` | `[String]` | 読み込む相対 JS パス配列 |
| `enabledByDefault` | `Bool` | 初回検出時の有効状態（省略時 `false`） |

## 3. JavaScript グローバル API (`loaderApi: "1.0"`)

`ModRuntime` が `JSContext` へ注入する標準グローバルオブジェクト・関数:

| シンボル | 役割 | 備考 |
|---|---|---|
| `ShogiMod.apiVersion` | `"1.0"` を返す | 互換性チェック用 |
| `ShogiMod.registerHook(hookName, fn)` | ゲームイベントへのフック登録 | 同一フックに複数登録可（登録順実行） |
| `ShogiMod.registerPiece(def)` | カスタム駒定義の登録 | `mod:<packId>:piece:<id>` へ自動名前空間化 |
| `ShogiMod.registerMode(def)` | カスタムモード定義の登録 | `sandbox_free_5x5` 等の盤面幅・ルール上書き |
| `ShogiMod.rng.next()` | `[0, 1)` の決定論的乱数を返す | `seed` により再現可能 |
| `ShogiMod.rng.int(min, max)` | `[min, max]` の整数乱数を返す | 境界含む |
| `ShogiMod.log(message)` | ランタイムログへ出力 | `ModManagerView` で閲覧可能 |
| `ShogiMod.getConfig(key, fallback)` | パック設定値の取得 | `config_schema.json` / `profiles/` 由来 |

## 4. ライフサイクルフック一覧

`hookHitCounts[hookName]` により各フックの呼び出し回数を計測する。

| フック名 | 発火タイミング | 主な用途 |
|---|---|---|
| `onInit` | パック読込完了時 | 初期設定・定数登録 |
| `onRunStart` | 新規ラン開始時 | モード初期化・初期盤面幅上書き |
| `onStageStart` | 各ステージ開始時 | 特殊スポーン・BGM変更・初期バフ |
| `onDraftGenerate` | ピック3択生成時 | 抽選プール拡張・出現重み調整 |
| `onPiecePicked` | 駒ピック確定時 | 配置スロット調整・連動追加効果 |
| `onTurnStart` | ターン開始時 | 定期スポーン・回復・寿命減算 |
| `onBeforeAttack` | ダメージ/効果判定直前 | 攻撃力補正・無効化判定フック |
| `onAfterDestroy` | 駒破壊確定直後 | 死亡時効果・分裂・ドロップ |
| `onTurnEnd` | ターン終了時 | 自動移動2回目・定期バフ・勝敗チェック |
| `onRunEnd` | 勝利/敗北確定時 | 統計・リザルトログ記録 |

## 5. `config_schema.json` と `profiles/*.json`

- `config_schema.json` で宣言した `boolean` / `integer` / `number` / `string` / `enum` 項目を `ModManagerView` が動的フォームとして描画する。
- `profiles/*.json` はスキーマに対する既定値セットであり、ユーザーがプロファイルを切り替えるだけで複数バランスを試せる。
- スキーマ外の未知キーは警告ログを残しつつ保持せず破棄する。

## 6. 決定論的 PRNG と再現性

- ラン開始時に `seed: UInt64` を固定し、Swift 側と JS 側で同じ乱数列基盤（SplitMix64 / Xorshift 系）を共有する。
- 同じ `seed`・同じ有効パック・同じ操作列で常に同一のドラフト結果と自動駒挙動を再現できることを目標とする。

## 7. サンドボックス制約

- `XMLHttpRequest` / `fetch` / WebSocket 等の外部通信APIは提供しない。
- ローカルファイルシステムへの任意書き込みAPIは提供しない。
- 1回のフック呼び出しが無限ループに陥らないよう、実行時間監視またはステップ上限の組み込みを推奨する（Phase 3）。
- 例外が発生した場合は該当フックのみ失敗扱いとし、ゲーム進行を止めずにログへ出力する。

## 8. 妄想パックとの位置づけ

本家のゲームルールと衝突しやすい妄想駒・妄想ステージは、エンジン本体の標準パック（`official`）とは別に **独立した `fanmade` データパック**として扱う。UI トグルで `ON / OFF` でき、外部 `ShogiModPack` とも共存可能なID名前空間を維持する（詳細: [07_FANMADE_INTEGRATION_SPEC.md](07_FANMADE_INTEGRATION_SPEC.md)）。
