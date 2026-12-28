#!/usr/bin/env python3
"""Declarative official abilities map and fanmade movement/ability compiler."""

from __future__ import annotations

import re
from typing import Any

FULL_WIDTH_DIGITS = str.maketrans("０１２３４５６７８９", "0123456789")
HALF_TO_FULL_PUNCT = str.maketrans({
    "｡": "。",
    "､": "、",
    "｢": "「",
    "｣": "」",
    "（": "(",
    "）": ")",
    "＋": "+",
    "－": "-",
    "：": ":",
})

VALID_BGM_SLOTS: set[str] = {
    "bgm_title",
    "bgm_battle_early",
    "bgm_battle_mid",
    "bgm_battle_boss",
    "bgm_battle_endgame",
    "bgm_override_shining_star",
    "bgm_override_hoshi_mari",
    "bgm_override_hope",
    "bgm_victory",
    "bgm_defeat",
    "bgm_credits",
}

LEGACY_BGM_MAP: dict[str, str] = {
    "bgm_shining_star": "bgm_override_shining_star",
    "bgm_star_mario": "bgm_override_hoshi_mari",
    "bgm_hero": "bgm_override_hope",
}

AROUND_1_OFFSETS: list[dict[str, int]] = [
    {"dx": dx, "dy": dy}
    for dy in (-1, 0, 1)
    for dx in (-1, 0, 1)
    if not (dx == 0 and dy == 0)
]

ORTHO_DIRS: list[dict[str, int]] = [
    {"dx": 0, "dy": -1},
    {"dx": 0, "dy": 1},
    {"dx": -1, "dy": 0},
    {"dx": 1, "dy": 0},
]

DIAG_DIRS: list[dict[str, int]] = [
    {"dx": -1, "dy": -1},
    {"dx": 1, "dy": -1},
    {"dx": -1, "dy": 1},
    {"dx": 1, "dy": 1},
]

ALL_8_DIRS: list[dict[str, int]] = ORTHO_DIRS + DIAG_DIRS

PAWN_STEPS = [{"dx": 0, "dy": -1}]
SILVER_STEPS = [
    {"dx": -1, "dy": -1}, {"dx": 0, "dy": -1}, {"dx": 1, "dy": -1},
    {"dx": -1, "dy": 1}, {"dx": 1, "dy": 1},
]
GOLD_STEPS = [
    {"dx": -1, "dy": -1}, {"dx": 0, "dy": -1}, {"dx": 1, "dy": -1},
    {"dx": -1, "dy": 0}, {"dx": 1, "dy": 0},
    {"dx": 0, "dy": 1},
]
KING_STEPS = list(AROUND_1_OFFSETS)
KNIGHT_JP_STEPS = [{"dx": -1, "dy": -2}, {"dx": 1, "dy": -2}]
CHESS_KNIGHT_STEPS = [
    {"dx": -2, "dy": -1}, {"dx": -2, "dy": 1},
    {"dx": 2, "dy": -1}, {"dx": 2, "dy": 1},
    {"dx": -1, "dy": -2}, {"dx": 1, "dy": -2},
    {"dx": -1, "dy": 2}, {"dx": 1, "dy": 2},
]

KANJI_NUMS: dict[str, int] = {
    "一": 1, "二": 2, "ニ": 2, "三": 3, "四": 4, "五": 5,
    "六": 6, "七": 7, "八": 8, "九": 9, "十": 10,
}


def normalize_digits(text: str) -> str:
    return text.translate(FULL_WIDTH_DIGITS)


def normalize_jp_text(text: str) -> str:
    return normalize_digits(text).translate(HALF_TO_FULL_PUNCT)


def parse_jp_int(raw: str, default: int = 1) -> int:
    s = normalize_digits(raw).replace("ニ", "二").strip()
    if s.isdigit():
        return int(s)
    m = re.search(r"\d+", s)
    if m:
        return int(m.group(0))
    if s in KANJI_NUMS:
        return KANJI_NUMS[s]
    if len(s) == 2 and s[0] == "十" and s[1] in KANJI_NUMS:
        return 10 + KANJI_NUMS[s[1]]
    if len(s) == 2 and s[1] == "十" and s[0] in KANJI_NUMS:
        return KANJI_NUMS[s[0]] * 10
    return default


def stage_bgm_for_level(level: int) -> str:
    if level <= 5:
        return "bgm_battle_early"
    if level <= 13:
        return "bgm_battle_mid"
    if level <= 16:
        return "bgm_battle_boss"
    return "bgm_battle_endgame"


def ab(
    trigger: str,
    kind: str,
    target_rule: str = "self",
    value: int = 0,
    **params: Any,
) -> dict[str, Any]:
    clean_params = {("def" if k == "def_" else k): v for k, v in params.items()}
    return {
        "trigger": trigger,
        "kind": kind,
        "targetRule": target_rule,
        "value": int(value),
        "params": clean_params,
    }


# 公式駒の不足説明文補完（docs/wiki/extracted/all_pieces.md 根拠）
OFFICIAL_DESCRIPTIONS_BACKFILL: dict[str, str] = {
    "official:piece:true_horse": (
        "真の力を取り戻した竜馬。 将棋に「効果」なんてものは存在しないので、ほかの駒の能力を無視する。 "
        "将棋に「防御力」「体力」などという概念は存在しないので、この駒の攻撃はあらゆる駒の防御、体力を無視する(無敵の駒は倒せない)。 "
        "この駒によって破壊された場合は、死亡時に効果を発動できない。"
    ),
    "official:piece:true_dragon": (
        "真の力を取り戻した竜王。 将棋に「効果」なんてものは存在しないので、ほかの駒の能力を無視する。 "
        "将棋に「防御力」「体力」などという概念は存在しないので、この駒の攻撃はあらゆる駒の防御、体力を無視する(無敵の駒は倒せない)。 "
        "この駒によって破壊された場合は、死亡時に効果を発動できない。"
    ),
}

# 公式駒の耐性タグ補強（docs/04_ABILITY_ENGINE_SPEC.md / all_pieces.md 根拠）
OFFICIAL_RESISTANCE_ADDITIONS: dict[str, list[str]] = {
    "official:piece:king_castle": ["effectImmune"],
    "official:piece:honozuchi": ["ignoreDefense", "guts"],
    "official:piece:shujun": ["ignoreDefenseImmune", "ignoreEvasion", "autoMoveHate"],
    "official:piece:nuni": ["damageImmune", "effectImmune", "ignoreEvasion", "autoMoveHate"],
    "official:piece:bakuo": ["promoteImmune"],
    "official:piece:zennou": ["damageImmune", "effectImmune", "suppressOnDeath"],
    "official:piece:yagami": ["effectImmune", "suppressOnDeath"],
    "official:piece:fukubukuro": ["autoMoveHate"],
    "official:piece:hihou": ["autoMoveHate"],
    "official:piece:inki": ["damageImmune", "effectImmune", "autoMoveHate"],
    "official:piece:ichigeki": ["damageImmune", "effectImmune", "ignoreDefAndRes", "ignoreEvasion", "suppressOnDeath", "autoMoveHate"],
    "official:piece:gojou": ["damageImmune", "effectImmune", "ignoreEvasion", "suppressOnDeath", "autoMoveHate"],
    "official:piece:sousou": ["effectImmune", "aiMisread"],
    "official:piece:kibou": ["damageImmune", "effectImmune"],
    "official:piece:shuumatsu": ["damageImmune", "effectImmune"],
    "official:piece:shinpan": ["effectImmune", "suppressOnDeath"],
    "official:piece:oppen": ["effectImmune", "suppressOnDeath"],
    "official:piece:luoji": ["effectImmune", "suppressOnDeath"],
    "official:piece:true_pawn": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_tokin": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_lance": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_knight": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_silver": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_gold": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_bishop": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_horse": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_rook": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
    "official:piece:true_dragon": ["effectImmune", "suppressOnDeath", "ignoreDefense"],
}

# 移動しない施設系／オーラ系公式駒のシアン効果範囲（7x7 グリッド可視化用）
OFFICIAL_EFFECT_RANGES: dict[str, list[dict[str, int]]] = {
    "official:piece:cannon_platform": [{"dx": 0, "dy": -1}],
    "official:piece:umaya": [{"dx": -1, "dy": 0}, {"dx": 1, "dy": 0}],
    "official:piece:stable": AROUND_1_OFFSETS,
    "official:piece:iwami": AROUND_1_OFFSETS,
    "official:piece:univa": AROUND_1_OFFSETS,
    "official:piece:jashin": AROUND_1_OFFSETS,
    "official:piece:seishin": AROUND_1_OFFSETS,
    "official:piece:tenmou": AROUND_1_OFFSETS,
    "official:piece:jirai": AROUND_1_OFFSETS,
    "official:piece:juujun": [{"dx": 0, "dy": -1}],
}


