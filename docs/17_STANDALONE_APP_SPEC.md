# 17. スタンドアロンアプリ実装ロードマップ・受入基準

本ドキュメントは、`ShogiLike`（SwiftUI iOS スタンドアロンアプリ）のフェーズ別開発計画、画面仕様、テスト計画、GitHub Actions CI 受入基準を定義する。

## 1. 画面構成と遷移

```text
TitleView
 ├── [ゲーム開始] → (クリアデータ検知モーダル任意) → DraftView (開始時ピック) → BattleView (Lv1..16/17)
 │                                                                              ├── 勝利 → DraftView (ライブ盤面＋勝利バナー背後) → 次Lv
 │                                                                              ├── 敗北 → TitleView（リトライ / コンティニューなし）
 │                                                                              └── 完全クリア → ClearScreenView（クレジット＆解禁）→ TitleView
 ├── [モード設定]
 │    ├── 難易度: ノーマル / ハード
 │    ├── 裏フラグ①（敵城HP増） / 裏フラグ②（自城HP持越: 初期10）
 │    ├── シークレットを出す（ハード/裏とは排他制御）
 │    ├── 敵専用駒モード（トップシークレット）
 │    └── 妄想モード（妄想駒プールON/OFF・妄想ステージパック選択）
 ├── [図鑑] → EncyclopediaView（公式 / 妄想 / Mod タブ分離）
 └── [Mod管理] → ModManagerView
                  ├── Documents/Mods/ 一覧・有効/無効切替
                  ├── config_schema.json 動的設定・profiles 切替
                  ├── シード固定 (seed)
                  └── hookHitCounts / ランタイムログ確認
```

## 2. フェーズ別ロードマップ

### Phase 0: 基盤スキャフォールド（完了）
- SwiftPM (`Package.swift`) / XcodeGen (`project.yml`) / GitHub Actions (`.github/workflows/ios-build.yml`) 構築
- `ShogiLikeEngine` 最小コア（`PieceTypes`, `BoardState`, `DraftSystem`, `BattleEngine`, `SimpleAI`, `ModRuntime`）
- `ShogiLikeApp` 基本4画面（`TitleView`, `BattleView`, `DraftView`, `ModManagerView`）
- `shogihtml/` 全11ファイルの Markdown 抽出（`scripts/parse_wiki_html.py`）
- 全 `.md` ドキュメント体系の完全再構築

### Phase 1: データパイプライン & 公式データ完全ロード（完了）
- `scripts/build_game_data.py` 実装（`official_pieces.json` 205駒 / `official_stages.json` 17ステージ / `fanmade_pieces.json` / `fanmade_stages.json` / `data_import_report.json` 生成、`--check` 検証対応）
- `PieceRepository` / `StageRepository` / `GameModeConfig` / `ResourceBundle` 実装
- `5 → 7 → 9` 筋拡大および `最初`〜`15引`・`希望` の正確な自動配置スロットを全16ステージ＋Lv17で反映
- Lv2→Lv3 シルバー3枚確定、Lv9→Lv10 ゴールド3枚確定（表N）、ハード時ゴールド除外、シークレット排他制御を完全実装
- `TitleView` モード設定パネル、`DraftView` レアリティ表示・`成りを見る` 多段成りプレビュー、`BattleView` 背景テーマ・`-`/`∞` 表記統合

