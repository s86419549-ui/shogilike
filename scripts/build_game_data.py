#!/usr/bin/env python3
"""将棋ライク データ生成・検証パイプライン (標準ライブラリのみ).

shogihtml/*.html および docs/wiki/extracted/fanmade/fan_pieces_encyclopedia.md から
Sources/ShogiLikeEngine/Resources/ 配下の 5 つの JSON リソースを生成・検証する。

出力ファイル:
  - official_pieces.json
  - official_stages.json
  - fanmade_pieces.json
  - fanmade_stages.json
  - data_import_report.json

使用例:
  python scripts/build_game_data.py           # 生成 + バリデーション
  python scripts/build_game_data.py --check   # 既存 JSON の整合性・最新性検証のみ
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
from html.parser import HTMLParser
import json
from math import gcd
from pathlib import Path
import re
import sys
from typing import Any


ROOT = Path(__file__).resolve().parent.parent
if str(Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parent))

from game_data_compiler import (
    LEGACY_BGM_MAP,
    OFFICIAL_ABILITIES_MAP,
    OFFICIAL_DESCRIPTIONS_BACKFILL,
    OFFICIAL_EFFECT_RANGES,
    OFFICIAL_RESISTANCE_ADDITIONS,
    VALID_BGM_SLOTS,
    compile_fanmade_abilities,
    compile_fanmade_movement,
    normalize_jp_text,
    stage_bgm_for_level,
)

HTML_DIR = ROOT / "shogihtml"
FANMADE_MD_PATH = ROOT / "docs" / "wiki" / "extracted" / "fanmade" / "fan_pieces_encyclopedia.md"
OUT_DIR = ROOT / "Sources" / "ShogiLikeEngine" / "Resources"

SCHEMA_VERSION = 1

# 公式主要駒の読みやすい固定 ASCII スラッグ（残りは決定論的コードポイントスラッグで衝突ゼロ保証）
OFFICIAL_SLUGS: dict[str, str] = {
    # システム / 本将棋
    "王城": "king_castle",
    "歩兵": "pawn",
    "香車": "lance",
    "桂馬": "knight",
    "銀将": "silver",
    "金将": "gold",
    "角行": "bishop",
    "竜馬": "horse",
    "飛車": "rook",
    "竜王": "dragon",
    # コモン主力・派生
    "砲台": "cannon_platform",
    "馬屋": "umaya",
    "救世": "kyuusei",
    "鉄華": "tekka",
    "騎馬": "kiba",
    "重騎": "juuki",
    "輪廻": "rinne",
    "如来": "nyorai",
    "怨霊": "onryou",
    "暴馬": "wild_horse",
    "人柱": "hitobashira",
    "寄生": "kisei",
    "鞠男": "mario",
    "超鞠": "chou_mario",
    "火鞠": "hi_mario",
    "甲鞠": "kou_mario",
    "巨鞠": "kyo_mario",
    "小鞠": "ko_mario",
    "星鞠": "hoshi_mario",
    "一平": "ippei",
    "成平": "naripei",
    "鍋熱": "nabeatsu",
    "阿呆": "ahou",
    "博之": "hiroyuki",
    "論破": "ronpa",
    "教師": "kyoushi",
    "岩男": "iwao",
    "電脳": "dennou",
    "巨車": "kyosha",
    "倒産": "tousan",
    "大工": "daiku",
    "弓兵": "yumihei",
    "剣製": "kensei",
    "終式": "shuushiki",
    "福袋": "fukubukuro",
    "秘宝": "hihou",
    "農兵": "nouhei",
    "司教": "shikyou",
    "枢機": "suuki",
    "羅輯": "luoji",
    "聖徒": "seito",
    "邪徒": "jato",
    # シルバー主力・派生
    "主盾": "shujun",
    "ぬに": "nuni",
    "錬金": "renkin",
    "真理": "shinri",
    "鋼鎧": "kougai",
    "病人": "byounin",
    "張飛": "chouhi",
    "張角": "choukaku",
    "罠師": "wanashi",
    "地雷": "jirai",
    "来羅": "raira",
    "小鳥": "kotori",
    "神風": "kamikaze",
    "邪剣": "evil_sword",
    "逝魔": "seima",
    "聖剣": "seiken",
    "月空": "gekkou",
    "機兵": "kihei",
    "自爆": "jibaku",
    "金船": "kinsen",
    "不沈": "fuchin",
    "魔女": "majo",
    "豚兵": "butahei",
    "紅豚": "kurenai_buta",
    "厩舎": "stable",
    "黒男": "kuroo",
    "修造": "shuuzou",
    "炎精": "ensei",
    "爆男": "bakuo",
    "爆魔": "bakuma",
    "爆弾": "bakudan",
    "AI": "ai_unit",
    "天網": "tenmou",
    "安西": "anzai",
    "開司": "kaiji",
    "賭壊": "tokai",
    "沼台": "numadai",
    "ごん": "gon",
    "ボ": "bo",
    "石見": "iwami",
    "城塞": "jousai",
    "堅城": "kenjou",
    "鉄甲": "tekkou",
    "魔化": "maka",
    "教祖": "kyouso",
    "信者": "shinja",
    "狂信": "kyoushin",
    "火無": "hinashi",
    "残火": "zanka",
    "善逸": "zenitsu",
    "霹靂": "hekireki",
    "火雷": "honozuchi",
    "審判": "shinpan",
    "汚忍": "onin",
    "空蝉": "utsusemi",
    "桐生": "kiryuu",
    "兎庭": "univa",
    "紳士": "shinshi",
    "廃人": "haijin",
    "漁師": "ryoushi",
    "海": "umi",
    "兎女": "usagime",
    "瀬込": "sekomu",
    "堀江": "horie",
    "生扉": "livedoor",
    "籠球": "roukyuu",
    "野菜": "yasai",
    "強歩": "kyoufu",
    "黒歩": "kurofu",
    "黒将": "kuroshou",
    "黒竜": "kokuryuu",
    "黒騎": "kuroki",
    "悪魔": "akuma",
    "白歩": "shirofu",
    "白将": "shiroshou",
    "神盾": "shintate",
    "白竜": "hakuryuu",
    "聖騎": "seiki",
    "天使": "tenshi",
    "福音": "fukuin",
    # ゴールド主力・派生
    "真銀": "shingin",
    "女王": "jouou",
    "女帝": "jotei",
    "海豹": "azarashi",
    "全力": "zenryoku",
    "十三": "juusan",
    "刺客": "shikaku",
    "全能": "zennou",
    "増殖": "zoushoku",
    "腐敗": "fuhai",
    "貴腐": "kifu",
    "呪怨": "curse",
    "隠輝": "inki",
    "乙変": "oppen",
    "機龍": "kiryuu_dragon",
    "洗脳": "sennou",
    "墨子": "bokushi",
    "盾兵": "tatehei",
    "重盾": "juujun",
    "異論": "iron",
    "師匠": "shishou",
    "藤井": "fujii",
    "歩": "true_pawn",
    "と": "true_tokin",
    "香": "true_lance",
    "桂": "true_knight",
    "銀": "true_silver",
    "金": "true_gold",
    "角": "true_bishop",
    "龍馬": "true_horse",
    "飛": "true_rook",
    "龍王": "true_dragon",
    "凶真": "kyouma",
    "王騎": "ouki",
    "鬼歩": "onifu",
    "童信": "doushin",
    "飛信": "hishin",
    "李信": "rishin",
    "確変": "kakuhen",
    "大谷": "ootani",
    "前澤": "maezawa",
    "現金": "genkin",
    "巨砲": "cannon",
    "夜神": "yagami",
    # 敵専用ゴールド・専用色
    "女傑": "joketsu",
    "毒龍": "dokuryuu",
    "毒沼": "dokunuma",
    "龍頭": "ryuutou",
    "終戦": "shuusen",
    "魔王": "maou",
    "魔性": "mashou",
    "聖帝": "seitei",
    "帯子": "obiko",
    "聖女": "seijo",
    "聖杯": "seihai",
    "魔獣": "majuu",
    "邪龍": "jaryuu",
    "聖獣": "seijuu",
    "聖龍": "seiryuu",
    "障壁": "shouheki",
    "邪神": "jashin",
    "聖神": "seishin",
    "使徒": "shito",
    # シークレットレア
    "一撃": "ichigeki",
    "輝星": "kisei_star",
    "五条": "gojou",
    "葬送": "sousou",
    "花畑": "hanabatake",
    "勇次": "yuuji",
    "希望": "kibou",
    "神獣": "shinjuu",
    "神龍": "shinryuu",
    "終末": "shuumatsu",
}

# ShogiModPack 標準 10 駒 ID マッピング
MOD_STANDARD_PIECE_IDS: dict[str, str] = {
    "王城": "king",
    "歩兵": "pawn",
    "香車": "lance",
    "桂馬": "knight",
    "銀将": "silver",
    "金将": "gold",
    "角行": "bishop",
    "飛車": "rook",
    "竜王": "dragon",
    "竜馬": "horse",
}

# レアリティ → UI 枠色マッピング（special_color のメタ保持用）
SPECIAL_COLOR_KEYS: dict[str, str] = {
    "専用色(橙)": "orange",
    "専用色(白)": "white",
    "専用色(紅白)": "red_white",
    "専用色(紺)": "navy",
    "専用色(茶)": "brown",
    "専用色(赫)": "crimson",
    "専用色(黒)": "black",
}

# 正規耐性タグ（docs/04_ABILITY_ENGINE_SPEC.md 準拠）
FULL_WIDTH_DIGITS = str.maketrans("０１２３４５６７８９", "0123456789")


def normalize_digits(text: str) -> str:
    return text.translate(FULL_WIDTH_DIGITS)


def make_slug(name: str, namespace: str, used: set[str]) -> str:
    if namespace == "official" and name in OFFICIAL_SLUGS:
        base = OFFICIAL_SLUGS[name]
    else:
        ascii_only = re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")
        if ascii_only and len(ascii_only) >= 2 and re.fullmatch(r"[a-z0-9_]+", ascii_only):
            base = ascii_only
        else:
            cp_part = "_".join(f"{ord(ch):04x}" for ch in name[:8])
            base = f"u_{cp_part}"
    slug = base
    counter = 2
    while slug in used:
        slug = f"{base}_{counter}"
        counter += 1
    used.add(slug)
    return slug


def parse_int_or_inf(raw: str) -> tuple[int, bool]:
    s = normalize_digits(raw).strip()
    if "∞" in s or "無限" in s:
        return 0, True
    m = re.search(r"-?\d+", s)
    if m:
        return int(m.group(0)), False
    return 0, False


def map_rarity(raw: str) -> str:
    s = raw.strip()
    if "シークレット" in s or s in ("虹", "秘"):
        return "secret"
    if "専用色" in s or s in ("特殊", "赤", "赫", "白", "黒", "紅白"):
        return "special_color"
    if "ゴールド" in s or s == "金":
        return "gold"
    if "シルバー" in s or s == "銀":
        return "silver"
    return "common"


def map_tier_and_acquisition(section: str, acq_raw: str) -> tuple[str, str]:
    s = section.strip()
    a = acq_raw.strip()

    if "システム" in s:
        tier = "system"
    elif "上級" in s:
        tier = "advanced"
    elif "敵専用" in s:
        tier = "enemy_only"
    elif a == "派生":
        tier = "derived"
    else:
        tier = "normal"

    if a == "不可":
        acquisition = "unobtainable"
    elif a == "可":
        acquisition = "pickable"
    elif a == "成り":
        acquisition = "promoted"
    elif a == "派生":
        acquisition = "derived"
    elif a == "敵専用":
        acquisition = "enemy_only"
    elif a == "HARD・裏":
        acquisition = "pickable"
        tier = "advanced"
    elif a == "特殊":
        acquisition = "special"
    else:
        acquisition = "pickable"

    return tier, acquisition


def extract_resistances(res_raw: str, header_stats: str = "", description: str = "") -> list[str]:
    flags: list[str] = []

    def add(tag: str) -> None:
        if tag not in flags:
            flags.append(tag)

    combined = normalize_jp_text(f"{res_raw} {header_stats}")
    desc = normalize_jp_text(description)
    if "完全無敵" in combined:
        add("damageImmune")
        add("effectImmune")
    if "ダメージ無効" in combined:
        add("damageImmune")
    if "破壊無効" in combined:
        add("destroyImmune")
    if "変化無効" in combined:
        add("transformImmune")
    if "効果無効" in combined or "能力無効" in combined:
        add("effectImmune")
    if "防御無視無効" in combined or "防御無視を無効" in combined:
        add("ignoreDefenseImmune")
    if "回避無効" in combined:
        add("ignoreEvasion")
    if "死亡時効果無効" in combined:
        add("suppressOnDeath")
    if "成らせ無効" in combined:
        add("promoteImmune")
    if "食いしばり" in combined or "食い縛り" in combined:
        add("guts")
    if "攻撃回避" in combined or ("回避" in combined and "回避無効" not in combined):
        add("evasion")
    if "AI誤認" in combined or "ＡＩ誤認" in combined:
        add("aiMisread")
    if "AI隠蔽" in combined or "ＡＩ隠蔽" in combined:
        add("aiHidden")
    if "手動攻撃不可" in combined:
        add("manualAttackBlocked")
    if "自動駒ヘイト" in combined:
        add("autoMoveHate")
    if "防御無視" in combined and "防御無視無効" not in combined and "防御無視を無効" not in combined:
        add("ignoreDefense")
    if "耐性無効" in combined or "一撃破壊" in combined:
        add("ignoreDefAndRes")

    # 説明文由来の補足耐性（半角句読点正規化済み）
    if re.search(
        r"(?:他の|ほかの|他|他のコマの)(?:駒|コマ)?の?(?:能力|効果)を受け(?:ない|ず)|"
        r"(?:あらゆる|いかなる|すべての|全ての|相手側からの)(?:効果|能力)(?:を|は)(?:無効|受けない)|"
        r"能力の影響を受けない",
        desc,
    ):
        add("effectImmune")
    if re.search(
        r"(?:攻撃によって)?受けるダメージを0に|"
        r"ダメージを受けない|攻撃では倒せない|ダメージを無効|"
        r"体力0になっても破壊され",
        desc,
    ):
        add("damageImmune")
    if re.search(
        r"(?:能力|効果)?によって?破壊されない|"
        r"(?:^|[。、\s])破壊されない|"
        r"破壊(?:効果)?(?:を|は)無効",
        desc,
    ):
        add("destroyImmune")
    if re.search(
        r"変化(?:され|し)ない|変化(?:効果)?(?:を|は)無効|"
        r"変化させる効果.{0,12}受けない|あらゆる変化を受けない|"
        r"他の駒の能力によって変化し",
        desc,
    ):
        add("transformImmune")
    if re.search(r"敵[AＡ][IＩ]の攻撃対象になら|敵から狙われな|ターゲットに指定されな", desc):
        add("aiHidden")
    if re.search(r"最優先で(?:狙|攻撃)|隠輝と同じ", desc):
        add("autoMoveHate")
    if re.search(r"歩兵と勘違い|誤認させる", desc):
        add("aiMisread")
    if "手動操作による攻撃対象に選べ" in desc:
        add("manualAttackBlocked")
    if re.search(r"防御力?、耐性を無視して一撃|一撃と同じタイプの攻撃力", desc):
        add("ignoreDefAndRes")
    if re.search(r"死亡時(?:の|に)?効果.{0,8}(?:無効|発動できない|発動出来ない|発動させない)|破壊時効果も発動しない", desc):
        add("suppressOnDeath")
    if re.search(r"回避(?:を)?無視|回避無効|必中", desc):
        add("ignoreEvasion")
    elif re.search(r"空蝉と同じ|攻撃を回避", desc):
        add("evasion")
    if re.search(r"防御無視(?:を)?無効", desc):
        add("ignoreDefenseImmune")
    elif re.search(r"防御(?:力)?を?無視", desc):
        add("ignoreDefense")
    if re.search(r"食いしばり|食い縛り|(?:HP|体力)(?:を|が)1(?:残して|で)耐え", desc):
        add("guts")

    return flags


def extract_abilities(name: str, description: str, res_raw: str, piece_id: str | None = None) -> list[dict[str, Any]]:
    slug = piece_id.split(":")[-1] if piece_id else OFFICIAL_SLUGS.get(name, "")
    if slug in OFFICIAL_ABILITIES_MAP:
        return json.loads(json.dumps(OFFICIAL_ABILITIES_MAP[slug]))
    abilities: list[dict[str, Any]] = []
    if "BGM変更" in res_raw or "ＢＧＭ変更" in res_raw or "曲変更" in res_raw:
        track = "bgm_override_shining_star"
        if name == "星鞠":
            track = "bgm_override_hoshi_mari"
        elif name == "希望":
            track = "bgm_override_hope"
        abilities.append({
            "trigger": "onBattleStart",
            "kind": "bgmOverride",
            "targetRule": "self",
            "value": 0,
            "params": {"trackId": track},
        })
    return abilities


class WikiTableParser(HTMLParser):
    """atwiki HTML の #wikibody 内テーブルと見出しを抽出する."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.in_wikibody = False
        self.depth = 0
        self.skip_depth = 0
        self.in_h = False
        self.cur_h: list[str] = []
        self.last_h2 = ""
        self.last_h3 = ""
        self.tables: list[tuple[str, str, list[list[tuple[str, str]]]]] = []
        self.in_table = False
        self.cur_table: list[list[tuple[str, str]]] = []
        self.cur_row: list[tuple[str, str]] | None = None
        self.cur_cell: list[str] | None = None
        self.cur_style = ""

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        d = {k: (v or "") for k, v in attrs}
        if not self.in_wikibody:
            if d.get("id") == "wikibody":
                self.in_wikibody = True
                self.depth = 1
            return
        if tag in ("script", "style", "noscript", "svg", "iframe"):
            self.skip_depth += 1
            return
        if self.skip_depth > 0:
            return
        self.depth += 1

        if tag in ("h2", "h3", "h4"):
            self.in_h = True
            self.cur_h = []
        elif tag == "table":
            self.in_table = True
            self.cur_table = []
        elif self.in_table and tag == "tr":
            self.cur_row = []
        elif self.in_table and self.cur_row is not None and tag in ("td", "th"):
            self.cur_cell = []
            self.cur_style = d.get("style", "")
        elif tag == "br" and self.cur_cell is not None:
            self.cur_cell.append(" ")

    def handle_endtag(self, tag: str) -> None:
        if not self.in_wikibody:
            return
        if self.skip_depth > 0:
            if tag in ("script", "style", "noscript", "svg", "iframe"):
                self.skip_depth -= 1
            return
        if tag in ("h2", "h3", "h4") and self.in_h:
            heading = re.sub(r"\s+", " ", "".join(self.cur_h)).strip()
            if tag == "h2":
                self.last_h2 = heading
                self.last_h3 = ""
            else:
                self.last_h3 = heading
            self.in_h = False
        elif tag in ("td", "th") and self.cur_cell is not None and self.cur_row is not None:
            text = re.sub(r"\s+", " ", "".join(self.cur_cell)).strip()
            self.cur_row.append((text, self.cur_style))
            self.cur_cell = None
            self.cur_style = ""
        elif tag == "tr" and self.cur_row is not None:
            self.cur_table.append(self.cur_row)
            self.cur_row = None
        elif tag == "table" and self.in_table:
            self.tables.append((self.last_h2, self.last_h3, self.cur_table))
            self.in_table = False

        self.depth -= 1
        if self.depth <= 0:
            self.in_wikibody = False

    def handle_data(self, data: str) -> None:
        if not self.in_wikibody or self.skip_depth > 0:
            return
        if self.in_h:
            self.cur_h.append(data)
        if self.cur_cell is not None:
            self.cur_cell.append(data)


