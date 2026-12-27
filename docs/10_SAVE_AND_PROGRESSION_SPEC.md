# 10. セーブ・途中保存・進捗・アンロック仕様

本ドキュメントは、`ShogiLike` スタンドアロンアプリにおける **永続化データ・途中保存（中断セーブ）・クリア記録・図鑑・アンロックフラグ・ユーザー設定** の完全仕様を定義する。

- 保存先: アプリ内サンドボックス `Application Support/ShogiLike/`（iTunes/Finder ファイル共有から誤編集されにくい領域。外部 Mod のみ `Documents/Mods/` に配置）
- 名前空間分離: `official:` / `fanmade:` / `mod:<packId>:` の各進行状況・クリア記録・図鑑発見フラグを **完全に分離保存** する。
- 形式: UTF-8 JSON（`Codable`）。書き込みは **アトミック置換（`.tmp` → `rename`）** を必須とし、強制終了時のデータ破損を防ぐ。

## 1. 保存ファイル構成

| ファイル名 | 用途 | 主な更新タイミング |
|---|---|---|
| `settings.json` | 音量・振動・速度・表示設定・プレイヤー名 | UIトグル/スライダー変更時 |
| `progression.json` | 解禁フラグ・モード別クリア記録・図鑑発見済みID | ステージ完全クリア（`ClearScreenView` 遷移時）・図鑑確認時 |
| `mid_run_save.json` | バトル画面の `途中保存`・ドラフト直後オートセーブ | `途中保存` タップ / ステージ勝利直後 |
| `mod_prefs.json` | 有効パック一覧・シード固定値・`profiles` 選択状態 | `ModManagerView` 操作時 |

## 2. ユーザー設定スキーマ (`settings.json`)

```swift
public struct AppSettings: Codable, Sendable {
    public var schemaVersion: Int = 1
    public var playerName: String = "プレイヤー"
    public var bgmVolume: Double = 0.7            // 0.0...1.0（二次カーブ適用）
    public var seVolume: Double = 0.8             // 0.0...1.0（二次カーブ適用）
    public var hapticsEnabled: Bool = true        // 振動 [有り / 無し]
    public var animationSpeed: AnimationSpeed = .normal // .normal / .fast（速度 [普通 / 高速]）
    public var infinityNotation: InfinityNotation = .infinity // .infinity ("∞") / .hyphen ("-")
    public var enableFanmadePieces: Bool = false  // デフォルトOFF
    public var selectedFanmadeStagePack: String? = nil // nil = 本家公式ステージ
    public var confirmSurrenderDialog: Bool = true
}
```

- `infinityNotation`: 実機録画準拠の `∞` をデフォルトとし、アプリ版 Wiki 表記（`-`）と切替可能にする（[09_UI_UX_SPEC.md](09_UI_UX_SPEC.md)）。
- `enableFanmadePieces` / `selectedFanmadeStagePack` は初回起動時・リセット時ともに必ず `false` / `nil`（公式データのみ有効）。

## 3. 進捗・アンロック・クリア記録 (`progression.json`)

### 3.1 アンロックフラグ（本家準拠）

| フラグ | 解禁条件 | 効果 |
|---|---|---|
| `backFlag1Unlocked` | 表ノーマルまたは表ハードクリア | タイトル画面 `□ 敵王城の体力がレベルに応じて増加` を選択可 |
| `backFlag2Unlocked` | 表ノーマルまたは表ハードクリア | タイトル画面 `□ 自軍王城の体力持ち越し（初期HP10）` を選択可 |
| `secretRareUnlocked` | 表ハード（ゴールド除外）クリア | タイトル画面 `□ シークレット（ノーマル限定。コンティニュー出来ない）` を選択可 |
| `topSecretUnlocked` | 裏ハードで裏ボス（Lv17「終末」）撃破 | タイトル画面 `□ 敵専用駒を出す` を選択可 |

- **排他制御の永続化保護**: タイトル起動時、`secretRareEnabled` が `true` かつ（`hardMode` または裏フラグ①/②が `true`）の不整合状態を検出した場合は、`secretRareEnabled = false` に自動補正する。
- **クリアデータ検知モーダル**: クリア済み（いずれかの公式モードクリア）かつタイトルから「はじめる」を押した際、「クリアデータを検知しました。ゴールドレアが出なくなる高難易度モードで始めますか？」（`はい` / `いいえ`）を表示するか、タイトルの `ハードモード` チェックボックス直操作を優先するかは `showClearDataHardPrompt: Bool` で制御する。

### 3.2 クリア記録の分離ルール