### Phase 2: 能力エンジン & 全ギミック再現（完了）
- `AbilityEngine.swift` 実装（7段階解決順序・`maxAbilityStepsPerTurn = 512`・`evasion`・`destroy` 非移動・`guts`・`suppressOnDeath`・成りチェーン置換）
- シークレット（`一撃` `2147483647` / `五条` 開幕`999` / `葬送` `花畑`+王城命中 / `輝星` BGM破壊後維持 / `希望` 20T覚醒）
- 主要ステージギミック（馬屋33T救世、ヒュドラ龍頭分裂・毒沼、乙変7T、魔王3T/10T破壊、聖帝20T帯子＆聖杯、Lv17終末2T〜20T→全滅クリア）
- 自動駒AIの2系統（ランダム / 敵感知）＋ `autoMoveHate`・`AI隠蔽`・`AI誤認`・`手動攻撃不可`・`聖龍` 王城除外、`SeededPRNG` 決定論タイブレーク
- `SaveManager.swift`（アトミック保存・`rngState`/`activeBGMTrackID` 復元・敗北時削除・純公式クリアのみアンロック算入）
- `Documents/Mods/` パス統一、`fanmade_pieces.json` 遅延ロード、`infinityNotation`（`∞`/`-`）切替、成り赤文字表示、単体テスト拡充（`docs/13` 主要ID網羅）

### Phase 3: Mod API 強化 & 妄想パック統合
- `ModRuntime.swift` へ `config_schema.json` / `profiles/*.json` 読込と実行時タイムアウトガード追加
- `ShogiModPack` v3.1.0（特に `sandbox_free_5x5.js`）の結合テスト
- `fanmade/` 3ファイルから Tier A 妄想駒および妄想ステージパック（公式駒縛り・高難易度版・確定負け・11筋/19筋対応）を生成・切替 UI 実装

### Phase 4: 本家完全再現 UI/VFX・MIDI音源パイプライン・iOS 実機リリース検証（実装完了・CI検証対象）
- 高フレームレート動画解析準拠の UI 完全刷新（肩の浅い完全フラット将棋駒、非反転角数値、縦レインボーシークレット、`終末` 黒文字、**`7×7` 移動範囲グリッド**、未選択時透過詳細パネル、白背景＋区切り線バトルログ、`⚠️` 敵攻撃圏内危険予告、敵ターン時 `パス` 非表示、`DraftView` ミニ盤面枠廃止）
- 本家演出・周辺画面実装（`開始!!` 水平2分割斬撃、`勝利` 白光沢スイープ＆ドラフト背景残留、白放射グロー球、炎＋煙爆発クラウド、白ピンク斬撃＋フローティング数値、`TitleView` クリアデータ検知モーダル、`ClearScreenView`、`EncyclopediaView`）
- **MIDI→SoundFont→MP3 音源パイプライン**（`assets_src/midi/*.mid` + `scripts/generate_audio_from_midi.py` + `SoundAndHapticsManager.swift`）および BGM 上書きスタック（`輝星`・`星鞠`・`希望`）とハプティクス連携
- iOS 27.0.1 非脱獄実機（iPhone 14 Plus / KravaSigner）でのサイドロード起動・長時間耐久・19×19盤面描画パフォーマンス確認

## 3. GitHub Actions CI & 受入基準

ワークフロー: `.github/workflows/ios-build.yml` (`macos-26`)

1. **`swift test` 全件パス**: エンジン単体テスト（盤面拡大、2大勝利条件、ダメージ計算、能力優先順、自動配置、PRNG再現性）が 0 failures で完了すること。
2. **XcodeGen 生成成功**: `xcodegen generate` がエラーなく完了すること。
3. **unsigned `.ipa` ビルド＆Shallow Bundle 検証成功**: 実機インストール用の署名なし `.ipa` が出力され、**`Payload/ShogiLike.app/Resources/` が存在せず** JSON・MP3 が `.app` 直下にフラット配置されていること（KravaSigner `Unknown` エラー防止）。
4. **自動 GitHub Release 発行**: `main` ブランチへのプッシュ・`v*` タグプッシュ・手動実行時は自動で GitHub Release（`v1.0.0-build.<RUN_NUMBER>` または指定タグ、`isLatest: true`）を作成し `ShogiLike-unsigned.ipa` を添付すること。
5. **禁止依存チェック**: `Sources/` 配下に `CydiaSubstrate` や `shogiloader` への参照が **0 件**であること。
6. **非脱獄起動確認**: 実機 iOS 27.0.1 で `CODESIGNING` エラーなくタイトル→ドラフト→バトル→図鑑→Mod画面が動作すること。