def parse_movement_grid(table: list[list[tuple[str, str]]]) -> dict[str, Any]:
    """詳細カードの移動グリッドから stepMoves / slideDirections / effectRange を抽出する."""
    grid_rows = table[1:-1]
    # 行ごとの最大列数のうち「説明セル(テキストあり)」を除いたセルを移動グリッドとして扱う
    center: tuple[int, int] | None = None
    cells: list[tuple[int, int, str]] = []

    for ry, row in enumerate(grid_rows):
        for cx, (txt, style) in enumerate(row):
            m = re.search(r"background-color\s*:\s*([^;]+)", style, re.I)
            if not m:
                continue
            color = m.group(1).strip().lower()
            if color == "red":
                center = (cx, ry)
            else:
                cells.append((cx, ry, color))

    if center is None:
        return {
            "stepMoves": [],
            "slideDirections": [],
            "effectRange": [],
        }

    cx0, cy0 = center
    step_moves: list[dict[str, int]] = []
    slide_dirs: list[dict[str, int]] = []
    effect_range: list[dict[str, int]] = []
    seen_step: set[tuple[int, int]] = set()
    seen_slide: set[tuple[int, int]] = set()
    seen_effect: set[tuple[int, int]] = set()

    for cx, cy, color in cells:
        dx = cx - cx0
        dy = cy - cy0
        if dx == 0 and dy == 0:
            continue
        if color in ("#ffd440", "#ffd400"):
            if (dx, dy) not in seen_step:
                seen_step.add((dx, dy))
                step_moves.append({"dx": dx, "dy": dy})
        elif color == "#ff00fd":
            g = gcd(abs(dx), abs(dy))
            ux, uy = dx // g, dy // g
            if (ux, uy) not in seen_slide:
                seen_slide.add((ux, uy))
                slide_dirs.append({"dx": ux, "dy": uy})
        elif color == "#00ffff":
            if (dx, dy) not in seen_effect:
                seen_effect.add((dx, dy))
                effect_range.append({"dx": dx, "dy": dy})

    return {
        "stepMoves": step_moves,
        "slideDirections": slide_dirs,
        "effectRange": effect_range,
    }


