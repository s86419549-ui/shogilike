#!/usr/bin/env python3
"""Declarative official abilities map and fanmade movement/ability compiler."""

from __future__ import annotations

import re
from typing import Any

FULL_WIDTH_DIGITS = str.maketrans("０１２３４５６７８９", "0123456789")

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
    "一": 1, "二": 2, "三": 3, "四": 4, "五": 5,
    "六": 6, "七": 7, "八": 8, "九": 9, "十": 10,
}


def normalize_digits(text: str) -> str:
    return text.translate(FULL_WIDTH_DIGITS)


def parse_jp_int(raw: str, default: int = 1) -> int:
    s = normalize_digits(raw).strip()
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
    s = normalize_digits(desc)
    # 明確な他駒説明のみ除外する前に判定
    has_manual_disabled = bool(re.search(r"手動(?:移動|操作)(?:不可|できない|不能)", s))
    has_auto = bool(
        re.search(
            r"自動(?:で|的に)?(?:移動|動|前進|突っ込|突撃|進)|自動移動|ランダム(?:で|に)(?:移動|動|動け)|"
            r"勝手に(?:移動|動)|自動[。．.\s]|毎ターン.{0,12}(?:ランダム|自動)(?:で|に)(?:移動|動|進)|"
            r"(?:^|[。、\s])自動$",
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
    m_times = re.search(r"([0-9一二三四五])\s*回.{0,6}(?:移動|動)", s)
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

    s = normalize_digits(desc)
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


def _resolve_piece_ref(
    name: str,
    self_id: str,
    self_name: str,
    off_name_to_id: dict[str, str],
    fan_name_to_id: dict[str, str],
) -> str | None:
    clean = name.strip("「」『』()（） ")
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
    s = normalize_digits(clause)
    params: dict[str, Any] = {}
    if re.search(r"味方.{0,4}王城|自軍.{0,4}王城|自身の王城|自分の王城", s):
        return "allyKing", params
    if re.search(r"敵.{0,4}王城|相手.{0,4}王城", s):
        return "enemyKing", params
    m_around = re.search(r"周囲\s*([0-9一二三四])\s*マス", s)
    if m_around:
        r = max(1, min(3, parse_jp_int(m_around.group(1), 1)))
        if "敵味方" in s or "全て" in s and "敵" not in s and "味方" not in s:
            params["side"] = "all"
        elif "味方" in s or "自軍" in s:
            params["side"] = "ally"
        else:
            params["side"] = "enemy"
        if re.search(r"ランダム.{0,4}([0-9一二三])体", s):
            params["randomCount"] = parse_jp_int(re.search(r"ランダム.{0,4}([0-9一二三])体", s).group(1), 1)
        elif "ランダム" in s:
            params["randomCount"] = 1
        return f"around{r}", params
    if "前方直線" in s or "縦一列" in s:
        params["side"] = "all" if "敵味方" in s else "enemy"
        return "forwardLine", params
    if "十字" in s:
        params["side"] = "all" if "敵味方" in s else "enemy"
        return "orthogonal", params
    if "斜め" in s:
        params["side"] = "all" if "敵味方" in s else "enemy"
        return "diagonal", params
    if "前の" in s or "目の前" in s or "前方1マス" in s or "自分の前" in s:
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
    if re.search(r"破壊した敵|攻撃してきた|殴ってきた|倒した相手|殺した駒", s):
        return "killer", params
    if re.search(r"攻撃対象|相手駒|敵駒|敵を|相手を", s):
        return "target", params
    if re.search(r"自身|自分|この駒", s):
        return "self", params
    return "randomEnemy", params


def _detect_trigger(clause: str) -> tuple[str, dict[str, Any]] | None:
    s = normalize_digits(clause)
    extra: dict[str, Any] = {}
    if re.search(r"バトル開始時|試合開始時|対局開始時|戦闘開始時|開幕", s):
        return "onBattleStart", extra
    if re.search(r"味方.{0,12}(?:破壊された|死亡した|倒された|死んだ)", s):
        return "onAllyDeath", extra
    if re.search(r"死亡時|死亡した時|破壊された時|破壊される時|倒された時|死んだ時|殺された時", s):
        return "onDeath", extra
    if re.search(r"成った時|成ると|成り時|成った瞬間", s):
        return "onPromote", extra
    if re.search(r"撃破した時|倒した時|破壊した時|殺した時", s):
        return "onKill", extra
    if re.search(r"攻撃を受け|ダメージを受け|被弾|殴られ", s):
        return "onDamaged", extra
    if re.search(r"移動後|移動した時|移動すると|移動時|踏んだ|入った時", s):
        return "onAfterMove", extra
    if re.search(r"攻撃時|攻撃した時|攻撃する時|攻撃する際", s):
        return "onAttack", extra
    if re.search(r"毎ターン終了時|ターン終了時|ターン終わり", s):
        return "onTurnEnd", extra
    m_int = re.search(r"([0-9一二三四五六七八九十]+)\s*ターン(?:に[1一]度|ごと|毎)", s)
    if m_int:
        extra["intervalTurns"] = max(1, parse_jp_int(m_int.group(1), 2))
        return "onTurnStart", extra
    m_turn = re.search(r"([0-9一二三四五六七八九十]+)\s*ターン(?:目|後)", s)
    if m_turn:
        extra["triggerTurn"] = max(1, parse_jp_int(m_turn.group(1), 2))
        return "onTurnStart", extra
    if re.search(r"毎ターン|ターン開始時|ターン始め", s):
        return "onTurnStart", extra
    return None


def compile_fanmade_abilities(
    piece_id: str,
    name: str,
    desc: str,
    stats: dict[str, Any],
    is_static: bool,
    off_name_to_id: dict[str, str],
    fan_name_to_id: dict[str, str],
    resistances: list[str],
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

    s = normalize_digits(desc)
    abilities: list[dict[str, Any]] = []
    promotes_to: str | None = None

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

    # 文単位分割（元ネタ・余談の雑談文はスキップ）
    raw_clauses = [c.strip() for c in re.split(r"[。！!？?\n]+", s) if c.strip()]
    active_trigger = "onTurnStart"
    active_tparams: dict[str, Any] = {}

    for clause in raw_clauses:
        if re.match(r"^(?:元ネタ|余談|※|注[:：]|参考|考案|出典)", clause):
            continue

        trig = _detect_trigger(clause)
        if trig is not None:
            active_trigger, active_tparams = trig

        # 複数行動を順に抽出
        target_rule, tgt_params = _parse_clause_target(clause)
        base_params = dict(active_tparams)
        base_params.update(tgt_params)

        # 1. BGM変更
        if re.search(r"BGM|ＢＧＭ|曲が変わ", clause):
            track = "bgm_override_shining_star"
            if "希望" in clause or "ヒーロー" in clause:
                track = "bgm_override_hope"
            elif "星" in clause or "マリ" in clause:
                track = "bgm_override_hoshi_mari"
            abilities.append(ab("onBattleStart", "bgmOverride", "self", 0, trackId=track))
            continue

        # 2. 強制勝利 / 敗北
        if re.search(r"強制勝利|勝利する|勝利となる", clause):
            abilities.append(ab(active_trigger, "forceWin", "self", 1, **active_tparams))
            continue
        if re.search(r"敗北となる|強制敗北|敗北する", clause) and "全滅" not in clause:
            abilities.append(ab(active_trigger, "forceLose", "self", 1, **active_tparams))
            continue
        if "全滅した場合、敗北" in clause or "全滅すると敗北" in clause:
            abilities.append(ab("passive", "loseIfOnlySurvivor", "self", 1))
            continue

        # 3. 自死・自爆
        if re.search(r"自身(?:は|を)(?:死亡|破壊|消滅)|自刃する|自爆する|死ぬ$|破壊される$", clause):
            abilities.append(ab(active_trigger, "selfDestruct", "self", 1, **active_tparams))
            if "自爆" in clause and "破壊" in clause:
                abilities.append(ab("onDeath", "destroy", "around1", 1, side="all"))
            continue

        # 4. ダメージ効果
        m_dmg = re.search(r"([0-9一二三四五六七八九十∞]+)\s*(?:の)?ダメージ", clause)
        if m_dmg and not re.search(r"受けた時|受けたら|受けると|無効|0にする", clause):
            dmg_raw = m_dmg.group(1)
            dmg_val = 999 if dmg_raw == "∞" else max(1, min(9999, parse_jp_int(dmg_raw, 1)))
            dp = dict(base_params)
            if "防御無視" in clause or "防御を無視" in clause or "防御力を無視" in clause:
                dp["ignoreDefense"] = True
            if "王城" in clause:
                dp["hitsKing"] = True
            if "自分" in clause and "与え" not in clause:
                target_use = "self"
            else:
                target_use = target_rule
            abilities.append(ab(active_trigger, "damageEffect", target_use, dmg_val, **dp))
            continue

        # 5. 破壊効果
        if re.search(r"破壊する|消滅させる|排除する|即死|道連れ|葬る", clause) and "破壊されない" not in clause and "破壊された時" not in clause:
            dp = dict(base_params)
            if "死亡時効果" in clause and "無効" in clause:
                dp["suppressOnDeath"] = True
            if "破壊無効" in clause or "耐性" in clause and "無視" in clause:
                dp["ignoreResistances"] = True
            abilities.append(ab(active_trigger, "destroy", target_rule, 1, **dp))
            continue

        # 6. 回復 / 全快
        if re.search(r"全快|全回復", clause):
            abilities.append(ab(active_trigger, "fullHeal", target_rule if target_rule != "randomEnemy" else "self", 1, **base_params))
            continue
        m_heal = re.search(r"(?:体力|HP)(?:を|が)?\s*\+?([0-9一二三四五六七八九十]+)\s*(?:回復|増)", clause)
        if m_heal or "回復する" in clause or "回復させる" in clause:
            val = max(1, min(99, parse_jp_int(m_heal.group(1), 1))) if m_heal else 1
            hp_target = target_rule if target_rule != "randomEnemy" else "self"
            hp_params = dict(base_params)
            if "上限" in clause and "超え" in clause:
                hp_params["overMax"] = True
            abilities.append(ab(active_trigger, "heal", hp_target, val, **hp_params))
            continue

        # 7. バフ / デバフ
        m_stat = re.search(r"(攻撃力?|防御力?|体力|HP|全ステータス)(?:を|が)?\s*([+\-]?\d+|[一二三四五])\s*(?:上げ|上昇|プラス|下げ|減少|マイナス|下が|上が)", clause)
        if m_stat:
            stat_kw = m_stat.group(1)
            raw_num = m_stat.group(2)
            amt = max(1, min(99, abs(parse_jp_int(raw_num, 1))))
            is_down = bool(re.search(r"下げ|減少|マイナス|下が|-", clause[m_stat.start():m_stat.end() + 4]))
            signed = -amt if is_down else amt
            sp = dict(base_params)
            if "一時" in clause:
                sp["temporary"] = True
            if stat_kw.startswith("攻"):
                sp["atk"] = signed
            elif stat_kw.startswith("防"):
                sp["def"] = signed
            elif stat_kw.startswith("全"):
                sp["atk"] = signed
                sp["def"] = signed
                sp["hp"] = signed
                sp["maxHp"] = signed
            else:
                sp["hp"] = signed
                if not is_down:
                    sp["maxHp"] = signed
            buff_target = target_rule
            if buff_target == "randomEnemy" and not is_down:
                buff_target = "self"
            abilities.append(ab(active_trigger, "modifyStats", buff_target, signed, **sp))
            continue

        # 8. 生成・召喚
        m_spawn = re.search(r"[「『]([^」』]{1,12})[」』]\s*を?(?:([0-9一二三四五])(?:体|個|つ))?.{0,6}(?:生成|生み出|召喚|出現|設置|配置|送り込|降臨)", clause)
        if m_spawn or re.search(r"生成する|召喚する|生み出す|出現させる|設置する", clause):
            count = 1
            spawn_pid = "official:piece:pawn"
            if m_spawn:
                cand_name = m_spawn.group(1)
                resolved = _resolve_piece_ref(cand_name, piece_id, name, off_name_to_id, fan_name_to_id)
                if resolved:
                    spawn_pid = resolved
                if m_spawn.group(2):
                    count = max(1, min(5, parse_jp_int(m_spawn.group(2), 1)))
            else:
                m_cnt = re.search(r"([0-9一二三四五])(?:体|個|つ)", clause)
                if m_cnt:
                    count = max(1, min(5, parse_jp_int(m_cnt.group(1), 1)))
                for known in ("怨霊", "地雷", "自爆", "歩兵", "香車", "桂馬", "銀将", "金将", "飛車", "角行", "機兵", "腐敗", "暴馬", "現金", "毒沼", "爆弾", "花畑"):
                    if known in clause and known in off_name_to_id:
                        spawn_pid = off_name_to_id[known]
                        break
            sp = dict(base_params)
            sp["pieceId"] = spawn_pid
            if "敵として" in clause or "敵陣" in clause and "送り込" in clause:
                sp["side"] = "enemy"
            abilities.append(ab(active_trigger, "spawn", target_rule if target_rule != "randomEnemy" else "around1", count, **sp))
            continue

        # 9. 変化・寝返り
        m_trans = re.search(r"[「『]([^」』]{1,12})[」』](?:（味方）|\(味方\))?に(?:変化|変え|変身|する|戻る|戻す)", clause)
        if m_trans or re.search(r"寝返らせ|味方に(?:する|できる)|変化させ", clause):
            tp = dict(base_params)
            if m_trans:
                resolved = _resolve_piece_ref(m_trans.group(1), piece_id, name, off_name_to_id, fan_name_to_id)
                if resolved:
                    tp["intoPieceId"] = resolved
            if "味方に" in clause or "寝返" in clause:
                tp["newSide"] = "self"
            elif "敵に" in clause:
                tp["newSide"] = "enemy"
            abilities.append(ab(active_trigger, "transform", target_rule, 1, **tp))
            continue

        # 10. 成らせる / 成り先推定
        if "成らせる" in clause or "成らせ" in clause:
            abilities.append(ab(active_trigger, "forcePromote", target_rule if target_rule != "randomEnemy" else "randomAlly", 1, **base_params))
            continue
        m_promo = re.search(r"[「『]([^」』]{1,12})[」』]に成る", clause)
        if m_promo and promotes_to is None:
            resolved = _resolve_piece_ref(m_promo.group(1), piece_id, name, off_name_to_id, fan_name_to_id)
            if resolved and resolved != piece_id:
                promotes_to = resolved

    # 重複抑制・サイズ上限ガード（1駒あたり最大8エントリ）
    deduped: list[dict[str, Any]] = []
    seen_sigs: set[tuple[str, str, str, int]] = set()
    for a in abilities:
        sig = (a["trigger"], a["kind"], a["targetRule"], a["value"])
        if sig in seen_sigs:
            continue
        seen_sigs.add(sig)
        deduped.append(a)
        if len(deduped) >= 8:
            break

    used_fallback = False
    if not deduped and not resistances and desc.strip():
        # 完全無反応を防止する安全フォールバック
        used_fallback = True
        fb_trigger = "onTurnStart" if is_static else "onAfterMove"
        deduped.append(
            ab(fb_trigger, "specialLogPulse", "self", 1, intervalTurns=2)
        )

    return deduped, promotes_to, used_fallback
