# ShogiLike

『将棋ライク』を **100% 自己完結のスタンドアロン SwiftUI iOS アプリ**として忠実に再現し、`ShogiModPack` v3.1.0 (`loaderApi: "1.0"`) の読み込みと妄想駒・妄想ステージの切替モードを備えたプロジェクトです。

- 既存 `shogiloader` / `ShogiModLoader` のコアライブラリは一切使用しません。
- `CydiaSubstrate`・インラインフック・バイナリパッチは一切含みません（非脱獄 iOS 27.0.1 動作前提）。
- 本家公式データ（Wiki 抽出済み8ファイル）と妄想データ（同3ファイル）を分離管理します。

## 主な特徴

- **純 Swift ゲームエンジン (`ShogiLikeEngine`)**: 持ち駒なし・`ATK - DEF` ダメージ・2大勝利条件（王城HP 0 / 敵非王駒全滅）・5→7→9筋の盤面拡大・ピック自動配置順・パス・能力解決エンジンを UI から完全分離。
- **全4モード＋隠し要素設計**: 表/裏 × ノーマル/ハード、2つの裏フラグ、第17ステージ「終末」（裏ボス）、シークレットレア、トップシークレット（敵専用駒使用可能モード）。
- **軽量 Mod ランタイム (`ModRuntime`)**: 標準 `JavaScriptCore` で `ShogiModPack` v3.1.0 (`loaderApi: "1.0"`) の JS スクリプト・決定論的 PRNG・フックを実行。
- **妄想駒・妄想ステージ対応**: 本家データと名前・平衡性が衝突しないよう、独立パック＆UIトグルで切替可能。
- **iOS ファイル共有対応**: `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace` により、iPhone の「ファイル」アプリから Mod パックを直接配置可能。

## ドキュメント一覧

| ドキュメント | 内容 |
|---|---|
| [GEMINI.md](GEMINI.md) | 開発規約・ハード制約・全ソース索引 |
| [docs/01_ARCHITECTURE.md](docs/01_ARCHITECTURE.md) | 全体アーキテクチャ・モジュール責務 |
| [docs/02_MOD_API_SPEC.md](docs/02_MOD_API_SPEC.md) | `loaderApi: "1.0"` & `ShogiModPack` v3.1.0 仕様 |
| [docs/03_GAME_RULES_REF.md](docs/03_GAME_RULES_REF.md) | 本家公式コアゲームルール・盤面拡大・配置順 |
| [docs/04_ABILITY_ENGINE_SPEC.md](docs/04_ABILITY_ENGINE_SPEC.md) | 全能力キーワード・耐性・解決順序・エッジケース |
| [docs/05_STAGES_1_TO_17_SPEC.md](docs/05_STAGES_1_TO_17_SPEC.md) | 全16ステージ＋裏ボス「終末」完全仕様 |
| [docs/06_MODES_AND_DIFFICULTY_SPEC.md](docs/06_MODES_AND_DIFFICULTY_SPEC.md) | 表/裏×ノーマル/ハード・上級枠・シークレット・敵専用モード |
| [docs/07_FANMADE_INTEGRATION_SPEC.md](docs/07_FANMADE_INTEGRATION_SPEC.md) | 妄想駒・妄想ステージ分離統合設計 |
| [docs/08_PIECE_DATA_PIPELINE_SPEC.md](docs/08_PIECE_DATA_PIPELINE_SPEC.md) | Wiki抽出MD→バンドルJSON生成パイプライン |
| [docs/09_UI_UX_SPEC.md](docs/09_UI_UX_SPEC.md) | 本家アプリ版準拠 UI/UX・演出・レスポンシブ仕様 |
| [docs/10_SAVE_AND_PROGRESSION_SPEC.md](docs/10_SAVE_AND_PROGRESSION_SPEC.md) | セーブ・途中保存・進捗・アンロック・図鑑分離仕様 |
| [docs/11_AI_BEHAVIOR_SPEC.md](docs/11_AI_BEHAVIOR_SPEC.md) | 敵AI・自動駒（ランダム／敵感知）行動アルゴリズム |
| [docs/12_AUDIO_AND_VFX_SPEC.md](docs/12_AUDIO_AND_VFX_SPEC.md) | BGM/SEスロット・BGM上書き優先・VFX・演出速度定数 |
| [docs/13_TEST_AND_VERIFICATION_SPEC.md](docs/13_TEST_AND_VERIFICATION_SPEC.md) | 単体・回帰・エッジケース・データ分離テストマトリクス |
| [docs/14_DATA_SCHEMA_SPEC.md](docs/14_DATA_SCHEMA_SPEC.md) | JSONデータスキーマ・多段成り・検証レポート規約 |
| [docs/15_LOCALIZATION_AND_ACCESSIBILITY_SPEC.md](docs/15_LOCALIZATION_AND_ACCESSIBILITY_SPEC.md) | アプリ版/Unityroom版差異・表記統一・アクセシビリティ |
| [docs/16_PERFORMANCE_AND_STABILITY_SPEC.md](docs/16_PERFORMANCE_AND_STABILITY_SPEC.md) | 19×19描画・長期戦・iOS 27.0.1 非脱獄環境制約 |
| [docs/17_STANDALONE_APP_SPEC.md](docs/17_STANDALONE_APP_SPEC.md) | MVP・フェーズ別ロードマップ・受入基準 |
| [docs/wiki/01_GENERAL_GUIDE.md](docs/wiki/01_GENERAL_GUIDE.md) | Wiki総合ガイド要約・一次URL一覧 |
| [docs/wiki/02_PIECES_SUMMARY.md](docs/wiki/02_PIECES_SUMMARY.md) | 全公式駒サマリー（本将棋・コモン・銀・金・敵・シークレット） |
| [docs/wiki/03_STAGES_AND_MODES.md](docs/wiki/03_STAGES_AND_MODES.md) | ステージ攻略・ハード攻略・裏ボス要点索引 |

## ビルド・テスト

### macOS / GitHub Actions (`macos-15`)

```bash
# エンジン単体テスト
swift test

# XcodeGen でプロジェクト生成
xcodegen generate

# unsigned .ipa ビルド（CI ワークフローで自動実行）
# .github/workflows/ios-build.yml を参照
```

### Windows（データ抽出・ドキュメント検証）

```powershell
# shogihtml/*.html から docs/wiki/extracted/*.md を再抽出（標準ライブラリのみ）
python scripts/parse_wiki_html.py
```

## iOS 実機への Mod パック導入

1. アプリを一度起動して `Documents/Mods/` ディレクトリを作成する。
2. iPhone の「ファイル」アプリ → このiPhone内 → `ShogiLike` → `Mods` を開く。
3. `ShogiModPack` 互換のパックフォルダ（`manifest.json`・`*.js`・`config_schema.json` 等）を配置する。
4. アプリ内の `ModManagerView` でパックを有効化し、再読込する。

## ライセンス・出典境界

本プロジェクトは『将棋ライク』のゲームルール研究および個人用スタンドアロン再実装です。一次データ出典の URL は [docs/wiki/01_GENERAL_GUIDE.md](docs/wiki/01_GENERAL_GUIDE.md) にまとめています。