def extract_detail_cards(html_path: Path) -> dict[str, dict[str, Any]]:
    """詳細カードを読み込み、版優先度 (アプリ版 > 無印 > Unityroom版) で辞書を返す."""
    parser = WikiTableParser()
    parser.feed(html_path.read_text(encoding="utf-8", errors="replace"))

    best: dict[str, tuple[int, dict[str, Any]]] = {}
    for _, _, table in parser.tables:
        if len(table) < 7 or len(table[0]) != 2 or "レアリティー" not in table[0][1][0]:
            continue
        raw_name = table[0][0][0].strip()
        if raw_name in ("例駒(媒体名+版)", "王将(本将棋版)"):
            continue
        # 版優先度
        if "アプリ" in raw_name:
            priority = 3
        elif "Unityroom" in raw_name or "ブラウザ" in raw_name or "旧" in raw_name:
            priority = 1
        else:
            priority = 2
        base_name = re.sub(r"\(.*?\)|（.*?）", "", raw_name).strip()
        # ステータス欄と説明文
        header_stats = ""
        if len(table) > 1 and len(table[1]) >= 2:
            header_stats = " ".join(c[0] for c in table[1] if c[0])
        description = table[-1][0][0].strip() if table[-1] and table[-1][0] else ""
        grid = parse_movement_grid(table)
        card = {
            "rawName": raw_name,
            "headerStats": header_stats,
            "description": description,
            "stepMoves": grid["stepMoves"],
            "slideDirections": grid["slideDirections"],
            "effectRange": grid["effectRange"],
        }
        prev = best.get(base_name)
        if prev is None or priority > prev[0]:
            best[base_name] = (priority, card)

    return {k: v[1] for k, v in best.items()}


def _enrich_official_piece(entry: dict[str, Any]) -> None:
    pid = entry["id"]
    name = entry["name"]
    if (not entry.get("description") or not entry["description"].strip()) and pid in OFFICIAL_DESCRIPTIONS_BACKFILL:
        entry["description"] = OFFICIAL_DESCRIPTIONS_BACKFILL[pid]
    description = entry.get("description", "")

    step_moves = entry.get("stepMoves") or []
    slide_dirs = entry.get("slideDirections") or []
    can_move_anywhere = (
        bool(entry.get("canMoveAnywhere"))
        or ("どこにでも移動できる" in description)
        or ("どこでも移動" in description)
    )
    if name == "王城":
        step_moves = []
        slide_dirs = []
        can_move_anywhere = False
        is_static = True
    else:
        is_static = not step_moves and not slide_dirs and not can_move_anywhere

    entry["stepMoves"] = step_moves
    entry["slideDirections"] = slide_dirs
    entry["canMoveAnywhere"] = can_move_anywhere
    entry["isStatic"] = is_static

    if not entry.get("effectRange") and pid in OFFICIAL_EFFECT_RANGES:
        entry["effectRange"] = json.loads(json.dumps(OFFICIAL_EFFECT_RANGES[pid]))

    resistances = list(entry.get("resistances") or [])
    for tag in OFFICIAL_RESISTANCE_ADDITIONS.get(pid, []):
        if tag not in resistances:
            resistances.append(tag)
    entry["resistances"] = resistances

    abilities = extract_abilities(name, description, " ".join(resistances), piece_id=pid)
    entry["abilities"] = abilities
    bgm_override = next((a["params"].get("trackId") for a in abilities if a["kind"] == "bgmOverride"), None)
    if bgm_override in LEGACY_BGM_MAP:
        bgm_override = LEGACY_BGM_MAP[bgm_override]
    entry["bgmOverride"] = bgm_override
    if name in ("一撃", "葬送", "五条"):
        entry["vfxProfile"] = "beam_cyan_white"