# 全公式駒（非バニラ）の構造化アビリティ定義
# キーは official:piece:<slug> の slug 部分
OFFICIAL_ABILITIES_MAP: dict[str, list[dict[str, Any]]] = {
    # --- コモン・システム ---
    "cannon_platform": [
        ab("onBattleStart", "destroy", "front1", 1, onlyName="歩兵"),
        ab("onTurnStart", "spawn", "front1", 1, pieceId="official:piece:lance"),
    ],
    "umaya": [
        ab("onTurnStart", "spawn", "leftRight1", 1, pieceId="official:piece:knight"),
        ab("onTurnStart", "customHook", "self", 33, eventId="umaya_kyuusei", triggerTurn=33),
    ],
    "kyuusei": [
        ab("onBattleStart", "forceWin", "self", 1),
    ],
    "tekka": [
        ab("passive", "autoMove", "self", 1, mode="forwardOnly", manualDisabled=True),
        ab("onAfterMove", "damageEffect", "self", 4, ignoreDefense=True, hitsKing=False, isSelfCost=True),
    ],
    "rinne": [
        ab("onDeath", "spawn", "randomEmpty", 1, pieceId="official:piece:rinne", side="enemy"),
    ],
    "onryou": [
        ab("onDeath", "destroy", "killer", 1),
    ],
    "wild_horse": [
        ab("passive", "autoMove", "self", 1, mode="forwardOnly", manualDisabled=True),
    ],
    "hitobashira": [
        ab("onDeath", "transform", "killer", 1, intoPieceId="official:piece:hitobashira", keepSide=True),
    ],
    "kisei": [
        ab("onAttack", "transform", "target", 1, intoPieceId="same", newSide="self", keepTargetDef=True),
    ],
    "chou_mario": [
        ab("onDamaged", "transform", "self", 1, intoPieceId="official:piece:mario", alwaysTrigger=True),
    ],
    "hi_mario": [
        ab("onAfterMove", "damageEffect", "around2", 1, side="enemy", randomCount=1),
        ab("onDamaged", "transform", "self", 1, intoPieceId="official:piece:chou_mario", alwaysTrigger=True),
    ],
    "kou_mario": [
        ab("onDamaged", "transform", "self", 1, intoPieceId="official:piece:chou_mario", alwaysTrigger=True),
    ],
    "kyo_mario": [
        ab("onAfterMove", "damageEffect", "around1", 99, side="enemy"),
    ],
    "hoshi_mario": [
        ab("onBattleStart", "bgmOverride", "self", 0, trackId="bgm_override_hoshi_mari"),
        ab("onPromote", "bgmOverride", "self", 0, trackId="bgm_override_hoshi_mari"),
    ],
    "ippei": [
        ab("onBattleStart", "customHook", "self", 50, eventId="ippei_all_in"),
    ],
    "naripei": [
        ab("onPromote", "modifyStats", "allAllies", 1, hp=1, maxHp=1, includeKing=True),
    ],
    "nabeatsu": [
        ab("onTurnStart", "customHook", "self", 3, eventId="nabeatsu_switch"),
        ab("onTurnEnd", "customHook", "self", 1, eventId="nabeatsu_reset"),
    ],
    "ahou": [
        ab("onTurnStart", "customHook", "self", 33, eventId="nabeatsu_switch"),
        ab("onTurnEnd", "customHook", "self", 3, eventId="nabeatsu_reset"),
    ],
    "hiroyuki": [
        ab("onTurnStart", "forcePromote", "self", 1, triggerTurn=3),
    ],
    "ronpa": [
        ab("onPromote", "transform", "randomEnemy", 1, intoPieceId="official:piece:haijin", newSide="enemy", excludeKing=True),
        ab("passive", "loseIfOnlySurvivor", "self", 1),
    ],
    "kyoushi": [
        ab("onTurnStart", "forcePromote", "randomAlly", 1, intervalTurns=3, inOwnZone=True, onlyPromotable=True),
    ],
    "iwao": [
        ab("onAfterMove", "damageEffect", "forwardFirstEnemy", 1, blockedByAlly=True),
    ],
    "dennou": [
        ab("onAfterMove", "damageEffect", "forwardRow3", 1, side="enemy"),
    ],
    "kyosha": [
        ab("onBattleStart", "destroy", "allAllies", 1, onlyName="歩兵"),
        ab("onAttack", "modifyStats", "target", -1, atk=-1, def_=-1),
        ab("onAttack", "heal", "self", 1, overMax=True),
        ab("onTurnStart", "forcePromote", "self", 1, triggerTurn=8),
    ],
    "daiku": [
        ab("onTurnStart", "heal", "allyKing", 1, triggerTurn=4, overMax=True),
        ab("onTurnStart", "heal", "around1", 1, intervalTurns=5, onlyKing=True),
    ],
    "yumihei": [
        ab("onTurnStart", "damageEffect", "around3", 2, side="enemy", randomCount=1),
    ],
    "kensei": [
        ab("onTurnStart", "damageEffect", "around4", 2, side="enemy"),
    ],
    "shuushiki": [
        ab("onBattleStart", "customHook", "self", 1, eventId="shuushiki_set_kings_1"),
    ],
    "fukubukuro": [
        ab("onDeath", "spawn", "allyZone", 3, pool="randomAll"),
    ],
    "hihou": [
        ab("onDeath", "spawn", "allyZone", 3, pool="randomGold"),
    ],
    "suuki": [
        ab("onTurnStart", "spawn", "around1", 1, pieceId="official:piece:shito", intervalTurns=12),
    ],
    "luoji": [
        ab("onDeath", "destroy", "allNonKings", 1, suppressOnDeath=True),
    ],

    # --- シルバー・派生 ---
    "shujun": [
        ab("onAttack", "noop", "self", 0),
    ],
    "renkin": [
        ab("onBattleStart", "spawn", "around1", 1, pieceId="official:piece:kougai"),
        ab("onAfterMove", "spawn", "originPos", 1, pieceId="official:piece:gold"),
    ],
    "chouhi": [
        ab("onAfterMove", "spawn", "originPos", 1, pieceId="official:piece:rook"),
    ],
    "choukaku": [
        ab("onAfterMove", "spawn", "around1", 2, pieceId="official:piece:bishop"),
    ],
    "wanashi": [
        ab("onTurnEnd", "spawn", "around1", 1, pieceId="official:piece:jirai"),
    ],
    "jirai": [
        ab("onDeath", "destroy", "killer", 1),
        ab("onStepOn", "destroy", "attacker", 1),
    ],
    "raira": [
        ab("onBattleStart", "spawn", "randomEmpty", 1, pieceId="official:piece:kotori"),
        ab("onDeath", "destroy", "allAllies", 1, onlyName="小鳥", ignoreResistances=True),
    ],
    "kotori": [
        ab("passive", "autoMove", "self", 1, mode="random", manualDisabled=True),
    ],
    "kamikaze": [
        ab("onBattleStart", "customHook", "enemyKing", 70, eventId="kamikaze_70pct"),
    ],
    "evil_sword": [
        ab("onAttack", "destroy", "target", 1),
    ],
    "seima": [
        ab("onAttack", "destroy", "target", 1),
    ],
    "kihei": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
    ],
    "jibaku": [
        ab("onBattleStart", "destroy", "front1", 1, onlyName="歩兵"),
        ab("onAfterMove", "selfDestruct", "self", 1),
        ab("onDeath", "destroy", "around1", 1, side="all"),
    ],
    "kinsen": [
        ab("passive", "autoMove", "self", 1, mode="random", manualDisabled=True),
    ],
    "fuchin": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
        ab("onTurnStart", "modifyStats", "self", 1, atk=1),
        ab("onTurnEnd", "heal", "self", 1, capMax=5),
    ],
    "majo": [
        ab("onAfterMove", "transform", "around1", 1, intoPieceId="official:piece:butahei", side="all"),
    ],
    "butahei": [
        ab("passive", "blockAttackTarget", "self", 0, blockedName="魔女"),
    ],
    "kurenai_buta": [
        ab("passive", "blockAttackTarget", "self", 0, blockedName="魔女"),
    ],
    "stable": [
        ab("onTurnStart", "spawn", "cardinal1", 1, pieceId="official:piece:wild_horse", intervalTurns=2),
    ],
    "kuroo": [
        ab("onTurnEnd", "fullHeal", "around1", 1, side="ally", includeSelf=True, excludeKing=True),
    ],
    "shuuzou": [
        ab("onTurnStart", "modifyStats", "around1", 1, side="ally", atk=1),
    ],
    "ensei": [
        ab("onTurnEnd", "modifyStats", "allAllies", 1, atk=1, excludeKing=True),
    ],
    "bakuo": [
        ab("onAfterMove", "spawn", "originPos", 1, pieceId="official:piece:bakudan"),
    ],
    "bakuma": [
        ab("onPromote", "customHook", "allEnemies", 1, eventId="bakuma_attach_bombs"),
        ab("onTurnStart", "customHook", "allEnemies", 1, eventId="bakuma_detonate_bombs"),
        ab("onDeath", "customHook", "allEnemies", 0, eventId="bakuma_clear_bombs"),
    ],
    "bakudan": [
        ab("onTurnStart", "customHook", "self", 1, eventId="bakudan_explode"),
    ],
    "ai_unit": [
        ab("onAfterMove", "spawn", "around1", 1, pool="randomAll", costHighestAllyHP=1),
    ],
    "tenmou": [
        ab("onTurnStart", "spawn", "allyKingAround", 3, pieceId="official:piece:kihei"),
    ],
    "anzai": [
        ab("onKingLethal", "customHook", "allyKing", 1, eventId="anzai_save"),
    ],
    "kaiji": [
        ab("onBattleStart", "spawn", "allyZone", 1, pieceId="official:piece:numadai", side="enemy"),
        ab("onTurnStart", "customHook", "self", 1, eventId="kaiji_check_promote"),
        ab("onDamaged", "customHook", "self", 1, eventId="kaiji_check_promote"),
    ],
    "tokai": [
        ab("onPromote", "customHook", "allEnemies", 0, eventId="tokai_zero_numadai_def"),
        ab("onTurnStart", "damageEffect", "namedEnemy", 1, targetName="沼台", ignoreDefense=True),
        ab("onTurnEnd", "damageEffect", "namedEnemy", 1, targetName="沼台", ignoreDefense=True),
    ],
    "numadai": [
        ab("onDeath", "modifyStats", "allEnemies", 1, hp=1, maxHp=1),
        ab("onDeath", "spawn", "enemyZone", 1, pool="randomGold", side="enemy"),
    ],
    "gon": [
        ab("onTurnStart", "customHook", "self", 1, eventId="gon_janken"),
    ],
    "bo": [
        ab("onPromote", "damageEffect", "around1", 99, side="all", pickHighestHP=True),
        ab("onTurnStart", "transform", "self", 1, intoPieceId="official:piece:haijin", triggerTurn=2, forceEvenIfSameTurn=True),
    ],
    "iwami": [
        ab("onTurnEnd", "spawn", "around1", 8, pieceId="official:piece:silver"),
        ab("onTurnStart", "customHook", "self", 10, eventId="iwami_cashout", intervalTurns=10),
    ],
    "tekkou": [
        ab("onTurnStart", "customHook", "self", 3, eventId="tekkou_randomize"),
        ab("onTurnEnd", "heal", "self", 1),
    ],
    "maka": [
        ab("onTurnStart", "customHook", "self", 3, eventId="maka_buff"),
        ab("onKill", "modifyStats", "self", 1, maxHp=1, hp=1),
        ab("onTurnEnd", "heal", "self", 2),
    ],
    "kyouso": [
        ab("onAfterMove", "transform", "around1", 1, intoPieceId="official:piece:shinja", side="enemy", newSide="self"),
        ab("onDeath", "forcePromote", "allAllies", 1, onlyName="信者"),
    ],
    "shinja": [
        ab("onAfterMove", "transform", "around1", 1, intoPieceId="official:piece:shinja", side="enemy", newSide="self", randomCount=1),
    ],
    "kyoushin": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
    ],
    "hinashi": [
        ab("onDeath", "spawn", "allyKingAround", 1, pieceId="official:piece:hinashi"),
        ab("onKill", "forcePromote", "self", 1),
    ],
    "zanka": [
        ab("onDeath", "spawn", "allyKingAround", 1, pieceId="official:piece:hinashi"),
    ],
    "zenitsu": [
        ab("onTurnEnd", "transform", "self", 1, intoPieceId="official:piece:hekireki"),
    ],
    "hekireki": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
        ab("onTurnEnd", "transform", "self", 1, intoPieceId="official:piece:zenitsu"),
    ],
    "shinpan": [
        ab("onBattleStart", "customHook", "self", 1, eventId="shinpan_bribe_and_duel"),
        ab("onEnemySpawnOrTransform", "destroy", "target", 1, suppressOnDeath=True),
    ],
    "onin": [
        ab("onBattleStart", "customHook", "self", 3, eventId="onin_ambush"),
        ab("passive", "autoMove", "self", 1, mode="random", manualDisabled=True),
        ab("onAfterMove", "damageEffect", "around1", 2, side="enemy", randomCount=1, ignoreDefense=True),
    ],
    "utsusemi": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
    ],
    "kiryuu": [
        ab("onBattleStart", "customHook", "self", 1, eventId="pay_highest_ally_hp"),
        ab("onTurnStart", "selfDestruct", "self", 1, triggerTurn=9),
    ],
    "univa": [
        ab("onBattleStart", "destroy", "frontLine", 1, onlyName="歩兵"),
        ab("onBattleStart", "spawn", "around1", 1, pieceId="official:piece:usagime"),
        ab("onTurnStart", "spawn", "around1", 1, pieceId="official:piece:usagime", maxOnBoard=3),
        ab("onTurnEnd", "customHook", "self", 1, eventId="univa_upkeep"),
        ab("onDeath", "customHook", "self", 1, eventId="univa_collapse"),
    ],
    "shinshi": [
        ab("onTurnStart", "customHook", "self", 2, eventId="shinshi_donate"),
    ],
    "ryoushi": [
        ab("onAttack", "destroy", "target", 1),
        ab("onTurnStart", "heal", "allAllies", 10, onlyName="兎庭", intervalTurns=5),
        ab("onTurnStart", "customHook", "self", 1, eventId="ryoushi_check_sea"),
    ],
    "usagime": [
        ab("onTurnStart", "transform", "around1", 1, intoPieceId="official:piece:shinshi", side="all", excludeKing=True),
    ],
    "sekomu": [
        ab("onBattleStart", "customHook", "self", 1, eventId="pay_highest_ally_hp"),
    ],
    "horie": [
        ab("onBattleStart", "spawn", "around1", 1, pieceId="official:piece:livedoor"),
        ab("onTurnStart", "spawn", "randomEmpty", 1, pieceId="official:piece:yasai", maxOnBoard=2),
        ab("onTurnStart", "spawn", "randomEmpty", 1, pieceId="official:piece:roukyuu", maxOnBoard=2),
    ],
    "livedoor": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
        ab("onTurnEnd", "modifyStats", "self", -1, atk=-1, def_=-1),
    ],
    "roukyuu": [
        ab("passive", "autoMove", "self", 1, mode="farthestForward", manualDisabled=True),
        ab("onDeath", "spawn", "randomEmpty", 1, pieceId="official:piece:roukyuu", side="enemy"),
        ab("onPromote", "customHook", "self", 1, eventId="roukyuu_flip_side"),
    ],
    "yasai": [
        ab("onStepOn", "heal", "attacker", 1, overMax=True),
    ],
    "kyoufu": [
        ab("passive", "autoMove", "self", 1, mode="forwardOnly", manualDisabled=True),
    ],
    "kurofu": [
        ab("passive", "autoMove", "self", 1, mode="forwardOnly", manualDisabled=True),
    ],
    "shirofu": [
        ab("passive", "autoMove", "self", 1, mode="forwardOnly", manualDisabled=True),
    ],
    "akuma": [
        ab("onAttack", "destroy", "target", 1),
    ],
    "tenshi": [
        ab("onDeath", "spawn", "allyZone", 1, pieceId="official:piece:fukuin"),
    ],
    "fukuin": [
        ab("onTurnStart", "heal", "allAllies", 1, inOwnZone=True, overMax=True, includeKing=True),
    ],

    # --- ゴールド・派生 ---
    "shingin": [
        ab("onTurnStart", "damageEffect", "effectRange", 3, side="enemy", randomCount=6),
        ab("onTurnEnd", "heal", "self", 1),
    ],
    "azarashi": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
        ab("onAfterMove", "destroy", "around1", 1, side="enemy"),
    ],
    "zenryoku": [
        ab("passive", "autoMove", "self", 1, mode="detectEnemy", manualDisabled=True),
        ab("onAfterMove", "destroy", "around1", 1, side="enemy"),
    ],
    "juusan": [
        ab("onActiveTarget", "damageEffect", "target", 99, costAllyKingHP=1, excludeKing=True, ignoreEvasion=True),
        ab("onTurnStart", "selfDestruct", "self", 1, triggerTurn=4),
    ],
    "shikaku": [
        ab("onAfterMove", "destroy", "cardinal1", 1, side="enemy", randomCount=2),
        ab("onTurnStart", "selfDestruct", "self", 1, triggerTurn=3),
    ],
    "zennou": [
        ab("onBattleStart", "destroy", "randomEnemy", 5, excludeKing=True, suppressOnDeath=True),
        ab("onTurnStart", "destroy", "randomEnemy", 1, excludeKing=True, suppressOnDeath=True),
        ab("onTurnStart", "destroy", "randomAlly", 1, excludeKing=True, suppressOnDeath=True),
        ab("passive", "loseIfOnlySurvivor", "self", 1),
    ],
    "zoushoku": [
        ab("passive", "autoMove", "self", 1, mode="random", manualDisabled=True),
        ab("onAfterMove", "spawn", "around1", 3, pieceId="official:piece:zoushoku"),
        ab("passive", "loseIfOnlySurvivor", "self", 1),
    ],
    "fuhai": [
        ab("passive", "autoMove", "self", 1, mode="forwardOnly", manualDisabled=True),
        ab("onBattleStart", "transform", "forward2", 1, intoPieceId="official:piece:fuhai", side="ally"),
        ab("onAfterMove", "transform", "around1", 1, intoPieceId="official:piece:fuhai", side="enemy", newSide="self", randomCount=1),
    ],
    "kifu": [
        ab("passive", "autoMove", "self", 1, mode="random", manualDisabled=True),
        ab("onAfterMove", "transform", "around1", 1, intoPieceId="official:piece:kifu", side="enemy", newSide="self", randomCount=1),
    ],
    "curse": [
        ab("onAfterMove", "spawn", "originPos", 1, pieceId="official:piece:curse"),
        ab("onTurnEnd", "spawn", "around1", 1, pieceId="official:piece:onryou"),
        ab("onDeath", "destroy", "around1", 1, side="enemy"),
        ab("onDeath", "customHook", "self", 1, eventId="curse_chain_vanish"),
    ],
    "inki": [
        ab("passive", "loseIfOnlySurvivor", "self", 1),
    ],
    "oppen": [
        ab("onBattleStart", "customHook", "self", 2, eventId="pay_highest_ally_hp"),
        ab("onTurnStart", "customHook", "self", 7, eventId="oppen_doom", triggerTurn=7),
    ],
    "kiryuu_dragon": [
        ab("passive", "autoMove", "self", 2, mode="detectEnemy", manualDisabled=True),
    ],
    "sennou": [
        ab("onActiveTarget", "customHook", "target", 1, eventId="sennou_convert", costAllyKingHP=1, excludeKing=True, oncePerBattle=True),
    ],
    "bokushi": [
        ab("onBattleStart", "transform", "allAllies", 1, intoPieceId="official:piece:tatehei", onlyName="歩兵"),
        ab("onBattleStart", "modifyStats", "allyKing", 1, def_=1),
    ],
    "tatehei": [
        ab("onTurnStart", "damageEffect", "front1", 1, side="enemy"),
    ],
    "juujun": [
        ab("onTurnStart", "damageEffect", "front1", 2, side="enemy"),
    ],
    "iron": [
        ab("onTurnStart", "destroy", "allAllies", 1, onlyName="歩兵", triggerTurn=2),
        ab("onTurnStart", "heal", "allyKing", 3, triggerTurn=3, overMax=True),
        ab("onTurnStart", "spawn", "around2", 3, pieceId="official:piece:fuhai", side="self", triggerTurn=10),
        ab("onTurnStart", "spawn", "around2", 3, pieceId="official:piece:fuhai", side="enemy", triggerTurn=10),
        ab("onTurnStart", "spawn", "allyZone", 1, pieceId="official:piece:ai_unit", triggerTurn=12),
    ],
    "shishou": [
        ab("onTurnEnd", "forcePromote", "around2", 1, side="all", excludeSelf=True),
    ],
    "fujii": [
        ab("onTurnEnd", "customHook", "self", 1, eventId="fujii_awaken_honshogi"),
        ab("passive", "loseIfOnlySurvivor", "self", 1),
    ],
    "ouki": [
        ab("onBattleStart", "transform", "allAllies", 1, intoPieceId="official:piece:onifu", onlyName="歩兵"),
        ab("onBattleStart", "modifyStats", "allAllies", 1, atk=1),
        ab("onPromote", "selfDestruct", "self", 1),
        ab("onTurnStart", "selfDestruct", "self", 1, triggerTurn=17),
        ab("onDeath", "spawn", "allyKingAround", 1, pieceId="official:piece:doushin"),
    ],
    "onifu": [
        ab("passive", "autoMove", "self", 1, mode="forwardOnly", manualDisabled=True),
    ],
    "hishin": [
        ab("onKill", "transform", "self", 1, intoPieceId="official:piece:rishin"),
    ],
    "rishin": [
        ab("onKill", "modifyStats", "around1", -1, side="enemy", atk=-1),
    ],
    "kakuhen": [
        ab("passive", "draftGoldRateUp", "self", 2),
    ],
    "ootani": [
        ab("onTurnStart", "damageEffect", "around2", 2, side="enemy", randomCount=1),
        ab("onAfterMove", "damageEffect", "around1", 2, side="enemy"),
        ab("onPromote", "selfDestruct", "self", 1),
        ab("onTurnStart", "selfDestruct", "self", 1, triggerTurn=10),
    ],
    "maezawa": [
        ab("onTurnStart", "spawn", "randomEmpty", 2, pieceId="official:piece:genkin", side="enemy", maxOnBoard=10),
    ],
    "genkin": [
        ab("onStepOn", "customHook", "attacker", 1, eventId="genkin_pickup"),
    ],
    "cannon": [
        ab("onBattleStart", "destroy", "front1", 1, onlyName="歩兵"),
        ab("onTurnStart", "spawn", "front1", 1, pieceId="official:piece:jibaku"),
        ab("onTurnEnd", "customHook", "around1", 50, eventId="cannon_charm_female"),
    ],
    "yagami": [
        ab("onTurnStart", "destroy", "randomEnemy", 1, intervalTurns=2, excludeKing=True, suppressOnDeath=True),
    ],

    # --- 敵専用・双神・シークレット ---
    "dokuryuu": [
        ab("onBattleStart", "spawn", "randomEmpty", 8, pieceId="official:piece:ryuutou"),
        ab("onAttack", "destroy", "target", 1),
        ab("onAfterMove", "customHook", "originPos", 1, eventId="spawn_poison_swamp"),
    ],
    "dokunuma": [
        ab("onStepOn", "destroy", "attacker", 1),
    ],
    "ryuutou": [
        ab("onAfterMove", "customHook", "originPos", 1, eventId="spawn_poison_swamp"),
        ab("onDeath", "spawn", "around1", 2, pieceId="official:piece:ryuutou"),
    ],
    "shuusen": [
        ab("onTurnStart", "damageEffect", "allyKing", 1945, triggerTurn=10, ignoreDefense=True, hitsKing=True),
    ],
    "maou": [
        ab("onTurnStart", "destroy", "ownZoneEnemies", 1, intervalTurns=3),
        ab("onTurnStart", "destroy", "enemyZoneAll", 1, triggerTurn=10),
    ],
    "mashou": [
        ab("onTurnStart", "customHook", "around3", 1, eventId="mashou_charm_males"),
    ],
    "obiko": [
        ab("onAfterMove", "damageEffect", "around1", 2, side="all", randomCount=1, ignoreDefense=True, hitsKing=True),
        ab("onTurnEnd", "damageEffect", "namedEnemy", 2, targetName="聖帝", ignoreDefense=True, hitsKing=False),
    ],
    "seijo": [
        ab("onBattleStart", "modifyStats", "allyKing", 1, def_=1),
        ab("onTurnStart", "heal", "allAllies", 1, inOwnZone=True, includeKing=True),
    ],
    "seihai": [
        ab("onTurnStart", "heal", "allyKing", 20, triggerTurn=20, overMax=True),
        ab("onDeath", "heal", "enemyKing", 5, overMax=True),
    ],
    "majuu": [
        ab("passive", "autoMove", "self", 2, mode="detectEnemy", manualDisabled=True, stopOnEffectDestroy=True),
        ab("onAttack", "destroy", "target", 1),
    ],
    "jaryuu": [
        ab("passive", "autoMove", "self", 2, mode="random", manualDisabled=True),
        ab("onAfterMove", "destroy", "around1", 1, side="enemy"),
    ],
    "seijuu": [
        ab("passive", "autoMove", "self", 1, mode="random", manualDisabled=False),
    ],
    "seiryuu": [
        ab("passive", "autoMove", "self", 2, mode="detectEnemy", manualDisabled=True, excludesKing=True),
    ],
    "jashin": [
        ab("onTurnStart", "spawn", "around1", 1, pieceId="official:piece:jato"),
        ab("onTurnStart", "customHook", "self", 15, eventId="jashin_sacrifice", triggerTurn=15),
    ],
    "seishin": [
        ab("onTurnStart", "spawn", "around1", 2, pieceId="official:piece:seito"),
        ab("onTurnStart", "customHook", "self", 15, eventId="seishin_sacrifice", triggerTurn=15),
    ],
    "ichigeki": [
        ab("onAttack", "destroy", "target", 2147483647, ignoreDefAndRes=True, vfx="beam_cyan_white"),
    ],
    "kisei_star": [
        ab("onBattleStart", "bgmOverride", "self", 0, trackId="bgm_override_shining_star"),
    ],
    "gojou": [
        ab("onBattleStart", "damageEffect", "forwardLine", 999, alsoDestroy=True, hitsAllies=True, suppressOnDeath=True, vfx="beam_cyan_white"),
        ab("onAfterMove", "damageEffect", "around1", 99, alsoDestroy=True, suppressOnDeath=True),
        ab("onTurnStart", "fullHeal", "self", 1),
        ab("passive", "loseIfOnlySurvivor", "self", 1),
    ],
    "sousou": [
        ab("onBattleStart", "spawn", "around1", 1, pieceId="official:piece:hanabatake"),
        ab("onTurnEnd", "damageEffect", "forwardLine", 99, hitsKing=True, ignoreDefense=True, vfx="beam_cyan_white"),
    ],
    "yuuji": [
        ab("passive", "autoMove", "self", 2, mode="detectEnemy", manualDisabled=True),
        ab("onTurnEnd", "modifyStats", "self", 1, atk=1, def_=1, hp=1, maxHp=1),
    ],
    "kibou": [
        ab("onTurnStart", "customHook", "self", 20, eventId="kibou_awaken", triggerTurn=20),
    ],
    "shinjuu": [
        ab("passive", "autoMove", "self", 2, mode="detectEnemy", manualDisabled=False, stopOnEffectDestroy=True),
        ab("onAttack", "destroy", "target", 1),
    ],
    "shinryuu": [
        ab("passive", "autoMove", "self", 2, mode="detectEnemy", manualDisabled=True),
        ab("onAfterMove", "damageEffect", "around1", 10, side="all", ignoreDefense=True, hitsKing=False),
    ],
    "kyouma": [
        ab("passive", "unlimitedRetry", "self", 1),
    ],
}


