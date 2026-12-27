# GEMINI.md — ShogiLike 開発ガイドライン・絶対規約

## 1. プロジェクト概要

**`ShogiLike`** は、ローグライク将棋ゲーム『将棋ライク』を **100% 自己完結のスタンドアロン SwiftUI iOS アプリ**として忠実に再現・拡張するプロジェクトである。

- リポジトリルート: `C:\Users\shoma\Gemini\shogilike\`
- ターゲット OS: iOS 16.0+（実機確認環境: iPhone 14 Plus / iOS 27.0.1 非脱獄・KravaSigner サイドロード）
- ビルド基盤: SwiftPM (`Package.swift`) + XcodeGen (`project.yml`) + GitHub Actions (`.github/workflows/ios-build.yml`, `macos-26`)
- 対応 Mod 形式: `ShogiModPack` v3.1.0 (`loaderApi: "1.0"`)
- 収録データ方針:
  - **本家公式データ（デフォルト有効）**: 抽出済み Wiki データ（`docs/wiki/extracted/` の本編8ファイル）に完全準拠
  - **妄想駒・妄想ステージ（切替モードで分離）**: 抽出済み Wiki データ（`docs/wiki/extracted/fanmade/` の3ファイル）を独立パック／モードとして収録し、本家データと衝突させない

## 2. 絶対禁止事項（ハード制約）

1. **既存ローダー非依存**: `C:\Users\shoma\Gemini\shogiloader\ShogiModLoader` のソースコード・バイナリ・コアライブラリ・ヘッダーを一切参照・リンク・コピーしない。
2. **ネイティブフック・メモリ改変禁止**: `CydiaSubstrate`、インラインフック、動的バイナリ改変、オフセット指定メモリパッチ、コード署名バイパス処理を一切実装・記述しない（非脱獄 iOS 27.0.1 は署名済みコードページの改変を `CODESIGNING / Invalid Page` で即強制終了するため）。
3. **抽出元生データの破壊禁止**: `docs/wiki/extracted/` 配下の11ファイルは一次ソースのアーカイブであり、手動上書き・削除してはならない。
4. **推測による数値捏造禁止**: 駒ステータス、移動範囲、能力、ステージ初期配置、スポーンターン、隠し仕様は必ず `docs/wiki/extracted/` の記述を根拠にする。未記載・曖昧な箇所は「要検証」「Wiki未記載」と明記する。
5. **ディレクトリ境界**: すべてのドキュメント・ソースコード・スクリプト・テストは `C:\Users\shoma\Gemini\shogilike\` 内に収める。
6. **iOS Shallow Bundle 規約（厳守）**: `project.yml` では JSON・MP3 等のリソースを必ず `buildPhase: resources` でフラットコピーし、`type: folder` を絶対に使用しない。`Payload/ShogiLike.app/Resources/` ディレクトリが存在すると KravaSigner 等で `Unknown` / インストール失敗となるため、生成してはならない。
7. **音響アセット制作規約（MIDI ファースト必須）**: BGM・ジングル・SE において、AI による低品質な直接 MP3 生成やチープな単音波形合成（素のサイン波・矩形波の直接出力）を禁止する。必ず **マルチトラック Standard MIDI (`.mid`) を先に作成 → SoundFont (`FluidSynth` 等) で WAV レンダリング → `ffmpeg` で音量正規化・MP3 変換** するパイプラインを経由すること（詳細は `docs/12_AUDIO_AND_VFX_SPEC.md`）。

## 3. ディレクトリ構成

```text
C:\Users\shoma\Gemini\shogilike\
├── GEMINI.md                          # 本ファイル（全体規約・索引）
├── README.md                          # プロジェクト概要・ビルド・Mod導入手順
├── Package.swift                      # SwiftPM定義（ShogiLikeEngine / ShogiLikeApp / Tests）
├── project.yml                        # XcodeGenプロジェクト定義（iOS 16+・フラットリソース配置）
├── .github/workflows/ios-build.yml    # GitHub Actions（swift test + unsigned .ipa + 自動Release, macos-26）
├── scripts/
│   ├── parse_wiki_html.py             # shogihtml/*.html → docs/wiki/extracted/*.md（標準ライブラリのみ）
│   ├── build_game_data.py             # HTML/MD → Resources/*.json 生成・検証（--check 対応）
│   └── generate_audio_from_midi.py    # assets_src/midi/*.mid → FluidSynth → FFmpeg 192kbps MP3（--check 対応）
├── assets_src/
│   └── midi/                          # マルチトラック Standard MIDI 原本（全23スロット: BGM11 + SE12）
├── Sources/
│   ├── ShogiLikeEngine/               # 純Swiftゲームエンジン（UI非依存・決定論的）
│   │   ├── ResourceBundle.swift       # SwiftPM / XcodeGen リソース解決
│   │   ├── SeededPRNG.swift           # 決定論的64bit PRNG（セーブ復元対応）
│   │   ├── GameModeConfig.swift       # モード・裏フラグ・排他制御・妄想切替
│   │   ├── PieceTypes.swift           # 駒型・ResistanceFlags・InfinityNotation・DTO
│   │   ├── PieceRepository.swift      # 公式205駒（即時）・妄想駒（遅延）JSONローダー
│   │   ├── StageRepository.swift      # 公式17ステージ・妄想ステージJSONローダー
│   │   ├── BoardState.swift
│   │   ├── DraftSystem.swift
│   │   ├── AbilityEngine.swift        # 7段階解決・自動駒・シークレット/ステージギミック
│   │   ├── SaveManager.swift          # settings/progression/mid_run アトミック保存・BattleLogEntry
│   │   ├── ModRuntime.swift           # JavaScriptCore 軽量ランタイム（loaderApi: "1.0"）
│   │   ├── BattleEngine.swift         # ターンループ・敵攻撃圏/警告マス算出・陣営色分けログ
│   │   ├── SimpleAI.swift
│   │   └── Resources/                 # バンドルJSON（official/fanmade/report、.app直下フラット配置）
│   └── ShogiLikeApp/                  # SwiftUI iOSアプリ層
│       ├── Info.plist                 # UIFileSharingEnabled / LSSupportsOpeningDocumentsInPlace
│       ├── Audio/                     # MIDI→FluidSynth→MP3 生成済み全23音源（.app直下フラット配置）
│       ├── SoundAndHapticsManager.swift # AVAudioSession(.ambient)・二次音量・BGM上書き・ハプティクス
│       ├── ShogiLikeApp.swift
│       ├── GameViewModel.swift
│       ├── ShogiDesignComponents.swift# 本家準拠フラット駒・7×7グリッド・詳細パネル・20fps VFX
│       ├── TitleView.swift            # 市松襖・赤チェック・クリアデータ検知モーダル・0.30sタメ遷移
│       ├── BattleView.swift           # 陣地ティント・⚠️2用途・未選択透過パネル・白背景降順ログ
│       ├── DraftView.swift            # ミニ枠廃止・大型3択・勝利バナー残留・枠なし決定
│       ├── ClearScreenView.swift      # 完全制覇・出典区分クレジット・アンロック通知
│       ├── EncyclopediaView.swift     # 公式/妄想/Mod タブ分離図鑑・Tier C閲覧専用表示
│       └── ModManagerView.swift
├── Tests/
│   └── ShogiLikeEngineTests/
│       └── ShogiLikeEngineTests.swift
├── shogihtml/                         # ユーザー提供のWiki保存HTML原本
└── docs/
    ├── 01_ARCHITECTURE.md             # 全体アーキテクチャ設計
    ├── 02_MOD_API_SPEC.md             # JavaScriptCore Mod API / ShogiModPack v3.1.0 仕様
    ├── 03_GAME_RULES_REF.md           # 本家公式コアゲームルール
    ├── 04_ABILITY_ENGINE_SPEC.md      # 全能力キーワード・耐性・解決順序・エッジケース仕様
    ├── 05_STAGES_1_TO_17_SPEC.md      # 全16ステージ＋裏ボス「終末」完全仕様
    ├── 06_MODES_AND_DIFFICULTY_SPEC.md# 表/裏×ノーマル/ハード・解禁要素・トップシークレット
    ├── 07_FANMADE_INTEGRATION_SPEC.md # 妄想駒・妄想ステージ分離統合仕様
    ├── 08_PIECE_DATA_PIPELINE_SPEC.md # 抽出MD→バンドルJSON生成パイプライン仕様
    ├── 09_UI_UX_SPEC.md               # 本家アプリ版準拠 UI/UX・演出・レスポンシブ仕様
    ├── 10_SAVE_AND_PROGRESSION_SPEC.md# セーブ・途中保存・進捗・アンロック仕様
    ├── 11_AI_BEHAVIOR_SPEC.md         # 敵AI・自動駒行動アルゴリズム仕様
    ├── 12_AUDIO_AND_VFX_SPEC.md       # 音響（MIDI→MP3・BGM/SE）・VFX・ハプティクス詳細仕様
    ├── 13_TEST_AND_VERIFICATION_SPEC.md# テスト・回帰検証マトリクス仕様
    ├── 14_DATA_SCHEMA_SPEC.md         # JSONデータスキーマ・バリデーション詳細仕様
    ├── 15_LOCALIZATION_AND_ACCESSIBILITY_SPEC.md # 表記統一・版差異・アクセシビリティ仕様
    ├── 16_PERFORMANCE_AND_STABILITY_SPEC.md      # 性能・長期戦安定性・非脱獄環境制約
    ├── 17_STANDALONE_APP_SPEC.md      # ロードマップ・画面仕様・CI/受入基準
    └── wiki/
        ├── 01_GENERAL_GUIDE.md        # Wiki総合ガイド要約・一次ソースURL
        ├── 02_PIECES_SUMMARY.md       # 全公式駒サマリー（レアリティ別・派生・敵専用）
        ├── 03_STAGES_AND_MODES.md     # ステージ・ハード攻略・裏ボス要点索引
        └── extracted/                 # 【改変禁止】HTML抽出一次データ（全11ファイル）
            ├── abilities.md
            ├── all_pieces.md
            ├── hard_mode.md
            ├── hidden_boss.md
            ├── piece_relations.md
            ├── secret_pieces.md
            ├── stages.md
            ├── top_secret.md
            └── fanmade/
                ├── fan_pieces_encyclopedia.md
                ├── fan_stages_series.md
                └── fan_stages_chat2.md
