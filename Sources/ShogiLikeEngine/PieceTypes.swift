import Foundation

public struct GridOffset: Equatable, Hashable, Codable, Sendable {
    public let dx: Int
    public let dy: Int

    public init(_ dx: Int, _ dy: Int) {
        self.dx = dx
        self.dy = dy
    }

    public init(dx: Int, dy: Int) {
        self.dx = dx
        self.dy = dy
    }
}

public enum Side: String, Codable, Sendable {
    case player
    case enemy

    public var opposite: Side {
        self == .player ? .enemy : .player
    }
}

public enum SourceNamespace: String, Codable, CaseIterable, Sendable {
    case official
    case fanmade
}

public enum PieceRarity: String, Codable, CaseIterable, Sendable {
    case common
    case silver
    case gold
    case secret
    case specialColor = "special_color"

    public var displayName: String {
        switch self {
        case .common: return "コモン"
        case .silver: return "シルバー"
        case .gold: return "ゴールド"
        case .secret: return "シークレット"
        case .specialColor: return "専用色"
        }
    }
}

public enum PieceTier: String, Codable, CaseIterable, Sendable {
    case normal
    case advanced
    case enemyOnly = "enemy_only"
    case derived
    case system
}

public enum PieceAcquisition: String, Codable, CaseIterable, Sendable {
    case pickable
    case promoted
    case derived
    case enemyOnly = "enemy_only"
    case special
    case unobtainable
}

public enum SupportTier: String, Codable, CaseIterable, Sendable {
    case tierA = "A"
    case tierB = "B"
    case tierC = "C"
}

/// `ダメージ無効` 等の無限表記設定（`docs/09`, `docs/15` 準拠）。
/// デフォルトは実機録画準拠の `∞`、アプリ版 Wiki 表記は `-`。
public enum InfinityNotation: String, Codable, CaseIterable, Sendable {
    case infinity
    case hyphen

    public var displayName: String {
        self == .infinity ? "∞" : "-"
    }
}