```swift
public struct ClearRecord: Codable, Sendable, Identifiable {
    public var id: UUID
    public var namespace: ContentNamespace  // .official / .fanmade / .mod(packId)
    public var modeKey: String              // "front_normal" / "front_hard" / "back_normal" / "back_hard"
    public var usedSecret: Bool
    public var usedTopSecret: Bool
    public var usedFanmadePieces: Bool
    public var activeModPackIDs: [String]
    public var seed: UInt64
    public var clearedAtISO8601: String
    public var totalTurns: Int
    public var totalMoves: Int
    public var playerName: String
}
```

- **公式アンロック判定の厳格化**: `usedFanmadePieces == false` かつ `activeModPackIDs.isEmpty` の **純公式ラン** でのクリアのみを、公式アンロックフラグ（裏フラグ・シークレット・トップシークレット）の解禁条件に算入する。妄想駒や Mod 使用クリアは別枠記録として保存する。
- **図鑑発見フラグ**: `discoveredPieceIDs: Set<String>` を名前空間付きID（例: `official:piece:ichigeki`, `fanmade:piece:...`）で記録し、図鑑の `公式` / `妄想` / `Mod` タブで表示する。

## 4. 途中保存・中断セーブ (`mid_run_save.json`)

### 4.1 保存可能なタイミング
1. バトル画面下部 `途中保存` ボタン押下時（手動保存）
2. ステージ勝利後、`DraftView` へ遷移した瞬間（オートセーブ）

### 4.2 必須保存フィールド
- `schemaVersion`: データ構造バージョン
- `savedAtISO8601`: 保存日時
- `runConfig`: モード・裏フラグ①/②・シークレット・敵専用・妄想設定・有効 Mod 一覧
- `rngState`: シード付き PRNG の現在内部状態（**保存前後で同一の未来乱数列を再現**するため、単なる初期 seed ではなく現在ステートを保存）
- `stageIndex`: 現在のレベル（1〜17 / 妄想ステージID）
- `turnCount` / `totalMoveCount`: ターン数・合計手数
- `phase`: `.draft` / `.playerTurn` / `.enemyTurn`
- `boardState`: 可変幅・高さの盤面全駒（`PieceInstance` の現在HP・maxHP・ATK・DEF・成り段階・付与状態・座標・陣営・`ownerTag`）
- `playerKingCarryHP`: 裏フラグ②用の現在王城HP
- `draftHistory` / `currentDraftChoices`: 現在のドラフト候補3枚（`希望` 1枚単独含む）と配置済みスロット番号
- `activeBGMTrackID`: 現在再生中のBGM識別子（`輝星` の破壊後BGM維持状態を復元するため）
- `battleLogTail`: 直近ログ（最大100件、陣営区分＝青/赤色分けを保持して復元）

### 4.3 ロード・破棄ルール
- **敗北確定時**: `mid_run_save.json` を即削除する（コンティニュー不可の原作ルール遵守）。
- **完全クリア時**: クリア記録を `progression.json` へ書き込んだ後に `mid_run_save.json` を削除し、`ClearScreenView` へ遷移する。
- **Mod 差分・欠損ガード**: 保存時に有効だった Mod パックが見つからない・バージョン不整合・JSON 破損がある場合は、クラッシュせず警告アラート（「保存データを読み込めません。タイトルへ戻ります」）を表示し、ユーザー承認後に破棄またはバックアップ退避（`mid_run_save.corrupted.json`）する。
- **シークレットON時の制約**: 本家タイトル文言「シークレット（ノーマル限定。コンティニュー出来ない）」に合わせ、**敗北後リトライは不可**。途中中断からの再開（アプリ切替・終了後の復帰）のみ許容するか、設定で厳格オフにするかは実装時に `allowMidRunSaveWithSecret` で切替可能とする（デフォルト: 中断再開のみ可、敗北後は即破棄）。

## 5. マイグレーション方針
- 全 JSON の先頭に `schemaVersion: Int` を持たせる。
- 旧バージョン読込時は、不足フィールドに安全なデフォルト値を補完する段階的マイグレーション関数を通す。
- 未知の `schemaVersion`（ダウングレード等）は読み飛ばして破損上書きを防ぎ、ユーザーへ通知する。

## 6. 未確定事項
- 本家アプリ版の実データ保存形式そのものとの互換は目標外（スタンドアロン自己完結アプリのため独自JSONスキーマ）。
- iCloud 同期（CloudKit / Ubiquitous Container）は MVP 対象外とし、必要になった場合は Phase 4 以降で `progression.json` のみ任意対応を検討する。