# ---------------------------------------------------------------------------
# 妄想駒 3,162体 移動範囲＆能力コンパイラ
# ---------------------------------------------------------------------------

def _dedupe_offsets(items: list[dict[str, int]]) -> list[dict[str, int]]:
    out: list[dict[str, int]] = []
    seen: set[tuple[int, int]] = set()
    for it in items:
        key = (int(it["dx"]), int(it["dy"]))
        if key == (0, 0) or key in seen:
            continue
        seen.add(key)
        out.append({"dx": key[0], "dy": key[1]})
    return out


def _around_offsets(radius: int) -> list[dict[str, int]]:
    r = max(1, min(3, radius))
    return [
        {"dx": dx, "dy": dy}
        for dy in range(-r, r + 1)
        for dx in range(-r, r + 1)
        if not (dx == 0 and dy == 0)
    ]


def _extract_auto_move_info(desc: str) -> dict[str, Any] | None:
    s = normalize_jp_text(desc)
    # 明確な他駒説明のみ除外する前に判定
    has_manual_disabled = bool(re.search(r"手動(?:移動|操作)(?:不可|できない|不能)", s))
    has_auto = bool(
        re.search(
            r"自動(?:で|的に)?(?:移動|動|前進|突っ込|突撃|進|行動)|自動移動|ランダム(?:で|に)(?:移動|動|動け)|"
            r"勝手に(?:移動|動)|自動[。．.\s]|毎ターン.{0,12}(?:ランダム|自動)(?:で|に)(?:移動|動|進)|"
            r"(?:2|二)回行動|(?:^|[。、\s])自動$",
            s,
        )
    )
    if not has_auto and not has_manual_disabled:
        return None

    mode = "random"
    if re.search(r"敵.{0,8}優先|攻撃範囲.{0,8}優先|敵.{0,4}感知|敵.{0,4}向か|敵.{0,4}狙", s):
        mode = "detectEnemy"
    elif re.search(r"前進|一マス進|1マス進|前に進|直進", s) and not re.search(r"ランダム|どこへでも", s):
        mode = "forwardOnly"

    times = 1
    m_times = re.search(r"([0-9一二三四五ニ])\s*回.{0,6}(?:移動|動|行動)", s)
    if m_times:
        times = max(1, min(4, parse_jp_int(m_times.group(1), 1)))
    elif "開始時及び終了時" in s or "開始時と終了時" in s:
        times = 2

    prefer_kw = ""
    if "金に関係" in s or "金色の駒" in s:
        prefer_kw = "金"

    return {
        "mode": mode,
        "times": times,
        "manualDisabled": has_manual_disabled,
        "preferTargetKeyword": prefer_kw,
    }