/// `docs/04_ABILITY_ENGINE_SPEC.md` 準拠の耐性・隠し能力フラグ。
public struct ResistanceFlags: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let damageImmune        = ResistanceFlags(rawValue: 1 << 0)
    public static let destroyImmune       = ResistanceFlags(rawValue: 1 << 1)
    public static let transformImmune     = ResistanceFlags(rawValue: 1 << 2)
    public static let effectImmune        = ResistanceFlags(rawValue: 1 << 3)
    public static let ignoreDefenseImmune = ResistanceFlags(rawValue: 1 << 4)
    public static let ignoreEvasion       = ResistanceFlags(rawValue: 1 << 5)
    public static let suppressOnDeath     = ResistanceFlags(rawValue: 1 << 6)
    public static let promoteImmune       = ResistanceFlags(rawValue: 1 << 7)
    public static let guts                = ResistanceFlags(rawValue: 1 << 8)
    public static let evasion             = ResistanceFlags(rawValue: 1 << 9)
    public static let aiMisread           = ResistanceFlags(rawValue: 1 << 10)
    public static let aiHidden            = ResistanceFlags(rawValue: 1 << 11)
    public static let manualAttackBlocked = ResistanceFlags(rawValue: 1 << 12)
    public static let autoMoveHate        = ResistanceFlags(rawValue: 1 << 13)
    public static let ignoreDefAndRes     = ResistanceFlags(rawValue: 1 << 14)
    public static let ignoreDefense       = ResistanceFlags(rawValue: 1 << 15)

    public static func fromTag(_ tag: String) -> ResistanceFlags? {
        switch tag {
        case "damageImmune": return .damageImmune
        case "destroyImmune": return .destroyImmune
        case "transformImmune": return .transformImmune
        case "effectImmune": return .effectImmune
        case "ignoreDefenseImmune": return .ignoreDefenseImmune
        case "ignoreEvasion": return .ignoreEvasion
        case "suppressOnDeath": return .suppressOnDeath
        case "promoteImmune": return .promoteImmune
        case "guts": return .guts
        case "evasion": return .evasion
        case "aiMisread": return .aiMisread
        case "aiHidden": return .aiHidden
        case "manualAttackBlocked": return .manualAttackBlocked
        case "autoMoveHate": return .autoMoveHate
        case "ignoreDefAndRes": return .ignoreDefAndRes
        case "ignoreDefense": return .ignoreDefense
        default: return nil
        }
    }

    public static func fromTags(_ tags: [String]) -> (flags: ResistanceFlags, unknown: [String]) {
        var result: ResistanceFlags = []
        var unknown: [String] = []
        for tag in tags {
            if let flag = fromTag(tag) {
                result.insert(flag)
            } else {
                unknown.append(tag)
            }
        }
        return (result, unknown)
    }

    public var badgeLabels: [String] {
        var labels: [String] = []
        if contains(.damageImmune) && contains(.effectImmune) {
            labels.append("完全無敵")
        } else {
            if contains(.damageImmune) { labels.append("ダメ無効") }
            if contains(.effectImmune) { labels.append("効果無効") }
        }
        if contains(.ignoreDefAndRes) { labels.append("耐性無視") }
        if contains(.destroyImmune) { labels.append("破壊無効") }
        if contains(.transformImmune) { labels.append("変化無効") }
        if contains(.guts) { labels.append("食いしばり") }
        if contains(.evasion) { labels.append("回避") }
        if contains(.autoMoveHate) { labels.append("ヘイト") }
        if contains(.aiHidden) { labels.append("AI隠蔽") }
        if contains(.aiMisread) { labels.append("AI誤認") }
        if contains(.manualAttackBlocked) { labels.append("手動不可") }
        if contains(.suppressOnDeath) { labels.append("死亡封じ") }
        return labels
    }

    public func isTrulyInvincible(hpIsInfinity: Bool) -> Bool {
        (contains(.damageImmune) || hpIsInfinity) && contains(.effectImmune)
    }
}

public struct PieceStatsDTO: Codable, Equatable, Sendable {
    public let atk: Int
    public let def: Int
    public let hp: Int
    public let atkIsInfinity: Bool
    public let defIsInfinity: Bool
    public let hpIsInfinity: Bool

    public init(
        atk: Int,
        def: Int,
        hp: Int,
        atkIsInfinity: Bool = false,
        defIsInfinity: Bool = false,
        hpIsInfinity: Bool = false
    ) {
        self.atk = atk
        self.def = def
        self.hp = hp
        self.atkIsInfinity = atkIsInfinity
        self.defIsInfinity = defIsInfinity
        self.hpIsInfinity = hpIsInfinity
    }
}

public struct AbilityEntryDTO: Codable, Equatable, Sendable {
    public let trigger: String
    public let kind: String
    public let targetRule: String
    public let value: Int
    public let params: [String: String]?

    public init(
        trigger: String,
        kind: String,
        targetRule: String,
        value: Int,
        params: [String: String]? = nil
    ) {
        self.trigger = trigger
        self.kind = kind
        self.targetRule = targetRule
        self.value = value
        self.params = params
    }

    enum CodingKeys: String, CodingKey {
        case trigger, kind, targetRule, value, params
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.trigger = try c.decode(String.self, forKey: .trigger)
        self.kind = try c.decode(String.self, forKey: .kind)
        self.targetRule = try c.decode(String.self, forKey: .targetRule)
        self.value = try c.decodeIfPresent(Int.self, forKey: .value) ?? 0
        if let raw = try? c.decode([String: JSONScalar].self, forKey: .params) {
            self.params = raw.mapValues { $0.stringValue }
        } else {
            self.params = nil
        }
    }

    public func stringParam(_ key: String) -> String? {
        params?[key]
    }

