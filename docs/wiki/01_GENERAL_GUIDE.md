# Wiki 総合ガイド要点（一次ソース索引）

『将棋ライク攻略@wiki』から取得・抽出した一次資料のURLおよび基本前提のまとめ。

## 1. 一次ソース URL 一覧

| ページ | URL | ローカル抽出ファイル |
|---|---|---|
| トップページ | `https://w.atwiki.jp/shougi_like/` | — |
| 総合ガイド | `https://w.atwiki.jp/shougi_like/pages/43.html` | — |
| コモンレアの駒一覧 | `https://w.atwiki.jp/shougi_like/pages/17.html` | `extracted/all_pieces.md` に統合収録 |
| シルバーレアの駒一覧 | `https://w.atwiki.jp/shougi_like/pages/18.html` | `extracted/all_pieces.md` に統合収録 |
| ゴールドレアの駒一覧 | `https://w.atwiki.jp/shougi_like/pages/19.html` | `extracted/all_pieces.md` に統合収録 |
| ステージ攻略 | `https://w.atwiki.jp/shougi_like/pages/20.html` | `extracted/stages.md` |
| 将棋ライクの能力一覧 | `https://w.atwiki.jp/shougi_like/pages/254.html` | `extracted/abilities.md` |
| ハードモード攻略 | ローカルHTML提供 | `extracted/hard_mode.md` |
| 裏ボス攻略 | ローカルHTML提供 | `extracted/hidden_boss.md` |
| シークレットレアの駒一覧 | ローカルHTML提供 | `extracted/secret_pieces.md` |
| トップシークレット | ローカルHTML提供 | `extracted/top_secret.md` |
| 駒相関図 | ローカルHTML提供 | `extracted/piece_relations.md`（添付SVG名一覧） |
| 妄想駒大全 | ローカルHTML提供 | `extracted/fanmade/fan_pieces_encyclopedia.md` |
| 妄想ステージ一覧（シリーズ） | ローカルHTML提供 | `extracted/fanmade/fan_stages_series.md` |
| 妄想ステージチャット2 | ローカルHTML提供 | `extracted/fanmade/fan_stages_chat2.md` |

## 2. アプリ版と Unityroom 版の主な差異

本プロジェクトは原則として **アプリ版（最新仕様）** を基準とする。

- **ステージ数**: アプリ版は全 16 ステージ＋裏ボス（Lv17）。Unityroom版は全 14 ステージ＋裏ボス（Lv15）。
- **追加ステージ**: アプリ版で Lv10「ヴァナコンビ」・Lv11「乙変」・Lv14「魔王」・Lv15「聖帝」が差し込まれた。
- **ダメージ無効表記**: アプリ版は `-`、Unityroom版は `∞`。
- **シークレット差**: アプリ版限定で `勇次` が追加。`五条` はアプリ版で王城にも効果が通る。`神獣` の攻撃力はアプリ版が 4（Unityroom版は 2）、`神龍` はアプリ版限定。
- **希望の20ターン目**: アプリ版では全味方破壊後に一撃・五条・葬送・勇次を召喚（Unityroom版は周囲1マス破壊＆勇次なし）。
- **削除・変更された要素**: `防御無視無効` はアプリ版更新で削除。`強歩`・`終戦` は Unityroom 版コモンからアプリ版シルバー／ゴールド（敵専用）へ変更。

## 3. 基本戦略の要点（Wiki総合）

- **持ち駒がない**ため、駒の交換価値よりも「盤面を塞がないか」「横に動けるか」「敵の特定ギミックに対する回答になるか」が重要。
- **自動駒の運要素**が非常に大きいため、1回ごとの勝敗よりも各レベル（Lv3女傑、Lv5角桂、Lv7腐敗、Lv9ヒュドラ、Lv10主盾・空蝉、Lv11乙変、Lv12自動駒、Lv13女帝、Lv14魔王、Lv15聖帝、Lv16複合）への対策駒バランスを意識する。
- **パス**を活用して敵の歩兵や自動駒の悪手を待つテクニックが序盤・終盤ともに有効。