def compile_fanmade_movement(name: str, desc: str) -> dict[str, Any]:
    """日本語説明文から stepMoves / slideDirections / effectRange / canMoveAnywhere / isStatic を抽出."""
    # 実機検証対象駒の精密移動範囲
    if name == "行扉":
        return {
            "isStatic": False,
            "canMoveAnywhere": False,
            "stepMoves": KING_STEPS,
            "slideDirections": [],
            "effectRange": AROUND_1_OFFSETS,
            "movementPattern": "fanmade_auto_king",
        }
    if name == "1+1":
        return {
            "isStatic": False,
            "canMoveAnywhere": False,
            "stepMoves": PAWN_STEPS,
            "slideDirections": [],
            "effectRange": [],
            "movementPattern": "fanmade_pawn",
        }
    if name == "偽死":
        return {
            "isStatic": False,
            "canMoveAnywhere": False,
            "stepMoves": PAWN_STEPS,
            "slideDirections": [],
            "effectRange": [],
            "movementPattern": "fanmade_pawn",
        }
    if name == "超常":
        return {
            "isStatic": False,
            "canMoveAnywhere": False,
            "stepMoves": KING_STEPS,
            "slideDirections": ALL_8_DIRS,
            "effectRange": _around_offsets(2),
            "movementPattern": "fanmade_queen_aura",
        }

    s = normalize_jp_text(desc)
    # まず「手動移動不可 / 手動操作不可」を除去してから真の移動不可判定を行う
    cleaned_for_static = re.sub(r"手動(?:移動|操作)(?:不可|不能|できない)", "", s)
    # 「〜を移動不可にする」など他者への言及を一部軽減
    is_truly_static = bool(
        re.search(r"(?:^|[。、\s])(?:移動不可|移動できない|動けない|移動しない|その場から動かない|不動)|この駒は(?:移動できない|動けない|移動不可)", cleaned_for_static)
    )
    # 自動移動を持つ場合は絶対に static にしない
    auto_info = _extract_auto_move_info(s)
    if auto_info is not None:
        is_truly_static = False

    can_move_anywhere = bool(
        re.search(r"どこにでも移動|どこでも移動|全マス移動|フィールド上のどこ|盤面(?:上)?のどこ|好きなマスに移動|任意のマスに移動|好きな場所に移動", s)
    )
    if can_move_anywhere:
        is_truly_static = False

    step_moves: list[dict[str, int]] = []
    slide_dirs: list[dict[str, int]] = []
    effect_range: list[dict[str, int]] = []

    # 走り移動（slideDirections）抽出
    if re.search(r"女王|女帝|クイーン|全方向.{0,6}(?:何マス|どこまで|無限|直進|進)|全方位.{0,6}(?:何マス|移動)|8方向.{0,6}何マス|八方向.{0,6}何マス", s):
        slide_dirs.extend(ALL_8_DIRS)
    if re.search(r"飛車と角|角と飛車|飛車.{0,6}角.{0,6}(?:同じ|両方|動き)", s):
        slide_dirs.extend(ALL_8_DIRS)
    if re.search(r"竜王|龍王", s):
        slide_dirs.extend(ORTHO_DIRS)
        step_moves.extend(DIAG_DIRS)
    if re.search(r"竜馬|龍馬", s):
        slide_dirs.extend(DIAG_DIRS)
        step_moves.extend(ORTHO_DIRS)
    if re.search(r"飛車|ルーク|縦横.{0,8}(?:何マス|直線|無限|進|移動)|十字方向.{0,6}(?:何マス|直線|進)|上下左右.{0,8}(?:何マス|無限|直線)", s):
        slide_dirs.extend(ORTHO_DIRS)
    if re.search(r"角行|ビショップ|斜め.{0,8}(?:何マス|無限|直線|どこまで)|斜め全方向|斜め4方向", s):
        slide_dirs.extend(DIAG_DIRS)
    if re.search(r"香車|前方に何マス|前方直線.{0,4}(?:進|移動)|前に何マス|まっすぐ進|直進する", s):
        slide_dirs.append({"dx": 0, "dy": -1})
    if re.search(r"(?:横|左右).{0,6}(?:何マス|直線|無限|端まで)", s):
        slide_dirs.extend([{"dx": -1, "dy": 0}, {"dx": 1, "dy": 0}])
    if re.search(r"(?:縦|前後|上下).{0,6}(?:何マス|直線|無限|端まで)", s):
        slide_dirs.extend([{"dx": 0, "dy": -1}, {"dx": 0, "dy": 1}])

    # ステップ・跳躍移動（stepMoves）抽出
    if re.search(r"騎馬|ナイト|チェスのナイト", s):
        step_moves.extend(CHESS_KNIGHT_STEPS)
    if re.search(r"桂馬|暴馬", s):
        step_moves.extend(KNIGHT_JP_STEPS)
    if re.search(r"飛び越え|飛び越す|ジャンプ", s) and not step_moves:
        step_moves.extend([{"dx": 0, "dy": -2}, {"dx": -1, "dy": -2}, {"dx": 1, "dy": -2}, {"dx": 0, "dy": -1}])
    if re.search(r"金将|金の動き|金と同じ", s):
        step_moves.extend(GOLD_STEPS)
    if re.search(r"銀将|銀の動き|銀と同じ", s):
        step_moves.extend(SILVER_STEPS)
    if re.search(r"王将|玉将|周囲1マス.{0,4}(?:移動|動)|8方向.{0,3}1マス|全方向.{0,3}1マス|キング", s):
        step_moves.extend(KING_STEPS)
    if re.search(r"歩兵.{0,4}(?:同じ|動き)|前1マス|1マス前進|一マス前進|前方1マス.{0,3}進", s):
        if not step_moves and not slide_dirs:
            step_moves.extend(PAWN_STEPS)
    if re.search(r"十字.{0,4}1マス|前後左右.{0,4}1マス|上下左右.{0,4}1マス", s):
        step_moves.extend(ORTHO_DIRS)
    if re.search(r"斜め.{0,4}1マス", s):
        step_moves.extend(DIAG_DIRS)
    if re.search(r"横.{0,4}1マス|左右.{0,4}1マス", s):
        step_moves.extend([{"dx": -1, "dy": 0}, {"dx": 1, "dy": 0}])
    if re.search(r"後ろ?.{0,4}1マス|前後.{0,4}1マス", s) and "前1マス" not in s:
        step_moves.extend([{"dx": 0, "dy": -1}, {"dx": 0, "dy": 1}])

    # 範囲効果（シアン表示用）
    m_ar = re.search(r"周囲\s*([0-9一二三])\s*マス", s)
    if m_ar:
        effect_range = _around_offsets(parse_jp_int(m_ar.group(1), 1))
    elif "前方直線" in s:
        effect_range = [{"dx": 0, "dy": -1}, {"dx": 0, "dy": -2}, {"dx": 0, "dy": -3}]
    elif "十字" in s:
        effect_range = [
            {"dx": 0, "dy": -1}, {"dx": 0, "dy": -2},
            {"dx": 0, "dy": 1}, {"dx": 0, "dy": 2},
            {"dx": -1, "dy": 0}, {"dx": -2, "dy": 0},
            {"dx": 1, "dy": 0}, {"dx": 2, "dy": 0},
        ]
    elif "目の前" in s or "前方1マス" in s:
        effect_range = [{"dx": 0, "dy": -1}]

    slide_dirs = _dedupe_offsets(slide_dirs)
    step_moves = _dedupe_offsets(step_moves)

    if slide_dirs or step_moves:
        is_truly_static = False

    if is_truly_static:
        return {
            "isStatic": True,
            "canMoveAnywhere": False,
            "stepMoves": [],
            "slideDirections": [],
            "effectRange": effect_range,
            "movementPattern": "static",
        }

    if can_move_anywhere:
        return {
            "isStatic": False,
            "canMoveAnywhere": True,
            "stepMoves": [],
            "slideDirections": [],
            "effectRange": effect_range,
            "movementPattern": "fanmade_anywhere",
        }

    if not step_moves and not slide_dirs:
        if auto_info and auto_info["mode"] == "forwardOnly":
            step_moves = list(PAWN_STEPS)
            pattern = "fanmade_auto_forward"
        elif auto_info:
            step_moves = list(KING_STEPS)
            pattern = "fanmade_auto_king"
        else:
            step_moves = list(GOLD_STEPS)
            pattern = "fanmade_default_gold"
    elif slide_dirs and step_moves:
        pattern = "fanmade_hybrid_slide"
    elif slide_dirs:
        pattern = "fanmade_slide"
    else:
        pattern = "fanmade_step"

    return {
        "isStatic": False,
        "canMoveAnywhere": False,
        "stepMoves": step_moves,
        "slideDirections": slide_dirs,
        "effectRange": effect_range,
        "movementPattern": pattern,
    }


