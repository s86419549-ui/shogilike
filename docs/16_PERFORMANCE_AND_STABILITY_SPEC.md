# 16. パフォーマンス・安定性・非脱獄環境制約仕様

本ドキュメントは、**iPhone 14 Plus / iOS 27.0.1（非脱獄・KravaSigner サイドロード）** をターゲット実機とした場合の、描画性能・メモリ管理・長期戦安定性・JavaScriptCore サンドボックス安全性・ビルド制約を定義する。

## 1. 非脱獄 iOS 27.0.1 制約（絶対厳守）

- **動的コード改変禁止**: `CydiaSubstrate`、インラインフック、メモリパッチ、コード署名バイパス、JIT 依存の独自バイナリ実行を一切含めない。
- **標準フレームワーク完結**: `SwiftUI` / `Foundation` / `JavaScriptCore` / `AVFoundation` のみで構成する。
- **外部ローダー非依存**: 既存 `ShogiModLoader` への参照・リンク・流用を完全に排除する。
- **権限最小化**: `Info.plist` には Mod 配置用の `UIFileSharingEnabled` と `LSSupportsOpeningDocumentsInPlace` のみを含め、不要なネットワーク/トラッキング権限を持たせない。
- **iOS Shallow Bundle 規約（厳守）**:
  - `project.yml` のリソース配置は必ず `buildPhase: resources` によるフラットコピーとし、`type: folder` を絶対に使用しない。
  - `Payload/ShogiLike.app/Resources/` ディレクトリが存在すると KravaSigner 等での再署名・インストール時に `Unknown` エラーや起動失敗を引き起こすため、JSON・MP3 等の全バンドルリソースは `.app` ルート直下へフラット配置する。

## 2. 盤面描画パフォーマンス基準

| 盤面サイズ | マス数 | 推奨描画方針 |
|---|---|---|
| `5×5` / `7×7` / `9×9` | 25〜81 | 通常の SwiftUI `Grid` / `LazyVGrid` で十分 60fps 維持 |
| `11×11` | 121 | 静的背景＋駒レイヤーを分離し、選択ハイライト変更時に全駒再計算を避ける |
| `19×19`（妄想クソデカ） | 361 | 罫線・背景グラデーションは `Canvas` 一括描画。全体俯瞰↔ピンチズーム時は `drawingGroup()` または軽量セル化で再描画負荷を削減 |

- **再描画の局所化**: `BoardState` の差分（選択中座標・ハイライト集合・アニメーション中エフェクト）を `Equatable` で細分化し、バトルログ追記のたびに盤面全体を再レイアウトしない。
- **バトルログ上限**: 画面内ログ保持件数は直近 **100〜200件** にリングバッファ制限し、76ターン超の長期戦（`終末` 等）でもメモリ膨張を防ぐ。

## 3. 長期戦・大量生成・メモリ管理

- **Json リソースの遅延/一回読込**:
  - `official_pieces.json` / `official_stages.json` は初回起動時に1度だけメモリキャッシュ。
  - 大容量の `fanmade_pieces.json`（妄想駒大全・元データ約2.4MB由来）は、**`妄想駒をプールに含める` ON 時または図鑑の妄想タブを開いた時のみ遅延ロード**し、通常プレイの起動速度とメモリを節約する。
- **無限ループ / 連鎖暴走ガード**:
  - 死亡時分裂（`龍頭` 等）・相互変化・連鎖生成には **1ターンあたりの最大解決ステップ上限**（例: `maxAbilityStepsPerTurn = 512`）を設け、上限到達時は強制中断してログに記録する。
  - `ModRuntime` の JS フック呼び出しは例外を `exceptionHandler` で捕捉し、無限再帰やクラッシュからエンジンを保護する。

## 4. 自動保存・クラッシュ耐性

- `settings.json` / `progression.json` / `mid_run_save.json` はすべて **アトミック書き込み**（一時ファイル→リネーム）を行う。
- `mid_run_save.json` のデコード失敗や Mod 欠損時は、自動バックアップ（`mid_run_save.corrupted.json`）を退避した上でタイトル画面へ安全復帰する。

## 5. CI・静的品質ゲート

GitHub Actions（`.github/workflows/ios-build.yml`, `macos-26`）で毎回確認する最低基準:
1. `swift test` が **0 failures** で通過すること（[13_TEST_AND_VERIFICATION_SPEC.md](13_TEST_AND_VERIFICATION_SPEC.md)）。
2. `xcodegen generate` および unsigned `.ipa` ビルドが成功すること。
3. `Sources/` 配下に `CydiaSubstrate`・`shogiloader` への参照が **0 件**であること。
4. `docs/wiki/extracted/` の11ファイルが無改変であること。
5. `Payload/ShogiLike.app/Resources/` が存在せず、JSON・MP3 リソースが `.app` 直下にフラット配置されていること。