```

## 4. 一次ソース索引（`docs/wiki/extracted/`）

| ファイル | 内容 | 主な参照先ドキュメント |
|---|---|---|
| `abilities.md` | 全能力キーワード・無効系・隠し能力・エッジケース | `docs/04_ABILITY_ENGINE_SPEC.md` |
| `all_pieces.md` | システム・本将棋・コモン・上級・シルバー・ゴールド・敵専用・シークレット駒データ | `docs/wiki/02_PIECES_SUMMARY.md`, `docs/08_PIECE_DATA_PIPELINE_SPEC.md` |
| `stages.md` | 全16ステージ初期配置・5→7→9筋拡大・ピック自動配置順・攻略・隠し仕様 | `docs/03_GAME_RULES_REF.md`, `docs/05_STAGES_1_TO_17_SPEC.md` |
| `hard_mode.md` | ハードモード攻略・各駒評価・Level別対策・アップデート変遷 | `docs/06_MODES_AND_DIFFICULTY_SPEC.md`, `docs/wiki/03_STAGES_AND_MODES.md` |
| `hidden_boss.md` | 第17ステージ「終末」（裏ボス）・ターン別スポーン表・20ターン耐久後ギミック | `docs/05_STAGES_1_TO_17_SPEC.md`, `docs/06_MODES_AND_DIFFICULTY_SPEC.md` |
| `secret_pieces.md` | シークレットレア（一撃・輝星・五条・葬送・花畑・希望・勇次・終末・神獣・神龍） | `docs/06_MODES_AND_DIFFICULTY_SPEC.md`, `docs/wiki/02_PIECES_SUMMARY.md` |
| `top_secret.md` | 裏ハード裏ボス撃破で解禁される「敵専用駒使用可能モード」仕様と所感 | `docs/06_MODES_AND_DIFFICULTY_SPEC.md` |
| `piece_relations.md` | 駒相関図ページのメタデータ・添付SVG一覧 | `docs/wiki/02_PIECES_SUMMARY.md` |
| `fanmade/fan_pieces_encyclopedia.md` | 妄想駒大全（大容量・約2.4MB・14,472行） | `docs/07_FANMADE_INTEGRATION_SPEC.md` |
| `fanmade/fan_stages_series.md` | 妄想ステージ一覧（シリーズ：高難易度版1〜16+裏ボス、確定負け等） | `docs/07_FANMADE_INTEGRATION_SPEC.md` |
| `fanmade/fan_stages_chat2.md` | 妄想ステージチャット2（公式駒縛り・19マス巨大盤面・勝たせる気しかない等） | `docs/07_FANMADE_INTEGRATION_SPEC.md` |

## 5. 自立開発ワークフロー

1. **仕様確認ファースト**: 実装変更の前に該当する `docs/01`〜`17` を確認し、ルール解釈のズレや重複実装を防ぐ。
2. **純Swiftエンジン優先**: 盤面・能力・ターンループ・AI・ドラフト・Mod連携はすべて `Sources/ShogiLikeEngine/` に集約し、SwiftUI View にゲームロジックを書かない。
3. **データ駆動**: 駒・ステージ・妄想パックの大量定義を Swift ファイルにベタ書きせず、`docs/08_PIECE_DATA_PIPELINE_SPEC.md` に沿った JSON リソースとローダーで扱う。
4. **決定論的検証**: 乱数は `ModRuntime` / `BattleEngine` のシード付き PRNG を経由し、Windows 開発機では Python によるデータ検証、GitHub Actions (`macos-26`) では `swift test` と XcodeGen + unsigned `.ipa` ビルド（および `.app/Resources/` 非存在チェック）で検証する。
5. **ドキュメント同期**: 仕様・データスキーマ・API を変更したターンで、関連 `.md` も必ず同時に更新する。