def build_official_pieces() -> tuple[list[dict[str, Any]], dict[str, str], list[dict[str, Any]]]:
    html_matches = list(HTML_DIR.glob("全駒データ*.html")) if HTML_DIR.exists() else []
    secret_matches = list(HTML_DIR.glob("シークレットレア*.html")) if HTML_DIR.exists() else []

    if not html_matches or not secret_matches:
        baseline_path = OUT_DIR / "official_pieces.json"
        if not baseline_path.exists():
            return [], {}, [{"source": "official_pieces", "name": "", "reason": "missing_html_and_baseline"}]
        raw_entries = json.loads(baseline_path.read_text(encoding="utf-8"))["pieces"]
        name_to_id = {}
        for e in raw_entries:
            if e["name"] not in name_to_id:
                name_to_id[e["name"]] = e["id"]
            _enrich_official_piece(e)
        return raw_entries, name_to_id, []

    all_pieces_html = html_matches[0]
    secret_html = secret_matches[0]

    # 詳細カード統合（シークレット専用HTMLも反映、アプリ版最優先）
    detail_cards = extract_detail_cards(all_pieces_html)
    secret_cards = extract_detail_cards(secret_html)
    for k, v in secret_cards.items():
        if k not in detail_cards or "アプリ" in v["rawName"]:
            detail_cards[k] = v

    parser = WikiTableParser()
    parser.feed(all_pieces_html.read_text(encoding="utf-8", errors="replace"))

    used_slugs: set[str] = set()
    name_to_id: dict[str, str] = {}
    raw_entries: list[dict[str, Any]] = []
    warnings: list[dict[str, Any]] = []

    for h2, h3, table in parser.tables:
        if not table or not table[0] or table[0][0][0] != "名称":
            continue
        section = h3 or h2
        for row_cells in table[1:]:
            row = [c[0] for c in row_cells]
            if len(row) < 6 or not row[0]:
                continue
            name = row[0].strip()
            rar_raw = row[1] if len(row) > 1 else "コモン"
            acq_raw = row[2] if len(row) > 2 else "可"
            atk_raw = row[3] if len(row) > 3 else "0"
            def_raw = row[4] if len(row) > 4 else "0"
            hp_raw = row[5] if len(row) > 5 else "1"
            promo_raw = row[6].strip() if len(row) > 6 else ""
            res_raw = row[7].strip() if len(row) > 7 else ""
            notes = row[8].strip() if len(row) > 8 else ""
            origin = row[9].strip() if len(row) > 9 else ""

            if len(row) <= 8 and promo_raw in ("効果無効", "完全無敵", "食いしばり", "ダメージ無効", "破壊無効", "変化無効"):
                res_raw = promo_raw
                promo_raw = ""

            slug = make_slug(name, "official", used_slugs)
            piece_id = f"official:piece:{slug}"
            name_to_id[name] = piece_id

            atk, atk_inf = parse_int_or_inf(atk_raw)
            dfn, def_inf = parse_int_or_inf(def_raw)
            hp, hp_inf = parse_int_or_inf(hp_raw)

            tier, acquisition = map_tier_and_acquisition(section, acq_raw)
            rarity = map_rarity(rar_raw)
            app_exclusive = ("アプリ限定" in notes) or ("アプリ版限定" in notes) or (
                "アプリ" in (detail_cards.get(name, {}).get("rawName", ""))
            )

            card = detail_cards.get(name)
            if card is None:
                warnings.append({"source": "official_pieces", "name": name, "reason": "missing_detail_card"})
                description = notes
                header_stats = ""
                step_moves: list[dict[str, int]] = []
                slide_dirs: list[dict[str, int]] = []
                effect_range: list[dict[str, int]] = []
            else:
                description = card["description"]
                header_stats = card["headerStats"]
                step_moves = card["stepMoves"]
                slide_dirs = card["slideDirections"]
                effect_range = card["effectRange"]

            resistances = extract_resistances(res_raw, header_stats, description)
            entry: dict[str, Any] = {
                "id": piece_id,
                "modPieceId": MOD_STANDARD_PIECE_IDS.get(name, slug),
                "name": name,
                "source": "official",
                "rarity": rarity,
                "specialColor": SPECIAL_COLOR_KEYS.get(rar_raw),
                "tier": tier,
                "acquisition": acquisition,
                "supportTier": "A",
                "appExclusive": app_exclusive,
                "stats": {
                    "atk": atk,
                    "def": dfn,
                    "hp": hp,
                    "atkIsInfinity": atk_inf,
                    "defIsInfinity": def_inf,
                    "hpIsInfinity": hp_inf,
                },
                "isKing": name == "王城",
                "isStatic": False,
                "canMoveAnywhere": False,
                "stepMoves": step_moves,
                "slideDirections": slide_dirs,
                "effectRange": effect_range,
                "promotesToRaw": promo_raw,
                "promoteCausesDeath": promo_raw == "(死亡)",
                "resistances": resistances,
                "abilities": [],
                "movementPattern": f"{slug}_custom",
                "vfxProfile": None,
                "bgmOverride": None,
                "description": description,
                "notes": notes if notes else None,
                "origin": origin if origin else None,
            }
            _enrich_official_piece(entry)
            raw_entries.append(entry)

    # 成り参照 & 多段成りチェーン構築
    by_id: dict[str, dict[str, Any]] = {e["id"]: e for e in raw_entries}
    for e in raw_entries:
        p_raw = e.pop("promotesToRaw")
        if not p_raw or p_raw == "(死亡)":
            e["promotesTo"] = None
        else:
            target_id = name_to_id.get(p_raw)
            if target_id is None:
                warnings.append({"source": "official_pieces", "name": e["name"], "reason": f"unknown_promo:{p_raw}"})
            e["promotesTo"] = target_id

    for e in raw_entries:
        chain: list[str] = []
        visited = {e["id"]}
        cur = e["promotesTo"]
        while cur and cur not in visited:
            chain.append(cur)
            visited.add(cur)
            nxt_entry = by_id.get(cur)
            cur = nxt_entry["promotesTo"] if nxt_entry else None
        e["promotionChain"] = chain

    return raw_entries, name_to_id, warnings


def parse_pick_index(label: str) -> str | None:
    s = normalize_digits(label.replace("／＼", "").replace("＼／", "").strip())
    if s == "最初":
        return "0"
    if s == "希望":
        return "hope"
    if s == "王城":
        return "king"
    if s == "歩兵":
        return "pawn"
    m = re.fullmatch(r"(\d+)引", s)
    if m:
        return m.group(1)
    return None


def stage_theme_and_bgm(level: int) -> tuple[str, str]:
    bgm = stage_bgm_for_level(level)
    if level <= 3:
        return "pink_magenta", bgm
    if level <= 5:
        return "purple_lavender", bgm
    if level <= 10:
        return "blue_violet", bgm
    if level <= 13:
        return "deep_indigo", bgm
    if level <= 16:
        return "crimson_sakura", bgm
    return "endgame_white_sakura", bgm


def unityroom_level_for(app_level: int) -> int | None:
    if 1 <= app_level <= 13:
        return app_level
    if app_level in (14, 15):
        return None
    if app_level == 16:
        return 14
    if app_level == 17:
        return 15
    return None


STAGE_TURN_EVENTS: dict[int, list[dict[str, Any]]] = {
    8: [
        {"turn": 33, "eventId": "umaya_kyuusei", "description": "馬屋が「救世」を生成（敵側なら確定敗北、自軍なら確定勝利）"},
    ],
    11: [
        {"turn": 7, "eventId": "oppen_doom", "description": "乙変の最終兵器発動（7ターン以内に撃破または無敵で耐える）"},
    ],
    14: [
        {"turn": 3, "eventId": "maou_destroy_one", "description": "魔王が3ターン毎に自陣内のプレイヤー駒を破壊"},
        {"turn": 10, "eventId": "maou_destroy_all", "description": "魔王が自陣内のプレイヤー駒を全て破壊"},
    ],
    15: [
        {"turn": 20, "eventId": "obiko_and_seihai", "description": "味方「帯子」出現＆聖杯が敵王城HPを+20"},
    ],
    17: [
        {"turn": 2, "eventId": "end_spawn_t2", "description": "強歩を五・六段目の空きマス全てに生成。味方の審判を破壊"},
        {"turn": 3, "eventId": "end_spawn_t3", "description": "暴馬（六段目空き全て）・角行（1二〜1四/9二〜9四空き全て）・女傑×3を生成"},
        {"turn": 4, "eventId": "end_spawn_t4", "description": "腐敗×3を生成。味方の瀬込を破壊"},
        {"turn": 5, "eventId": "end_spawn_t5", "description": "張飛・張角・呪怨・錬金・毒龍を各1体生成"},
        {"turn": 6, "eventId": "end_spawn_t6", "description": "主盾・空蝉・真銀・聖剣・邪剣を各1体生成。敵の強歩を破壊"},
        {"turn": 7, "eventId": "end_spawn_t7", "description": "桐生・審判を各1体生成。敵の金将（成り）を破壊"},
        {"turn": 8, "eventId": "end_spawn_t8", "description": "機龍・金船・海豹を各1体生成"},
        {"turn": 9, "eventId": "end_spawn_t9", "description": "女帝×2を生成"},
        {"turn": 10, "eventId": "end_spawn_t10", "description": "魔獣・聖獣・邪神・聖神・邪龍・聖龍を各1体生成＋神々位置とランダム2体に99ダメージ"},
        {"turn": 11, "eventId": "end_spawn_t11", "description": "神獣×1を生成"},
        {"turn": 13, "eventId": "end_spawn_t13", "description": "神龍×1を生成"},
        {"turn": 15, "eventId": "end_spawn_t15", "description": "聖神・邪神が聖龍・邪龍を生成"},
        {"turn": 20, "eventId": "kibou_awaken", "description": "希望発動→全味方破壊・自軍王城HP+99回復(100)・一撃/五条/葬送/勇次を召喚"},
    ],
}

STAGE_HIDDEN_RULES: dict[int, list[str]] = {
    2: ["クリア後ドラフトはシルバーレア3枚確定"],
    8: ["初のDEF1敵登場", "馬屋の33ターン目救世生成"],
    9: ["龍頭は開始時生成扱い", "クリア後ドラフトはゴールドレア3枚確定（表ノーマル）"],
    11: ["乙変の7ターン制限"],
    13: ["12ターン経過後に使徒が登場する記述あり（要検証）"],
    14: ["邪剣/逝魔は邪徒・使徒を除く敵ダメージ・破壊・寝返り耐性（逝魔は魔王以外の破壊は受ける）"],
    15: ["聖剣/月空は聖徒・使徒・聖帝を除く敵ダメージ耐性", "聖杯破壊で自軍王城HP+5", "聖龍は王城攻撃不可・本将棋駒（歩除く）で即死"],
    17: ["終末撃破後も残存する全ての敵駒を破壊するまで継続"],
}