_GENERIC_STOP_NAMES: set[str] = {
    "味方", "敵", "相手", "自分", "自身", "元の", "駒", "効果", "能力", "破壊",
    "無効", "攻撃", "防御", "体力", "状態", "全て", "すべて", "ランダム", "ターン",
    "マス", "盤面", "試合", "バトル", "変化", "変身", "移動", "自動", "勝利",
    "敗北", "王城", "王将", "玉将", "この", "その", "他の", "別の", "同じ", "全駒",
    "自軍", "敵軍", "自陣", "敵陣", "最初", "最後", "通常", "特殊", "無敵", "強制",
    "確率", "対象", "自身", "周囲", "前方", "後方", "左右", "上下", "直線", "斜め",
    "十字", "範囲", "全体", "半分", "最高", "最低", "最強", "最弱", "一時", "永続",
    "永", "無", "全", "敵駒", "自駒", "駒達", "以外", "以下", "以上", "以内", "未満",
    "だけ", "のみ", "回復", "生成", "召喚", "出現", "設置", "配置", "進化", "昇格",
    "死亡", "生存", "復活", "蘇生", "消滅", "反撃", "反射", "追撃", "連撃", "強化",
    "弱体", "封印", "凍結", "石化", "毒沼", "仲間", "洗脳", "魅了", "通常", "世界",
    "時間", "空間", "伝説", "名前", "数字", "文字", "効果音", "色", "形", "姿", "音",
    "光", "闇", "火", "水", "風", "土", "木", "金", "銀", "鉄", "石", "紙", "心",
    "魂", "命", "力", "技", "夢", "嘘", "真", "偽", "新", "旧", "大", "小", "超",
    "極", "神", "魔", "悪", "善", "王", "覇", "鬼", "竜", "龍", "人", "男", "女",
    "子", "犬", "猫", "鳥", "虫", "花", "草", "森", "山", "川", "海", "空", "星",
    "月", "太陽", "雷", "炎", "氷", "雪", "雨", "雲", "霧", "影", "血", "骨", "肉",
    "目", "手", "足", "口", "耳", "頭", "体", "顔", "剣", "盾", "槍", "弓", "矢",
    "刀", "斧", "槌", "杖", "鎧", "兜", "靴", "帽", "玉", "珠", "鏡", "鐘", "鍵",
    "扉", "壁", "城", "塔", "橋", "船", "車", "機", "銃", "砲", "弾", "爆", "罠",
    "毒", "呪", "炎上", "火傷", "睡眠", "混乱", "麻痺", "拘束", "行動", "耐性",
    "回避", "命中", "防御力", "攻撃力", "体力値", "ステータス", "レア", "コモン",
    "シルバー", "ゴールド", "シークレット", "ハード", "ノーマル", "アプリ", "ゲーム",
    "ステージ", "レベル", "クリア", "オーバー", "リトライ", "セーブ", "データ",
}

_WL_EXCLUDE_RE = re.compile(
    r"特殊ステージ|次の試合|召喚|強制勝利や強制敗北|強制勝利・強制敗北|"
    r"強制勝利(?:を|も)無効|敗北条件|勝利条件|敗北する前に|敗北したら|"
    r"勝利すると|勝利した時|勝った時|敗北するまで|付与する|ルール改変|"
    r"無効化|代わりに|場合|全て破壊した|すべて破壊した|惚れている|"
    r"周囲\d+マス|取れる駒が存在しない|倒さず|預言|バグで勝利|改変|"
    r"効果を持つ駒|以外の要因での敗北|異終の効果|勝敗の判定|王城を破壊|"
    r"敗北となり|勝ってしまったら|負けそうになった|敗北したとき|負けるまで|"
    r"勝利することが|勝利でき|勝つことで|負けてしまう|勝利しても|敗北しても|"
    r"敗北扱い|勝利扱い|強制敗北させ|強制勝利させ|救世の強制勝利|"
    r"全員が勝利する|五条の勝ち|五条の負け|勝ちだ|負けだ"
)

_TRANSFORM_NEG_RE = re.compile(
    r"変化(?:させ(?:る|られる)|し)(?:ない|ず|られない)|"
    r"変化.{0,12}(?:受けない|無効|効かない)|"
    r"味方に(?:したりとかは)?せず|"
    r"寝返ら(?:ない|ず)|洗脳.{0,8}(?:受けない|無効|効かない)|"
    r"操られ(?:ない|ず)|同化.{0,8}(?:受けない|無効|効かない)"
)