    public func intParam(_ key: String) -> Int? {
        guard let raw = params?[key] else { return nil }
        return Int(raw)
    }

    public func boolParam(_ key: String) -> Bool {
        guard let raw = params?[key]?.lowercased() else { return false }
        return raw == "true" || raw == "1" || raw == "yes"
    }
}

public enum JSONScalar: Codable, Equatable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)

    public var stringValue: String {
        switch self {
        case .string(let s): return s
        case .int(let i): return String(i)
        case .double(let d): return String(d)
        case .bool(let b): return b ? "true" : "false"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let i = try? c.decode(Int.self) { self = .int(i) }
        else if let d = try? c.decode(Double.self) { self = .double(d) }
        else { self = .string(try c.decode(String.self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .int(let i): try c.encode(i)
        case .double(let d): try c.encode(d)
        case .bool(let b): try c.encode(b)
        }
    }
}

public struct PieceDefinition: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    /// ShogiModPack の標準 10 駒 ID（hybrid.vanilla_overhaul 等と一致）
    public let modPieceId: String
    public let displayName: String
    public let shortLabel: String
    public let atk: Int
    public let def: Int
    public let hp: Int
    public let isKing: Bool
    public let isStatic: Bool
    public let moves: [GridOffset]
    public let abilityText: String
    public let isDraftable: Bool

    // Phase 1 拡張メタデータ
    public let source: SourceNamespace
    public let rarity: PieceRarity
    public let specialColor: String?
    public let tier: PieceTier
    public let acquisition: PieceAcquisition
    public let supportTier: SupportTier
    public let appExclusive: Bool
    public let atkIsInfinity: Bool
    public let defIsInfinity: Bool
    public let hpIsInfinity: Bool
    public let slideDirections: [GridOffset]
    public let effectRange: [GridOffset]
    public let canMoveAnywhere: Bool
    public let promotesTo: String?
    public let promotionChain: [String]
    public let promoteCausesDeath: Bool
    public let resistances: ResistanceFlags
    public let abilities: [AbilityEntryDTO]
    public let vfxProfile: String?
    public let bgmOverride: String?
    public let notes: String?
    public let origin: String?

    public init(
        id: String,
        modPieceId: String,
        displayName: String,
        shortLabel: String,
        atk: Int,
        def: Int,
        hp: Int,
        isKing: Bool = false,
        isStatic: Bool = false,
        moves: [GridOffset],
        abilityText: String,
        isDraftable: Bool = true,
        source: SourceNamespace = .official,
        rarity: PieceRarity = .common,
        specialColor: String? = nil,
        tier: PieceTier = .normal,
        acquisition: PieceAcquisition = .pickable,
        supportTier: SupportTier = .tierA,
        appExclusive: Bool = false,
        atkIsInfinity: Bool = false,
        defIsInfinity: Bool = false,
        hpIsInfinity: Bool = false,
        slideDirections: [GridOffset] = [],
        effectRange: [GridOffset] = [],
        canMoveAnywhere: Bool = false,
        promotesTo: String? = nil,
        promotionChain: [String] = [],
        promoteCausesDeath: Bool = false,
        resistances: ResistanceFlags = [],
        abilities: [AbilityEntryDTO] = [],
        vfxProfile: String? = nil,
        bgmOverride: String? = nil,
        notes: String? = nil,
        origin: String? = nil
    ) {
        self.id = id
        self.modPieceId = modPieceId
        self.displayName = displayName
        self.shortLabel = shortLabel
        self.atk = atk
        self.def = def
        self.hp = hp
        self.isKing = isKing
        self.isStatic = isStatic
        self.moves = moves
        self.abilityText = abilityText
        self.isDraftable = isDraftable
        self.source = source
        self.rarity = rarity
        self.specialColor = specialColor
        self.tier = tier
        self.acquisition = acquisition
        self.supportTier = supportTier
        self.appExclusive = appExclusive
        self.atkIsInfinity = atkIsInfinity
        self.defIsInfinity = defIsInfinity
        self.hpIsInfinity = hpIsInfinity
        self.slideDirections = slideDirections
        self.effectRange = effectRange
        self.canMoveAnywhere = canMoveAnywhere
        self.promotesTo = promotesTo
        self.promotionChain = promotionChain
        self.promoteCausesDeath = promoteCausesDeath
        self.resistances = resistances
        self.abilities = abilities
        self.vfxProfile = vfxProfile
        self.bgmOverride = bgmOverride
        self.notes = notes
        self.origin = origin
    }

    public var isTrulyInvincible: Bool {
        resistances.isTrulyInvincible(hpIsInfinity: hpIsInfinity)
    }

    public var displayATK: String {
        atkIsInfinity ? "∞" : "\(atk)"
    }

    public var displayDEF: String {
        defIsInfinity ? "∞" : "\(def)"
    }

    public var displayHP: String {
        displayHP(notation: .infinity)
    }

    public func displayHP(notation: InfinityNotation) -> String {
        if resistances.contains(.damageImmune) {
            return notation.displayName
        }
        return hpIsInfinity ? "∞" : "\(hp)"
    }

    public static let validBGMSlots: Set<String> = [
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
        "bgm_credits"
    ]

    public var hasActiveTargetAbility: Bool {
        abilities.contains { $0.trigger == "onActiveTarget" }
    }

    public var loseIfOnlySurvivor: Bool {
        abilities.contains { $0.trigger == "passive" && $0.kind == "loseIfOnlySurvivor" }
    }

    public var isStepOnTrap: Bool {
        abilities.contains { $0.trigger == "onStepOn" }
    }

    public var grantsUnlimitedRetry: Bool {
        abilities.contains { $0.kind == "unlimitedRetry" }
    }

    /// 手動移動・操作が禁止されている駒かどうか（自動駒は自動フェーズでは `moves`/`slideDirections` で移動する）。
    public var isManualMoveDisabled: Bool {
        if abilities.contains(where: { $0.kind == "autoMove" && $0.boolParam("manualDisabled") }) {
            return true
        }
        if hasActiveTargetAbility {
            return false
        }
        return isStatic && moves.isEmpty && slideDirections.isEmpty && !canMoveAnywhere
    }

    /// 歩兵を除く本将棋の駒（真の将棋駒含む）。`聖龍`・`神龍` の相性判定に使用する。
    public var isHonshogiNonPawn: Bool {
        let targetIds: Set<String> = [
            "official:piece:lance",
            "official:piece:knight",
            "official:piece:silver",
            "official:piece:gold",
            "official:piece:bishop",
            "official:piece:rook",
            "official:piece:horse",
            "official:piece:dragon",
            "official:piece:true_lance",
            "official:piece:true_knight",
            "official:piece:true_silver",
            "official:piece:true_gold",
            "official:piece:true_bishop",
            "official:piece:true_rook",
            "official:piece:true_horse",
            "official:piece:true_dragon"
        ]
        return targetIds.contains(id)
    }

    public static func makeShortLabel(from name: String) -> String {
        if name.count == 2 {
            let chars = Array(name)
            return "\(chars[0])\n\(chars[1])"
        }
        return name
    }
}

/// 既存コードおよび Mod テストとの後方互換ファサード。
public enum PieceCatalog {
    public static var all: [PieceDefinition] {
        PieceRepository.shared.officialPieces
    }

    public static var byId: [String: PieceDefinition] {
        PieceRepository.shared.officialById
    }

    public static var draftPool: [PieceDefinition] {
        PieceRepository.shared.draftPool(for: GameModeConfig(), completedLevel: 6, pickIndex: 1)
    }

    public static func definition(for id: String) -> PieceDefinition {
        PieceRepository.shared.definition(for: id)
    }
}