def build_official_stages(name_to_id: dict[str, str]) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    stage_matches = list(HTML_DIR.glob("ステージ攻略*.html")) if HTML_DIR.exists() else []
    hidden_matches = list(HTML_DIR.glob("裏ボス攻略*.html")) if HTML_DIR.exists() else []
    if not stage_matches or not hidden_matches:
        baseline_path = OUT_DIR / "official_stages.json"
        if not baseline_path.exists():
            return [], [{"source": "official_stages", "name": "", "reason": "missing_html_and_baseline"}]
        stages = json.loads(baseline_path.read_text(encoding="utf-8"))["stages"]
        for st in stages:
            bg_theme, bgm_id = stage_theme_and_bgm(int(st["level"]))
            st["backgroundTheme"] = bg_theme
            st["bgmTrackId"] = bgm_id
        return stages, []

    stage_html = stage_matches[0]
    hidden_html = hidden_matches[0]

    p = WikiTableParser()
    p.feed(stage_html.read_text(encoding="utf-8", errors="replace"))

    stage_tables: dict[int, tuple[str, list[list[tuple[str, str]]]]] = {}
    for h2, h3, table in p.tables:
        m = re.match(r"レベル(\d+)\s*[（(](.+?)(?:ステージ)?[)）]", h3)
        if not m:
            continue
        lvl = int(m.group(1))
        if lvl in stage_tables:
            continue
        if len(table) in (5, 7, 9) and table[0] and len(table[0]) == len(table):
            stage_tables[lvl] = (m.group(2).strip(), table)

    # Lv17 終末
    p2 = WikiTableParser()
    p2.feed(hidden_html.read_text(encoding="utf-8", errors="replace"))
    for h2, h3, table in p2.tables:
        if len(table) == 9 and table[0] and len(table[0]) == 9:
            stage_tables[17] = ("終末", table)
            break

    # 9筋完成時の標準スロット (Lv1..15 クリア後の自動配置スロット算出用)
    standard_pick_slots: dict[int, dict[str, Any]] = {
        0: {"row": "back", "x": 0, "pickIndex": 0},
        1: {"row": "back", "x": 8, "pickIndex": 1},
        2: {"row": "back", "x": 1, "pickIndex": 2},
        3: {"row": "back", "x": 7, "pickIndex": 3},
        4: {"row": "back", "x": 2, "pickIndex": 4},
        5: {"row": "back", "x": 6, "pickIndex": 5},
        6: {"row": "front", "x": 0, "pickIndex": 6},
        7: {"row": "front", "x": 8, "pickIndex": 7},
        8: {"row": "front", "x": 1, "pickIndex": 8},
        9: {"row": "front", "x": 7, "pickIndex": 9},
        10: {"row": "front", "x": 2, "pickIndex": 10},
        11: {"row": "front", "x": 6, "pickIndex": 11},
        12: {"row": "back", "x": 3, "pickIndex": 12},
        13: {"row": "back", "x": 5, "pickIndex": 13},
        14: {"row": "front", "x": 3, "pickIndex": 14},
        15: {"row": "front", "x": 5, "pickIndex": 15},
    }

    stages: list[dict[str, Any]] = []
    warnings: list[dict[str, Any]] = []

    for lvl in range(1, 18):
        if lvl not in stage_tables:
            warnings.append({"source": "official_stages", "name": f"Lv{lvl}", "reason": "missing_stage_table"})
            continue
        stage_name, table = stage_tables[lvl]
        size = len(table)
        enemy_placements: list[dict[str, Any]] = []
        player_slots: list[dict[str, Any]] = []
        pawn_row_y = size - 2 if size <= 7 else size - 3
        king_pos = {"x": size // 2, "y": size - 1}

        for y, row in enumerate(table):
            for x, (raw_cell, _) in enumerate(row):
                cell = re.sub(r"\s+", "", raw_cell)
                if not cell:
                    continue
                if "＼／" in cell:
                    p_name = cell.replace("＼／", "")
                    pid = name_to_id.get(p_name)
                    if pid is None:
                        warnings.append({"source": "official_stages", "name": f"Lv{lvl}", "reason": f"unknown_enemy:{p_name}"})
                        continue
                    enemy_placements.append({"pieceId": pid, "x": x, "y": y})
                elif "／＼" in cell:
                    slot_key = parse_pick_index(cell)
                    if slot_key == "pawn":
                        pawn_row_y = y
                    elif slot_key == "king":
                        king_pos = {"x": x, "y": y}
                    elif slot_key == "hope":
                        player_slots.append({"slotKey": "hope", "pickIndex": None, "x": x, "y": y, "row": "front"})
                    elif slot_key is not None:
                        player_slots.append({
                            "slotKey": f"pick{slot_key}",
                            "pickIndex": int(slot_key),
                            "x": x,
                            "y": y,
                            "row": "back" if y == size - 1 else "front",
                        })

        bg_theme, bgm_id = stage_theme_and_bgm(lvl)
        guaranteed: str | None = None
        if lvl == 2:
            guaranteed = "silver"
        elif lvl == 9:
            guaranteed = "gold"

        draft_slot_after: dict[str, Any] | None = None
        if 1 <= lvl <= 15:
            next_tbl = stage_tables.get(lvl + 1)
            target_x = standard_pick_slots[lvl]["x"]
            target_row = standard_pick_slots[lvl]["row"]
            if next_tbl:
                nt = next_tbl[1]
                ns = len(nt)
                for ny, nr in enumerate(nt):
                    for nx, (nc, _) in enumerate(nr):
                        nc_clean = re.sub(r"\s+", "", nc)
                        if "／＼" in nc_clean and parse_pick_index(nc_clean) == str(lvl):
                            target_x = nx
                            target_row = "back" if ny == ns - 1 else "front"
            draft_slot_after = {"row": target_row, "x": target_x, "pickIndex": lvl}

        stages.append({
            "id": f"official:stage:{lvl:02d}",
            "level": lvl,
            "unityroomLevel": unityroom_level_for(lvl),
            "name": stage_name,
            "pack": "official",
            "boardWidth": size,
            "boardHeight": size,
            "backgroundTheme": bg_theme,
            "bgmTrackId": bgm_id,
            "requiresBackFlags": lvl == 17,
            "preStageForcedDraft": "official:piece:kibou" if lvl == 17 else None,
            "clearRequiresAllEnemiesDestroyed": lvl == 17,
            "guaranteedDraftRarity": guaranteed,
            "playerDraftSlotAfterClear": draft_slot_after,
            "playerPawnRowY": pawn_row_y,
            "playerKingPos": king_pos,
            "playerSlots": sorted(player_slots, key=lambda s: (s["pickIndex"] is None, s["pickIndex"] or 0)),
            "enemyPlacements": enemy_placements,
            "turnEvents": STAGE_TURN_EVENTS.get(lvl, []),
            "hiddenRules": STAGE_HIDDEN_RULES.get(lvl, []),
        })

    return stages, warnings


def parse_fanmade_stat_tuple(line: str) -> tuple[tuple[int, bool], tuple[int, bool], tuple[int, bool]] | None:
    s = normalize_digits(line)
    m_atk = re.search(r"攻撃\s*[:：]?\s*(∞|\d+(?:\.\d+)?|\?)", s)
    m_def = re.search(r"防御\s*[:：]?\s*(∞|\d+(?:\.\d+)?|\?)", s)
    m_hp = re.search(r"体力\s*[:：]?\s*(∞|\d+(?:\.\d+)?|\?)", s)
    if not (m_atk and m_def and m_hp):
        return None
    vals = []
    for raw in (m_atk.group(1), m_def.group(1), m_hp.group(1)):
        if raw == "∞":
            vals.append((0, True))
        elif raw == "?" or "." in raw:
            return None
        else:
            vals.append((int(raw), False))
    return vals[0], vals[1], vals[2]


def build_fanmade_pieces(
    official_name_to_id: dict[str, str],
) -> tuple[list[dict[str, Any]], dict[str, str], list[dict[str, Any]], dict[str, Any]]:
    """妄想駒大全から全3,162体以上を二段パスで移動・能力コンパイルし、Tier C は skipped へ記録する."""
    if not FANMADE_MD_PATH.exists():
        return [], {}, [{"source": "fanmade_pieces", "name": "", "reason": "source_missing", "line": 0}], {}

    lines = FANMADE_MD_PATH.read_text(encoding="utf-8", errors="replace").splitlines()
    raw_items: list[dict[str, Any]] = []
    name_to_id: dict[str, str] = {}
    skipped: list[dict[str, Any]] = []
    used_slugs: set[str] = set()

    i = 0
    while i < len(lines):
        line = lines[i].strip()
        m_name = re.match(r"^-\s+([^\s:：（）()]{1,12})$", line)
        if not m_name:
            i += 1
            continue
        name = m_name.group(1).strip()
        line_no = i + 1
        stat_line = lines[i + 1].strip() if i + 1 < len(lines) else ""
        desc_line = lines[i + 2].strip() if i + 2 < len(lines) else ""
        if not ("レアリティ" in stat_line or "レアリティー" in stat_line):
            i += 1
            continue

        parsed_stats = parse_fanmade_stat_tuple(stat_line)
        if parsed_stats is None:
            skipped.append({
                "source": "fanmade_pieces",
                "name": name,
                "reason": "status_unknown_or_non_integer",
                "line": line_no,
            })
            i += 2
            continue

        m_rar = re.search(r"レアリティ[ー]?[：:]\s*([^\s/／]+)", stat_line)
        rar_raw = m_rar.group(1) if m_rar else "コモン"
        rarity = map_rarity(rar_raw)

        (atk, atk_inf), (dfn, def_inf), (hp, hp_inf) = parsed_stats
        if any(kw in desc_line for kw in ("盤面外", "外部参照", "アプリを落とす", "他のプレイヤー")):
            skipped.append({
                "source": "fanmade_pieces",
                "name": name,
                "reason": "unsupported_special_mechanic",
                "line": line_no,
            })
            i += 3
            continue

        resistances = extract_resistances(stat_line, "", desc_line)
        force_self_destruct_on_start = False
        if not hp_inf and hp <= 0:
            desc_norm = normalize_jp_text(desc_line)
            if re.search(r"攻撃では倒せない|無剣のように|体力0になっても破壊され", desc_norm):
                if "damageImmune" not in resistances:
                    resistances.append("damageImmune")
            if re.search(r"体力(?:0|ゼロ)(?:のため|なので).{0,16}破壊|生まれた途端に死ぬ|登場した瞬間に消える|選ばれた瞬間.{0,12}破壊", desc_norm):
                force_self_destruct_on_start = True
            # 説明文から自前の正の体力を再取得（王城/敵の体力記述は除外）
            m_own_hp = re.search(r"(?<![王城敵相手])(?:この駒の|自身の)?体力(?:は|が|:)\s*([1-9]\d*)", desc_norm)
            if m_own_hp:
                hp = int(m_own_hp.group(1))
            else:
                hp = max(1, hp)

        is_tier_a = len(desc_line) <= 120 and not any(kw in desc_line for kw in ("合体", "合成", "時間停止", "リセット", "セーブ"))
        support_tier = "A" if is_tier_a else "B"

        slug = make_slug(name, "fanmade", used_slugs)
        piece_id = f"fanmade:piece:{slug}"
        if name not in name_to_id:
            name_to_id[name] = piece_id

        raw_items.append({
            "id": piece_id,
            "slug": slug,
            "name": name,
            "line_no": line_no,
            "rarity": rarity,
            "supportTier": support_tier,
            "stats": {
                "atk": atk,
                "def": dfn,
                "hp": hp,
                "atkIsInfinity": atk_inf,
                "defIsInfinity": def_inf,
                "hpIsInfinity": hp_inf,
            },
            "resistances": resistances,
            "desc": desc_line,
            "forceSelfDestructOnStart": force_self_destruct_on_start,
        })
        i += 3

    # 1+1 成り先の派生駒「2」（妄想駒大全 L4573 根拠: 2。ステータスや移動範囲も2に因んでいる。）
    answer_2_id = "fanmade:piece:answer_2"
    name_to_id["2"] = answer_2_id
    answer_2_piece: dict[str, Any] = {
        "id": answer_2_id,
        "modPieceId": "fanmade_answer_2",
        "name": "2",
        "source": "fanmade",
        "rarity": "common",
        "specialColor": None,
        "tier": "derived",
        "acquisition": "promoted",
        "supportTier": "A",
        "appExclusive": False,
        "stats": {
            "atk": 2,
            "def": 2,
            "hp": 2,
            "atkIsInfinity": False,
            "defIsInfinity": False,
            "hpIsInfinity": False,
        },
        "isKing": False,
        "isStatic": False,
        "canMoveAnywhere": False,
        "stepMoves": [
            {"dx": -2, "dy": -2}, {"dx": 0, "dy": -2}, {"dx": 2, "dy": -2},
            {"dx": -2, "dy": 0}, {"dx": 2, "dy": 0},
            {"dx": -2, "dy": 2}, {"dx": 0, "dy": 2}, {"dx": 2, "dy": 2},
        ],
        "slideDirections": [],
        "effectRange": [],
        "promotesTo": None,
        "promotionChain": [],
        "promoteCausesDeath": False,
        "resistances": [],
        "abilities": [],
        "movementPattern": "fanmade_step",
        "vfxProfile": None,
        "bgmOverride": None,
        "description": "1+1の答え。2。ステータスや移動範囲も2に因んでいる。",
        "notes": "妄想駒大全 L4573 派生",
        "origin": None,
    }

    pieces: list[dict[str, Any]] = []
    fallback_count = 0
    for item in raw_items:
        mv = compile_fanmade_movement(item["name"], item["desc"])
        abilities, promotes_to, used_fallback = compile_fanmade_abilities(
            piece_id=item["id"],
            name=item["name"],
            desc=item["desc"],
            stats=item["stats"],
            is_static=mv["isStatic"],
            off_name_to_id=official_name_to_id,
            fan_name_to_id=name_to_id,
            resistances=item["resistances"],
            force_self_destruct_on_start=item["forceSelfDestructOnStart"],
        )
        if used_fallback:
            fallback_count += 1
        bgm_override = next((a["params"].get("trackId") for a in abilities if a["kind"] == "bgmOverride"), None)
        if bgm_override in LEGACY_BGM_MAP:
            bgm_override = LEGACY_BGM_MAP[bgm_override]

        # 妄想駒で「移動不能+自動移動」の場合は isStatic=False 保証
        if mv["isStatic"] and (mv["stepMoves"] or mv["slideDirections"] or mv["canMoveAnywhere"]):
            mv["isStatic"] = False

        pieces.append({
            "id": item["id"],
            "modPieceId": f"fanmade_{item['slug']}",
            "name": item["name"],
            "source": "fanmade",
            "rarity": item["rarity"],
            "specialColor": None,
            "tier": "normal",
            "acquisition": "pickable",
            "supportTier": item["supportTier"],
            "appExclusive": False,
            "stats": item["stats"],
            "isKing": False,
            "isStatic": mv["isStatic"],
            "canMoveAnywhere": mv["canMoveAnywhere"],
            "stepMoves": mv["stepMoves"],
            "slideDirections": mv["slideDirections"],
            "effectRange": mv["effectRange"],
            "promotesTo": promotes_to,
            "promotionChain": [promotes_to] if promotes_to else [],
            "promoteCausesDeath": False,
            "resistances": item["resistances"],
            "abilities": abilities,
            "movementPattern": mv["movementPattern"],
            "vfxProfile": None,
            "bgmOverride": bgm_override,
            "description": item["desc"],
            "notes": f"妄想駒大全 L{item['line_no']}",
            "origin": None,
        })

    pieces.append(answer_2_piece)

    # 多段成りチェーン確定
    by_id = {p["id"]: p for p in pieces}
    for p in pieces:
        chain: list[str] = []
        visited = {p["id"]}
        cur = p.get("promotesTo")
        while cur and cur not in visited and cur in by_id:
            chain.append(cur)
            visited.add(cur)
            cur = by_id[cur].get("promotesTo")
        p["promotionChain"] = chain

    fan_stats = {
        "totalCompiled": len(pieces),
        "withAbilities": sum(1 for p in pieces if p["abilities"]),
        "withStructuredNonFallback": sum(1 for p in pieces if any(a["kind"] != "specialLogPulse" for a in p["abilities"])),
        "withDirectCompiledAbilities": sum(1 for p in pieces if p["abilities"]) - fallback_count,
        "withSemanticFallbackAbilities": fallback_count,
        "withFallbackPulse": sum(1 for p in pieces if p["abilities"] and all(a["kind"] == "specialLogPulse" for a in p["abilities"])),
        "withSpecialLogPulseOnly": sum(1 for p in pieces if p["abilities"] and all(a["kind"] == "specialLogPulse" for a in p["abilities"])),
        "withEmptyAbilities": sum(1 for p in pieces if not p["abilities"]),
        "withSlideDirections": sum(1 for p in pieces if p["slideDirections"]),
        "withCanMoveAnywhere": sum(1 for p in pieces if p["canMoveAnywhere"]),
        "withAutoMove": sum(1 for p in pieces if any(a["kind"] == "autoMove" for a in p["abilities"])),
        "staticCount": sum(1 for p in pieces if p["isStatic"]),
    }
    return pieces, name_to_id, skipped, fan_stats


def build_fanmade_stages(
    official_name_to_id: dict[str, str],
    fanmade_name_to_id: dict[str, str],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """妄想ステージHTML2本から盤面テーブルを抽出し、HTML非存在時は既存JSONのBGMを正規化する."""
    sources = [
        ("妄想ステージチャット2*.html", "fanmade_official_only"),
        ("妄想ステージ一覧（シリーズ）*.html", "fanmade_high_diff"),
    ]
    any_html = HTML_DIR.exists() and any(list(HTML_DIR.glob(pat)) for pat, _ in sources)
    if not any_html:
        baseline_path = OUT_DIR / "fanmade_stages.json"
        if not baseline_path.exists():
            return [], []
        stages = json.loads(baseline_path.read_text(encoding="utf-8"))["stages"]
        for st in stages:
            lvl = int(st.get("level", 1))
            if st.get("bgmTrackId") not in VALID_BGM_SLOTS:
                st["bgmTrackId"] = stage_bgm_for_level(min(max(1, lvl), 16))
        return stages, []

    stages: list[dict[str, Any]] = []
    skipped: list[dict[str, Any]] = []
    used_ids: set[str] = set()

    for pattern, default_pack in sources:
        matches = list(HTML_DIR.glob(pattern))
        if not matches:
            continue
        html_path = matches[0]
        p = WikiTableParser()
        p.feed(html_path.read_text(encoding="utf-8", errors="replace"))

        idx = 0
        for h2, h3, table in p.tables:
            size = len(table)
            if size < 5 or size > 19 or not table[0] or len(table[0]) != size:
                continue
            idx += 1
            enemy_placements: list[dict[str, Any]] = []
            player_slots: list[dict[str, Any]] = []
            pawn_row_y = size - 2 if size <= 7 else size - 3
            king_pos = {"x": size // 2, "y": size - 1}
            unresolved: list[str] = []

            for y, row in enumerate(table):
                for x, (raw_cell, _) in enumerate(row):
                    cell = re.sub(r"\s+", "", raw_cell)
                    if not cell:
                        continue
                    if "／＼" in cell:
                        slot_key = parse_pick_index(cell)
                        if slot_key == "pawn":
                            pawn_row_y = y
                        elif slot_key == "king":
                            king_pos = {"x": x, "y": y}
                        elif slot_key == "hope":
                            player_slots.append({"slotKey": "hope", "pickIndex": None, "x": x, "y": y, "row": "front"})
                        elif slot_key is not None:
                            player_slots.append({
                                "slotKey": f"pick{slot_key}",
                                "pickIndex": int(slot_key),
                                "x": x,
                                "y": y,
                                "row": "back" if y == size - 1 else "front",
                            })
                        continue
                    is_enemy_cell = "＼／" in cell or (y < size - 3)
                    if not is_enemy_cell:
                        slot_key = parse_pick_index(cell)
                        if slot_key == "pawn":
                            pawn_row_y = y
                        elif slot_key == "king":
                            king_pos = {"x": x, "y": y}
                        elif slot_key is not None and slot_key.isdigit():
                            player_slots.append({
                                "slotKey": f"pick{slot_key}",
                                "pickIndex": int(slot_key),
                                "x": x,
                                "y": y,
                                "row": "back" if y == size - 1 else "front",
                            })
                        continue

                    p_name = cell.replace("＼／", "")
                    pid = official_name_to_id.get(p_name) or fanmade_name_to_id.get(p_name)
                    if pid is None:
                        unresolved.append(p_name)
                    else:
                        enemy_placements.append({"pieceId": pid, "x": x, "y": y})

            if unresolved:
                skipped.append({
                    "source": "fanmade_stages",
                    "name": f"{default_pack}:{h3 or h2}:{idx}",
                    "reason": f"unresolved_pieces:{','.join(sorted(set(unresolved))[:5])}",
                    "line": idx,
                })
                continue

            if not enemy_placements:
                continue

            section_text = f"{h2} {h3}"
            pack = default_pack
            if size >= 19 or "確定負け" in section_text:
                pack = "fanmade_challenge"
            elif "アドベンチャー" in section_text:
                pack = "fanmade_adventure"
            elif "高難易度" in section_text:
                pack = "fanmade_high_diff"
            elif all(ep["pieceId"].startswith("official:") for ep in enemy_placements):
                pack = "fanmade_official_only"

            stage_id = f"fanmade:stage:{pack}:{idx:03d}"
            while stage_id in used_ids:
                idx += 1
                stage_id = f"fanmade:stage:{pack}:{idx:03d}"
            used_ids.add(stage_id)

            bg_theme, bgm_id = stage_theme_and_bgm(min(idx, 16))
            has_enemy_king = any(ep["pieceId"] == "official:piece:king_castle" for ep in enemy_placements)

            stages.append({
                "id": stage_id,
                "level": idx,
                "unityroomLevel": None,
                "name": f"{(h3 or h2 or '妄想ステージ').strip()} #{idx}",
                "pack": pack,
                "boardWidth": size,
                "boardHeight": size,
                "backgroundTheme": bg_theme,
                "bgmTrackId": bgm_id,
                "requiresBackFlags": False,
                "preStageForcedDraft": None,
                "clearRequiresAllEnemiesDestroyed": not has_enemy_king,
                "guaranteedDraftRarity": None,
                "playerDraftSlotAfterClear": None,
                "playerPawnRowY": pawn_row_y,
                "playerKingPos": king_pos,
                "playerSlots": sorted(player_slots, key=lambda s: (s["pickIndex"] is None, s["pickIndex"] or 0)),
                "enemyPlacements": enemy_placements,
                "turnEvents": [],
                "hiddenRules": [],
            })

    return stages, skipped


def _extract_implemented_custom_hooks() -> set[str]:
    ability_engine_path = ROOT / "Sources" / "ShogiLikeEngine" / "AbilityEngine.swift"
    if not ability_engine_path.exists():
        return set()
    src = ability_engine_path.read_text(encoding="utf-8")
    m = re.search(r"private static func executeCustomHook\b.*?^    \}", src, re.S | re.M)
    body = m.group(0) if m else src
    hooks: set[str] = set()
    for case_m in re.finditer(r"case\s+([^:]+):", body):
        for lit in re.findall(r'"([^"]+)"', case_m.group(1)):
            hooks.add(lit)
    return hooks


def validate_all(
    official_pieces: list[dict[str, Any]],
    official_stages: list[dict[str, Any]],
    fanmade_pieces: list[dict[str, Any]],
    fanmade_stages: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    errors: list[dict[str, Any]] = []

    # 1. 件数チェック（公式205駒・17ステージ）
    if len(official_pieces) != 205:
        errors.append({"code": "official_piece_count", "message": f"Expected 205 official pieces, got {len(official_pieces)}"})
    if len(official_stages) != 17:
        errors.append({"code": "official_stage_count", "message": f"Expected 17 official stages, got {len(official_stages)}"})

    # 2. ID 一意性チェック
    all_piece_ids: set[str] = set()
    for p in official_pieces + fanmade_pieces:
        pid = p["id"]
        if pid in all_piece_ids:
            errors.append({"code": "duplicate_piece_id", "message": f"Duplicate piece id: {pid}"})
        all_piece_ids.add(pid)

    all_stage_ids: set[str] = set()
    for st in official_stages + fanmade_stages:
        sid = st["id"]
        if sid in all_stage_ids:
            errors.append({"code": "duplicate_stage_id", "message": f"Duplicate stage id: {sid}"})
        all_stage_ids.add(sid)

    implemented_hooks = _extract_implemented_custom_hooks()

    # 3. 駒参照整合性・HP・transform・spawn・forceWin/Lose・customHook・誤 isStatic ゼロ・BGM 検証
    for p in official_pieces + fanmade_pieces:
        stats = p.get("stats") or {}
        if not stats.get("hpIsInfinity") and int(stats.get("hp", 0)) <= 0:
            errors.append({"code": "invalid_non_positive_hp", "message": f"{p['id']} ({p['name']}) hp={stats.get('hp')}"})

        promo = p.get("promotesTo")
        if promo is not None and promo not in all_piece_ids:
            errors.append({"code": "invalid_promo_ref", "message": f"{p['id']} -> {promo}"})
        for cid in p.get("promotionChain", []):
            if cid not in all_piece_ids:
                errors.append({"code": "invalid_chain_ref", "message": f"{p['id']} chain -> {cid}"})
        if p.get("isStatic") and (p.get("stepMoves") or p.get("slideDirections") or p.get("canMoveAnywhere")):
            errors.append({"code": "bogus_is_static", "message": f"{p['id']} ({p['name']}) isStatic=True despite having moves"})
        bgm_ov = p.get("bgmOverride")
        if bgm_ov is not None and bgm_ov not in VALID_BGM_SLOTS:
            errors.append({"code": "invalid_bgm_override", "message": f"{p['id']} -> {bgm_ov}"})

        win_triggers: set[str] = set()
        lose_triggers: set[str] = set()
        for ab_entry in p.get("abilities", []):
            kind = ab_entry.get("kind")
            trig = ab_entry.get("trigger", "")
            params = ab_entry.get("params") or {}

            if kind == "bgmOverride":
                tr = params.get("trackId")
                if tr not in VALID_BGM_SLOTS:
                    errors.append({"code": "invalid_ability_bgm", "message": f"{p['id']} ability -> {tr}"})

            if kind == "transform":
                into_id = params.get("intoPieceId")
                new_side = params.get("newSide")
                if not into_id and not new_side:
                    errors.append({"code": "empty_transform_params", "message": f"{p['id']} ({p['name']}) transform missing intoPieceId and newSide"})
                elif into_id and into_id != "same" and into_id not in all_piece_ids:
                    errors.append({"code": "invalid_transform_target", "message": f"{p['id']} ({p['name']}) transform -> {into_id}"})

            if kind == "spawn" and not params.get("pool"):
                sp_id = params.get("pieceId")
                if not sp_id or (sp_id != "same" and sp_id not in all_piece_ids):
                    errors.append({"code": "invalid_spawn_target", "message": f"{p['id']} ({p['name']}) spawn -> {sp_id}"})

            if kind == "forceWin":
                win_triggers.add(trig)
            elif kind == "forceLose":
                lose_triggers.add(trig)

            if kind in ("forceWin", "forceLose") and trig in ("onBattleStart", "onTurnStart"):
                has_condition = any(
                    params.get(k) not in (None, False, 0, "")
                    for k in ("triggerTurn", "intervalTurns", "oncePerRun", "chancePercent", "chanceDenominator")
                )
                if not has_condition and p["id"] != "official:piece:kyuusei":
                    errors.append({"code": "unconditional_force_win_lose", "message": f"{p['id']} ({p['name']}) {trig} {kind}"})

            if kind == "customHook" and implemented_hooks:
                ev = params.get("eventId")
                if not ev or ev not in implemented_hooks:
                    errors.append({"code": "unimplemented_custom_hook", "message": f"{p['id']} ({p['name']}) hook={ev}"})

        conflicts = win_triggers & lose_triggers
        if conflicts:
            errors.append({"code": "conflicting_win_lose", "message": f"{p['id']} ({p['name']}) triggers={sorted(conflicts)}"})

    # 3b. 妄想駒の走り移動・能力コンパイル最低保証・specialLogPulse 上限
    fan_slide = sum(1 for p in fanmade_pieces if p.get("slideDirections"))
    fan_ab = sum(1 for p in fanmade_pieces if p.get("abilities"))
    fan_pulse_only = sum(
        1 for p in fanmade_pieces
        if p.get("abilities") and all(a.get("kind") == "specialLogPulse" for a in p["abilities"])
    )
    if fan_slide == 0:
        errors.append({"code": "fanmade_no_slides", "message": "Expected >0 fanmade pieces with slideDirections"})
    if fan_ab == 0:
        errors.append({"code": "fanmade_no_abilities", "message": "Expected >0 fanmade pieces with compiled abilities"})
    if fanmade_pieces and fan_pulse_only >= len(fanmade_pieces) * 0.05:
        errors.append({"code": "excessive_special_log_pulse", "message": f"{fan_pulse_only}/{len(fanmade_pieces)} >= 5%"})

    # 4. ステージ参照整合性・盤面境界・敵王城・BGM 検証
    for st in official_stages + fanmade_stages:
        w, h = st["boardWidth"], st["boardHeight"]
        bgm = st.get("bgmTrackId")
        if bgm not in VALID_BGM_SLOTS:
            errors.append({"code": "invalid_stage_bgm", "message": f"{st['id']} -> {bgm}"})
        forced = st.get("preStageForcedDraft")
        if forced and forced not in all_piece_ids:
            errors.append({"code": "invalid_forced_draft", "message": f"{st['id']} -> {forced}"})
        has_enemy_king = False
        for ep in st["enemyPlacements"]:
            if ep["pieceId"] not in all_piece_ids:
                errors.append({"code": "invalid_enemy_ref", "message": f"{st['id']} -> {ep['pieceId']}"})
            if not (0 <= ep["x"] < w and 0 <= ep["y"] < h):
                errors.append({"code": "out_of_bounds_enemy", "message": f"{st['id']} ({ep['x']},{ep['y']}) in {w}x{h}"})
            if ep["pieceId"] == "official:piece:king_castle":
                has_enemy_king = True
        if not st.get("clearRequiresAllEnemiesDestroyed") and not has_enemy_king:
            errors.append({"code": "missing_enemy_king", "message": f"{st['id']} has no enemy king_castle"})

        kp = st["playerKingPos"]
        if not (0 <= kp["x"] < w and 0 <= kp["y"] < h):
            errors.append({"code": "out_of_bounds_player_king", "message": f"{st['id']} ({kp['x']},{kp['y']}) in {w}x{h}"})
        if not (0 <= st["playerPawnRowY"] < h):
            errors.append({"code": "out_of_bounds_pawn_row", "message": f"{st['id']} pawnRowY={st['playerPawnRowY']} in {w}x{h}"})

    return errors


def write_json(path: Path, payload: dict[str, Any]) -> None:
    text = json.dumps(payload, ensure_ascii=False, indent=2, allow_nan=False) + "\n"
    path.write_text(text, encoding="utf-8", newline="\n")


def run_check_only() -> int:
    required = [
        "official_pieces.json",
        "official_stages.json",
        "fanmade_pieces.json",
        "fanmade_stages.json",
        "data_import_report.json",
    ]
    missing = [name for name in required if not (OUT_DIR / name).exists()]
    if missing:
        print(f"[ERROR] Missing JSON files: {missing}")
        return 1

    off_p = json.loads((OUT_DIR / "official_pieces.json").read_text(encoding="utf-8"))["pieces"]
    off_s = json.loads((OUT_DIR / "official_stages.json").read_text(encoding="utf-8"))["stages"]
    fan_p = json.loads((OUT_DIR / "fanmade_pieces.json").read_text(encoding="utf-8"))["pieces"]
    fan_s = json.loads((OUT_DIR / "fanmade_stages.json").read_text(encoding="utf-8"))["stages"]
    errors = validate_all(off_p, off_s, fan_p, fan_s)

    if errors:
        print(f"[ERROR] Validation failed with {len(errors)} error(s):")
        for e in errors[:20]:
            print(" ", e)
        return 1

    off_ab = sum(1 for p in off_p if p.get("abilities"))
    fan_ab = sum(1 for p in fan_p if p.get("abilities"))
    fan_sl = sum(1 for p in fan_p if p.get("slideDirections"))
    print(
        f"[OK] Verified resources: officialPieces={len(off_p)} (abilities={off_ab}), officialStages={len(off_s)}, "
        f"fanmadePieces={len(fan_p)} (abilities={fan_ab}, slides={fan_sl}), fanmadeStages={len(fan_s)}, errors=0"
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Build and validate ShogiLike JSON data resources.")
    parser.add_argument("--check", action="store_true", help="Validate existing generated JSON files only.")
    args = parser.parse_args()

    if args.check:
        return run_check_only()

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    generated_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    official_pieces, off_name_to_id, off_p_warn = build_official_pieces()
    official_stages, off_s_warn = build_official_stages(off_name_to_id)
    fanmade_pieces, fan_name_to_id, fan_p_skip, fan_stats = build_fanmade_pieces(off_name_to_id)
    fanmade_stages, fan_s_skip = build_fanmade_stages(off_name_to_id, fan_name_to_id)

    errors = validate_all(official_pieces, official_stages, fanmade_pieces, fanmade_stages)
    warnings = off_p_warn + off_s_warn
    skipped = fan_p_skip + fan_s_skip

    write_json(OUT_DIR / "official_pieces.json", {
        "schemaVersion": SCHEMA_VERSION,
        "source": "official",
        "generatedAtISO8601": generated_at,
        "pieces": official_pieces,
    })
    write_json(OUT_DIR / "official_stages.json", {
        "schemaVersion": SCHEMA_VERSION,
        "packId": "official",
        "generatedAtISO8601": generated_at,
        "stages": official_stages,
    })
    write_json(OUT_DIR / "fanmade_pieces.json", {
        "schemaVersion": SCHEMA_VERSION,
        "source": "fanmade",
        "generatedAtISO8601": generated_at,
        "pieces": fanmade_pieces,
    })
    write_json(OUT_DIR / "fanmade_stages.json", {
        "schemaVersion": SCHEMA_VERSION,
        "packId": "fanmade",
        "generatedAtISO8601": generated_at,
        "stages": fanmade_stages,
    })

    tier_a = sum(1 for p in fanmade_pieces if p["supportTier"] == "A")
    tier_b = sum(1 for p in fanmade_pieces if p["supportTier"] == "B")
    tier_c = sum(1 for s in fan_p_skip if s["source"] == "fanmade_pieces")

    off_stats = {
        "total": len(official_pieces),
        "withAbilities": sum(1 for p in official_pieces if p["abilities"]),
        "withResistances": sum(1 for p in official_pieces if p["resistances"]),
        "withSlideDirections": sum(1 for p in official_pieces if p["slideDirections"]),
        "withEffectRange": sum(1 for p in official_pieces if p["effectRange"]),
        "staticCount": sum(1 for p in official_pieces if p["isStatic"]),
        "bogusStaticCount": sum(
            1 for p in official_pieces
            if p["isStatic"] and (p["stepMoves"] or p["slideDirections"] or p["canMoveAnywhere"])
        ),
    }

    report = {
        "schemaVersion": SCHEMA_VERSION,
        "generatedAtISO8601": generated_at,
        "counts": {
            "officialPieces": len(official_pieces),
            "officialStages": len(official_stages),
            "fanmadePiecesTierA": tier_a,
            "fanmadePiecesTierB": tier_b,
            "fanmadePiecesTierC": tier_c,
            "fanmadeStages": len(fanmade_stages),
        },
        "compilerStats": {
            "official": off_stats,
            "fanmade": fan_stats,
        },
        "errors": errors,
        "warnings": warnings,
        "skipped": skipped,
    }
    write_json(OUT_DIR / "data_import_report.json", report)

    print(
        f"[BUILD] officialPieces={len(official_pieces)} (abilities={off_stats['withAbilities']}, static={off_stats['staticCount']}), "
        f"officialStages={len(official_stages)}, "
        f"fanmadePieces={len(fanmade_pieces)} (A={tier_a}, B={tier_b}, C_skipped={tier_c}, "
        f"abilities={fan_stats['withAbilities']}, structured={fan_stats['withStructuredNonFallback']}, "
        f"slides={fan_stats['withSlideDirections']}, auto={fan_stats['withAutoMove']}), "
        f"fanmadeStages={len(fanmade_stages)}, warnings={len(warnings)}, errors={len(errors)}"
    )
    if errors:
        for e in errors[:20]:
            print("[ERROR]", e)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