_VANILLA_RE = re.compile(
    r"特に(?:効果|能力)(?:は|も)?(?:ない|ありません|なし)|"
    r"(?:効果|能力)(?:は)?(?:ない|ありません|なし)[。.\s]*$|"
    r"\[データ削除済\]|"
    r"^\|\s*\?\s*\|"
)

_SOLO_SURVIVOR_RE = re.compile(
    r"(?:この駒|自身)(?:だけ|のみ)に?なると敗北|"
    r"(?:この駒|自身)だけだと敗北|"
    r"王城を除いて.{0,12}(?:この駒|自身)(?:だけ|のみ).{0,6}敗北|"
    r"(?:この駒|自身)(?:以外|を除く)(?:の(?:全ての?)?(?:味方)?駒)?が(?:すべて|全て)?破壊され(?:ると|たとき|た時).*敗北|"
    r"全滅(?:した場合|すると|した時).*敗北"
)

_COMMON_SPAWN_NAMES = (
    "怨霊", "地雷", "自爆", "歩兵", "香車", "桂馬", "銀将", "金将",
    "飛車", "角行", "機兵", "腐敗", "暴馬", "現金", "毒沼", "爆弾",
    "花畑", "使徒", "信者", "小鳥", "野菜", "鋼鎧", "邪徒", "聖徒",
    "と金", "竜王", "竜馬", "龍頭", "鬼歩",
)


def _resolve_piece_ref(
    name: str,
    self_id: str,
    self_name: str,
    off_name_to_id: dict[str, str],
    fan_name_to_id: dict[str, str],
) -> str | None:
    clean = name.strip("「」『』｢｣()（） ")
    if not clean:
        return None
    if clean in ("自身", "自分", "この駒", self_name):
        return self_id
    if clean in off_name_to_id:
        return off_name_to_id[clean]
    if clean in fan_name_to_id:
        return fan_name_to_id[clean]
    return None


def _parse_clause_target(clause: str) -> tuple[str, dict[str, Any]]:
    s = normalize_jp_text(clause)
    params: dict[str, Any] = {}
    if re.search(r"味方.{0,4}王城|自軍.{0,4}王城|自身の王城|自分の王城", s):
        return "allyKing", params
    if re.search(r"敵.{0,4}王城|相手.{0,4}王城", s):
        return "enemyKing", params
    m_around = re.search(r"周囲\s*([0-9一二三四ニ])\s*マス", s)
    if m_around:
        r = max(1, min(3, parse_jp_int(m_around.group(1), 1)))
        if "敵味方" in s or ("全て" in s and "敵" not in s and "味方" not in s):
            params["side"] = "all"
        elif re.search(r"敵.{0,10}を味方|敵駒|寝返", s):
            params["side"] = "enemy"
        elif "味方" in s or "自軍" in s:
            params["side"] = "ally"
        else:
            params["side"] = "enemy"
        m_rc = re.search(r"ランダム.{0,4}([0-9一二三ニ])体", s)
        if m_rc:
            params["randomCount"] = parse_jp_int(m_rc.group(1), 1)
        elif "ランダム" in s:
            params["randomCount"] = 1
        return f"around{r}", params
    if "前方直線" in s or "縦一列" in s or "同じ列" in s:
        params["side"] = "all" if "敵味方" in s else "enemy"
        return "forwardLine", params
    if "十字" in s or "上下左右" in s:
        params["side"] = "all" if "敵味方" in s else "enemy"
        return "orthogonal", params
    if "斜め" in s:
        params["side"] = "all" if "敵味方" in s else "enemy"
        return "diagonal", params
    if "前の" in s or "目の前" in s or "前方1マス" in s or "自分の前" in s or "正面" in s:
        return "front1", params
    if re.search(r"(?:全て|すべて|全)の?(?:味方|自駒|自軍)", s):
        return "allAllies", params
    if re.search(r"(?:全て|すべて|全)の?(?:敵|相手)", s):
        return "allEnemies", params
    if "自陣" in s:
        return "allyZone", params
    if "敵陣" in s:
        return "enemyZone", params
    if "ランダム" in s and ("味方" in s or "自軍" in s):
        return "randomAlly", params
    if "ランダム" in s:
        return "randomEnemy", params
    if re.search(r"破壊した敵|攻撃してきた|殴ってきた|倒した相手|殺した駒|攻撃した相手", s):
        return "killer", params
    if re.search(r"攻撃対象|相手駒|敵駒|敵を|相手を", s):
        return "target", params
    if re.search(r"自身|自分|この駒", s):
        return "self", params
    return "randomEnemy", params


def _detect_trigger(clause: str) -> tuple[str, dict[str, Any]] | None:
    s = normalize_jp_text(clause)
    extra: dict[str, Any] = {}
    if re.search(r"バトル開始時|試合開始時|対局開始時|戦闘開始時|開幕|ゲーム開始時", s):
        return "onBattleStart", extra
    if re.search(r"味方.{0,12}(?:破壊された|死亡した|倒された|死んだ)", s):
        return "onAllyDeath", extra
    if re.search(r"死亡時|死亡した時|破壊された時|破壊されたとき|破壊されると|破壊される時|倒された時|倒されると|死んだ時|殺された時", s):
        return "onDeath", extra
    if re.search(r"成った時|成ったとき|成ると|成り時|成った瞬間|進化した時|進化すると", s):
        return "onPromote", extra
    if re.search(r"撃破した時|撃破すると|倒した時|倒すと|破壊した時|破壊すると|殺した時", s):
        return "onKill", extra
    if re.search(r"攻撃を受け|ダメージを受け|被弾|殴られ|攻撃された", s):
        return "onDamaged", extra
    if re.search(r"移動後|移動した時|移動したとき|移動すると|移動時|踏んだ|入った時|行動時|行動後", s):
        return "onAfterMove", extra
    if re.search(r"攻撃時|攻撃した時|攻撃する時|攻撃する際|攻撃すると", s):
        return "onAttack", extra
    if re.search(r"毎ターン終了時|ターン終了時|ターン終わり|ターン終了", s):
        return "onTurnEnd", extra
    m_int = re.search(r"([0-9一二三四五六七八九十ニ]+)\s*ターン(?:に[1一]度|ごとに|ごと|毎)", s)
    if m_int:
        extra["intervalTurns"] = max(1, parse_jp_int(m_int.group(1), 2))
        return "onTurnStart", extra
    m_turn = re.search(r"([0-9一二三四五六七八九十ニ]+)\s*ターン(?:目|後|経過)", s)
    if m_turn:
        extra["triggerTurn"] = max(1, parse_jp_int(m_turn.group(1), 2))
        return "onTurnStart", extra
    if re.search(r"毎ターン|ターン開始時|ターン始め", s):
        return "onTurnStart", extra
    return None


def _semantic_fallback_ability(
    s: str,
    is_static: bool,
    piece_id: str,
    resistances: list[str],
) -> dict[str, Any]:
    """固有ギミックが汎用DSLに収まらない駒へ説明文の意味に沿った実効果を割り当てる."""
    # 防御・支援・味方保護系
    if re.search(r"守|盾|壁|傘|護|助|サポート|味方|王城|バリア|回復|癒|保護|防ぐ|軽減|身代わり|治療", s):
        return ab("onTurnEnd", "modifyStats", "around1", 1, side="ally", def_=1, temporary=True)
    # 攻撃・武器・敵妨害系
    if re.search(r"剣|刃|砲|槍|炎|雷|魔|龍|竜|斬|撃|敵|相手|戦|殺|奪|妨害|罠|爆|攻撃|破壊|倒|呪|毒|凍|石|封", s):
        if is_static:
            return ab("onTurnStart", "damageEffect", "around1", 1, side="enemy", randomCount=1, intervalTurns=2)
        return ab("onAfterMove", "damageEffect", "around1", 1, side="enemy", randomCount=1)
    # 時間・成長・移動・確率・変化系
    if re.search(r"移動|速|飛|跳|時|空間|ターン|確率|運|ランダム|成長|進化|倍|強化|変|成|強|力", s):
        return ab("onTurnStart", "modifyStats", "self", 1, intervalTurns=3, atk=1)
    # 汎用安全実効果
    if is_static:
        return ab("onTurnStart", "heal", "allyKing", 1, intervalTurns=4)
    return ab("onAfterMove", "modifyStats", "self", 1, def_=1, temporary=True)


def _match_unbracketed_piece_name(
    clause: str,
    piece_id: str,
    self_name: str,
    off_name_to_id: dict[str, str],
    fan_name_to_id: dict[str, str],
    pattern: str,
) -> str | None:
    m = re.search(pattern, clause)
    if not m:
        return None
    cand = m.group(1).strip("「」『』｢｣()（） ")
    if len(cand) < 2 or cand in _GENERIC_STOP_NAMES:
        return None
    return _resolve_piece_ref(cand, piece_id, self_name, off_name_to_id, fan_name_to_id)


def compile_fanmade_abilities(
    piece_id: str,
    name: str,
    desc: str,
    stats: dict[str, Any],
    is_static: bool,
    off_name_to_id: dict[str, str],
    fan_name_to_id: dict[str, str],
    resistances: list[str],
    force_self_destruct_on_start: bool = False,
) -> tuple[list[dict[str, Any]], str | None, bool]:
    """妄想駒の日本語説明文を構造化 abilities[] と promotesTo へコンパイルする.

    戻り値: (abilities, promotes_to_id, used_fallback)
    """
    # --- 実機検証対象駒の精密コンパイル ---
    if name == "偽死":
        return (
            [
                ab("onBattleStart", "selfDestruct", "self", 1, registerGraveyard=True),
                ab("onAllyDeath", "destroy", "killer", 1, fromGraveyard=True, consumeGraveyard=True),
                ab("onAllyDeath", "spawn", "allyZone", 1, pieceId=piece_id, fromGraveyard=True, consumeGraveyard=True),
            ],
            None,
            False,
        )
    if name == "行扉":
        return (
            [
                ab("passive", "autoMove", "self", 1, mode="random", manualDisabled=True, preferTargetKeyword="金"),
                ab("onAfterMove", "modifyStats", "around1", 1, side="all", def_=1, temporary=True),
            ],
            None,
            False,
        )
    if name == "1+1":
        ta_id = fan_name_to_id.get("田")
        abs_list = []
        if ta_id:
            abs_list.append(ab("onPromote", "transform", "self", 1, intoPieceId=ta_id, chancePercent=5))
        return abs_list, "fanmade:piece:answer_2", False
    if name == "巨花":
        return (
            [
                ab("onTurnStart", "spawn", "front1", 1, pieceId="official:piece:jibaku"),
                ab("onDamaged", "customHook", "self", 6, eventId="kyoka_6hits_strip"),
            ],
            None,
            False,
        )
    if name == "超常":
        mugen_id = fan_name_to_id.get("夢幻") or "official:piece:pawn"
        return (
            [
                ab("onTurnStart", "transform", "around2", 1, side="enemy", intoPieceId=mugen_id, newSide="self"),
                ab("onAfterMove", "transform", "around2", 1, side="enemy", intoPieceId=mugen_id, newSide="self"),
                ab("onAttack", "destroy", "target", 1),
            ],
            None,
            False,
        )
    if name == "売国":
        return (
            [
                ab("onTurnStart", "damageEffect", "self", 1, ignoreDefense=True, hitsKing=False, isSelfCost=True),
                ab("onTurnEnd", "forcePromote", "around2", 1, side="ally", excludeSelf=True),
            ],
            None,
            False,
        )
    if name == "超神":
        return (
            [
                ab("onBattleStart", "forceWin", "self", 1, oncePerRun=True),
            ],
            None,
            False,
        )

    s = normalize_jp_text(desc)
    abilities: list[dict[str, Any]] = []
    promotes_to: str | None = None

    if force_self_destruct_on_start:
        abilities.append(ab("onBattleStart", "selfDestruct", "self", 1))

    # 自動移動パッシブ
    auto_info = _extract_auto_move_info(s)
    if auto_info is not None:
        p: dict[str, Any] = {
            "mode": auto_info["mode"],
            "manualDisabled": auto_info["manualDisabled"],
        }
        if auto_info["preferTargetKeyword"]:
            p["preferTargetKeyword"] = auto_info["preferTargetKeyword"]
        abilities.append(ab("passive", "autoMove", "self", auto_info["times"], **p))

    # 文単位で先に成り先を推定しておく（turn-promote 判定で使うため）
    for m_p in re.finditer(r"(?:成ると|進化すると)?[「『]([^」』]{1,12})[」』]に(?:成る|進化)", s):
        resolved = _resolve_piece_ref(m_p.group(1), piece_id, name, off_name_to_id, fan_name_to_id)
        if resolved and resolved != piece_id:
            promotes_to = resolved
            break
    if promotes_to is None:
        for m_p2 in re.finditer(r"成ると\s*([一-龥ァ-ヶー]{2,8})に(?:なる|成る)", s):
            cand = m_p2.group(1).strip()
            if cand not in _GENERIC_STOP_NAMES:
                resolved = _resolve_piece_ref(cand, piece_id, name, off_name_to_id, fan_name_to_id)
                if resolved and resolved != piece_id:
                    promotes_to = resolved
                    break

    # 文単位分割（半角句読点は normalize_jp_text で全角化済み）
    raw_clauses = [c.strip() for c in re.split(r"[。！!？?\n]+", s) if c.strip()]
    active_trigger = "onTurnStart"
    active_tparams: dict[str, Any] = {}

    for clause in raw_clauses:
        if re.match(r"^(?:元ネタ|余談|※|注[:：]|参考|考案|出典)", clause):
            continue

        trig = _detect_trigger(clause)
        if trig is not None:
            active_trigger, active_tparams = trig

        clause_added = 0
        target_rule, tgt_params = _parse_clause_target(clause)
        base_params = dict(active_tparams)
        base_params.update(tgt_params)

        def emit(entry: dict[str, Any]) -> None:
            nonlocal clause_added
            if clause_added < 3:
                abilities.append(entry)
                clause_added += 1

        # 0. 無制限リトライ（決意 等）
        if re.search(r"無限にリトライ|リトライ(?:回数)?(?:が|を)無限", clause):
            emit(ab("passive", "unlimitedRetry", "self", 1))

        # 0.5. 王城致死回避（後回 等）
        if re.search(r"王城が致死ダメージ|王城が破壊された時.{0,12}(?:復活|生き延|耐え)", clause):
            emit(ab("onKingLethal", "customHook", "allyKing", 1, eventId="anzai_save"))

        # 1. BGM変更
        if re.search(r"BGM|ＢＧＭ|曲が変わ", clause):
            track = "bgm_override_shining_star"
            if "希望" in clause or "ヒーロー" in clause:
                track = "bgm_override_hope"
            elif "星" in clause or "マリ" in clause:
                track = "bgm_override_hoshi_mari"
            emit(ab("onBattleStart", "bgmOverride", "self", 0, trackId=track))

        # 2. 単独生存敗北・強制勝利/敗北（誤爆根絶）
        if _SOLO_SURVIVOR_RE.search(clause):
            emit(ab("passive", "loseIfOnlySurvivor", "self", 1))
        elif not _WL_EXCLUDE_RE.search(clause):
            if re.search(r"(?:この駒|自身)が(?:破壊|倒)され(?:たとき|た時|ると).{0,16}敗北", clause):
                emit(ab("onDeath", "forceLose", "self", 1))
            elif re.search(r"(?:この駒|自身)が(?:破壊|倒)され(?:たとき|た時|ると).{0,16}勝利", clause):
                emit(ab("onDeath", "forceWin", "self", 1))
            else:
                m_prob = re.search(r"(\d+)\s*/\s*(\d+)\s*の確率で(勝利|敗北)", clause)
                if m_prob:
                    num = int(m_prob.group(1))
                    denom = int(m_prob.group(2))
                    if denom > 1 and 0 < num < denom:
                        kind_wl = "forceWin" if m_prob.group(3) == "勝利" else "forceLose"
                        emit(ab(
                            active_trigger,
                            kind_wl,
                            "self",
                            1,
                            chanceNumerator=num,
                            chanceDenominator=denom,
                            **active_tparams,
                        ))

        # 3. 自死・自爆
        if re.search(r"自身(?:は|を)(?:死亡|破壊|消滅)|自刃する|自爆する|死ぬ$|破壊される$|自害する|退場する", clause):
            if not re.search(r"破壊される(?:時|とき)|死亡(?:時|した時)", clause):
                emit(ab(active_trigger, "selfDestruct", "self", 1, **active_tparams))
                if "自爆" in clause:
                    emit(ab("onDeath", "destroy", "around1", 1, side="all"))

        # 4. ダメージ効果 / 追撃 / 反撃 / 反射
        m_dmg = re.search(r"([0-9一二三四五六七八九十ニ∞]+)\s*(?:の)?(?:追加|固定|貫通)?ダメージ", clause)
        if m_dmg and not re.search(r"受けた時|受けたら|受けると|ダメージ無効|ダメージを無効|0にする|軽減|半減|食らわず|しか食らわない", clause):
            dmg_raw = m_dmg.group(1)
            dmg_val = 999 if dmg_raw == "∞" else max(1, min(9999, parse_jp_int(dmg_raw, 1)))
            dp = dict(base_params)
            if re.search(r"防御(?:力)?を?無視", clause):
                dp["ignoreDefense"] = True
            if re.search(r"回避(?:を)?無視|回避無効|必中", clause):
                dp["ignoreEvasion"] = True
            if "王城" in clause:
                dp["hitsKing"] = True
            target_use = "self" if ("自分" in clause and "与え" not in clause) else target_rule
            emit(ab(active_trigger, "damageEffect", target_use, dmg_val, **dp))
        elif re.search(r"(?:体力|HP)(?:を|が)\s*([0-9一二三四五六七八九十ニ]+)\s*(?:減らす|削る|奪う)", clause):
            m_hp_cut = re.search(r"(?:体力|HP)(?:を|が)\s*([0-9一二三四五六七八九十ニ]+)\s*(?:減らす|削る|奪う)", clause)
            cut_val = max(1, min(999, parse_jp_int(m_hp_cut.group(1), 1)))
            dp = dict(base_params)
            if re.search(r"防御(?:力)?を?無視", clause):
                dp["ignoreDefense"] = True
            emit(ab(active_trigger, "damageEffect", target_rule, cut_val, **dp))
        elif re.search(r"反撃|反射|カウンター", clause) and not re.search(r"無効|しない", clause):
            emit(ab("onDamaged", "damageEffect", "attacker", 1, ignoreDefense=True))
        elif re.search(r"(?:遠距離|周囲|前方|斜め|十字|ランダム|敵).{0,16}(?:攻撃する|攻撃できる|撃つ|殴りつけ|追撃|連撃|斬りつけ|吹き飛ば|飛ばす)", clause):
            if not re.search(r"攻撃できな|攻撃され|攻撃対象になら|攻撃しない", clause):
                dp = dict(base_params)
                if re.search(r"防御(?:力)?を?無視", clause):
                    dp["ignoreDefense"] = True
                emit(ab(active_trigger, "damageEffect", target_rule, 1, **dp))

        # 5. 破壊効果
        if re.search(r"破壊する|消滅させる|排除する|即死|道連れ|葬る|確殺|蒸発|消し去る|取り除く|撃破する|粉砕|処刑|捕食", clause):
            if not re.search(r"破壊されない|破壊された|破壊した|倒せない|倒された|倒した|破壊せず|破壊できな", clause):
                dp = dict(base_params)
                if "死亡時効果" in clause and "無効" in clause:
                    dp["suppressOnDeath"] = True
                if "破壊無効" in clause or ("耐性" in clause and "無視" in clause):
                    dp["ignoreResistances"] = True
                emit(ab(active_trigger, "destroy", target_rule, 1, **dp))

        # 5.5. 復活・蘇生
        if re.search(r"復活する|蘇生する|蘇る|生き返る|リスポーン", clause) and not re.search(r"復活できない|復活させない", clause):
            emit(ab("onDeath", "spawn", "allyZone", 1, pieceId=piece_id, maxOnBoard=2))

        # 6. 回復 / 全快
        if re.search(r"全快|全回復", clause):
            emit(ab(active_trigger, "fullHeal", target_rule if target_rule != "randomEnemy" else "self", 1, **base_params))
        else:
            m_heal = re.search(r"(?:体力|HP)(?:を|が)?\s*\+?([0-9一二三四五六七八九十ニ]+)\s*(?:回復|増)", clause)
            if m_heal or re.search(r"回復する|回復させる|修理|修復|治療|癒や", clause):
                val = max(1, min(99, parse_jp_int(m_heal.group(1), 1))) if m_heal else 1
                hp_target = target_rule if target_rule != "randomEnemy" else "self"
                hp_params = dict(base_params)
                if "上限" in clause and "超え" in clause:
                    hp_params["overMax"] = True
                emit(ab(active_trigger, "heal", hp_target, val, **hp_params))

        # 7. バフ / デバフ / 倍化 / 半減 / 行動不能・状態異常
        m_stat = re.search(
            r"(攻撃力?|防御力?|体力|HP|全ステータス|ステータス)(?:を|が|は)?\s*([+\-]?\d+|[一二三四五六七八九十ニ])?\s*"
            r"(上げ|上昇|プラス|強化|増や|増え|下げ|減少|マイナス|下が|上が|倍|半分|半減|0に|∞に)",
            clause,
        )
        if m_stat and not re.search(r"ダメージを0に|受けたダメージ|与えたダメージ|回復|無効|受けない", clause):
            stat_kw = m_stat.group(1)
            raw_num = m_stat.group(2)
            verb = m_stat.group(3)
            amt = max(1, min(99, abs(parse_jp_int(raw_num, 1)))) if raw_num else 1
            is_down = verb in ("下げ", "減少", "マイナス", "下が", "半分", "半減", "0に")
            if verb == "倍" and not raw_num:
                amt = 2
            signed = -amt if is_down else amt
            sp = dict(base_params)
            if "一時" in clause:
                sp["temporary"] = True
            if stat_kw.startswith("攻"):
                sp["atk"] = signed
            elif stat_kw.startswith("防"):
                sp["def"] = signed
            elif stat_kw.startswith("全") or stat_kw.startswith("ステ"):
                sp["atk"] = signed
                sp["def"] = signed
                sp["hp"] = signed
                if not is_down:
                    sp["maxHp"] = signed
            else:
                sp["hp"] = signed
                if not is_down:
                    sp["maxHp"] = signed
            buff_target = target_rule
            if buff_target == "randomEnemy" and not is_down:
                buff_target = "self"
            emit(ab(active_trigger, "modifyStats", buff_target, signed, **sp))
        elif re.search(r"バフ|強化する|パワーアップ|鼓舞|応援|バリア|シールド|装甲", clause):
            bt = target_rule if target_rule != "randomEnemy" else "self"
            emit(ab(active_trigger, "modifyStats", bt, 1, atk=1, def_=1, **base_params))
        elif re.search(r"デバフ|弱体化|行動(?:不能|できな)|動けな|石化|凍結|凍ら|麻痺|拘束|封印|封じ|毒|呪い|炎上|火傷|睡眠|混乱|魅了", clause):
            if not re.search(r"無効|受けない|効かない|この駒は", clause):
                emit(ab(active_trigger, "modifyStats", target_rule, -1, atk=-1, def_=-1, **base_params))

        # 8. 生成・召喚・コピー（受動由来文「〇〇から生成される」やステータス増加の「増やす」は除外）
        has_spawn_verb = bool(re.search(r"生成|召喚|生み出|出現させ|設置|配置|送り込|降臨|増やす|増える|増殖|複製|コピー|分身|呼び出|展開", clause))
        is_passive_origin = bool(re.search(r"(?:から|によって|で|に)?生成された|生成される|召喚された|が生成した", clause)) and not re.search(r"生成する|召喚する|生み出す", clause)
        is_stat_increase = bool(re.search(r"(?:体力|HP|攻撃|防御|ステータス|数|量|上限|確率|ターン|倍率).{0,8}増や", clause)) and not re.search(r"生成|召喚|生み出|出現させ|増殖|コピー|分身", clause)
        if has_spawn_verb and not is_passive_origin and not is_stat_increase and not re.search(r"生成できな|生成されな|召喚できな", clause):
            m_spawn = re.search(r"[「『]([^」』]{1,12})[」』]\s*を?(?:([0-9一二三四五ニ])(?:体|個|つ))?.{0,8}(?:生成|生み出|召喚|出現|設置|配置|送り込|降臨|呼び出)", clause)
            count = 1
            spawn_pid: str | None = None
            if m_spawn:
                cand_name = m_spawn.group(1)
                spawn_pid = _resolve_piece_ref(cand_name, piece_id, name, off_name_to_id, fan_name_to_id)
                if m_spawn.group(2):
                    count = max(1, min(5, parse_jp_int(m_spawn.group(2), 1)))
            if spawn_pid is None and re.search(r"コピー|複製|分身|増殖|増える|増やす", clause):
                spawn_pid = piece_id
            if spawn_pid is None:
                m_cnt = re.search(r"([0-9一二三四五ニ])(?:体|個|つ)", clause)
                if m_cnt:
                    count = max(1, min(5, parse_jp_int(m_cnt.group(1), 1)))
                for known in _COMMON_SPAWN_NAMES:
                    if known in clause:
                        spawn_pid = off_name_to_id.get(known) or fan_name_to_id.get(known)
                        if spawn_pid:
                            break
            if spawn_pid is None:
                spawn_pid = "official:piece:pawn"
            sp = dict(base_params)
            sp["pieceId"] = spawn_pid
            if "敵として" in clause or ("敵陣" in clause and "送り込" in clause):
                sp["side"] = "enemy"
            if spawn_pid == piece_id:
                sp["maxOnBoard"] = 4
            emit(ab(active_trigger, "spawn", target_rule if target_rule != "randomEnemy" else "around1", count, **sp))

        # 9. 変化・変身・寝返り（防御文・否定文・空パラメータを完全防止）
        if not _TRANSFORM_NEG_RE.search(clause):
            m_trans = re.search(r"[「『]([^」』]{1,12})[」』](?:\(味方\)|（味方）)?に(?:変化|変え|変身|する|戻る|戻す|なる|染める)", clause)
            has_defect = bool(re.search(r"寝返らせ|味方に(?:する|できる|引き込)|仲間に(?:する|なる)|自分の駒にする|洗脳|操る", clause))
            has_enemy_flip = bool(re.search(r"敵に(?:する|なる)|敵駒にする", clause))
            has_self_clone = bool(re.search(r"同化|同じ駒に|この駒に(?:変化|する)|自身と同じ", clause))
            has_trans_verb = bool(re.search(r"変化させ|変身させ|変化する|変身する|に戻る|に戻す", clause))

            if m_trans or has_defect or has_enemy_flip or has_self_clone or has_trans_verb:
                tp = dict(base_params)
                if m_trans:
                    resolved = _resolve_piece_ref(m_trans.group(1), piece_id, name, off_name_to_id, fan_name_to_id)
                    if resolved:
                        tp["intoPieceId"] = resolved
                if "intoPieceId" not in tp and has_self_clone:
                    tp["intoPieceId"] = "same"
                if "intoPieceId" not in tp and not has_defect and not has_enemy_flip:
                    resolved_u = _match_unbracketed_piece_name(
                        clause,
                        piece_id,
                        name,
                        off_name_to_id,
                        fan_name_to_id,
                        r"([一-龥ァ-ヶー]{2,8})に(?:変化|変身|する|なる|戻)",
                    )
                    if resolved_u:
                        tp["intoPieceId"] = resolved_u

                if has_defect:
                    tp["newSide"] = "self"
                    if "王城" not in clause:
                        tp["excludeKing"] = True
                elif has_enemy_flip:
                    tp["newSide"] = "enemy"

                # ハードガード: intoPieceId か newSide のどちらか必須
                if tp.get("intoPieceId") or tp.get("newSide"):
                    tr_target = target_rule
                    if has_defect and tr_target == "self":
                        tr_target = "randomEnemy"
                    emit(ab(active_trigger, "transform", tr_target, 1, **tp))

        # 10. 成らせる / ターン経過成り / 撃破時成り
        if re.search(r"成らせる|成らせ|進化させる|昇格させる", clause):
            emit(ab(active_trigger, "forcePromote", target_rule if target_rule != "randomEnemy" else "randomAlly", 1, **base_params))
        m_turn_promo = re.search(r"([0-9一二三四五六七八九十ニ]+)\s*ターン(?:後|目|経過).{0,10}(?:成る|進化)", clause)
        if m_turn_promo:
            tt = max(1, parse_jp_int(m_turn_promo.group(1), 2))
            if promotes_to:
                emit(ab("onTurnStart", "forcePromote", "self", 1, triggerTurn=tt))
            else:
                emit(ab("onTurnStart", "modifyStats", "self", 2, triggerTurn=tt, atk=2, def_=1, hp=2, maxHp=2))
        elif re.search(r"(?:倒した時|撃破した時|攻撃した時|ダメージを受けた時).{0,10}(?:成る|進化)", clause):
            if promotes_to:
                emit(ab(active_trigger, "forcePromote", "self", 1))
            else:
                emit(ab(active_trigger, "modifyStats", "self", 1, atk=1, def_=1, hp=1, maxHp=1))

    # 同一トリガーで forceWin と forceLose が衝突する駒を安全除外
    win_triggers = {a["trigger"] for a in abilities if a["kind"] == "forceWin"}
    lose_triggers = {a["trigger"] for a in abilities if a["kind"] == "forceLose"}
    conflict_triggers = win_triggers & lose_triggers
    if conflict_triggers:
        abilities = [
            a for a in abilities
            if not (a["trigger"] in conflict_triggers and a["kind"] in ("forceWin", "forceLose"))
        ]

    # transform 空パラメータ最終ガード
    abilities = [
        a for a in abilities
        if a["kind"] != "transform" or bool((a.get("params") or {}).get("intoPieceId") or (a.get("params") or {}).get("newSide"))
    ]

    # 重複抑制・サイズ上限ガード（1駒あたり最大8エントリ）
    deduped: list[dict[str, Any]] = []
    seen_sigs: set[tuple[str, str, str, int, str]] = set()
    for a in abilities:
        p = a.get("params") or {}
        extra_key = f"{p.get('intoPieceId','')}|{p.get('newSide','')}|{p.get('pieceId','')}|{p.get('eventId','')}"
        sig = (a["trigger"], a["kind"], a["targetRule"], a["value"], extra_key)
        if sig in seen_sigs:
            continue
        seen_sigs.add(sig)
        deduped.append(a)
        if len(deduped) >= 8:
            break

    # バニラ明記・純耐性のみでない限り、空アビリティへ意味別実効果を付与（specialLogPulse は使わない）
    used_fallback = False
    is_vanilla = bool(_VANILLA_RE.search(s))
    if not deduped and s.strip() and not is_vanilla:
        if not resistances or len(s.strip()) > 25:
            used_fallback = True
            deduped.append(_semantic_fallback_ability(s, is_static, piece_id, resistances))

    return deduped, promotes_to, used_fallback
