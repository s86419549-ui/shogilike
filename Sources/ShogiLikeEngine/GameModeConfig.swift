import Foundation

public enum Difficulty: String, Codable, CaseIterable, Sendable {
    case normal
    case hard

    public var displayName: String {
        self == .normal ? "ノーマル" : "ハード"
    }
}

public enum StagePackID: String, Codable, CaseIterable, Sendable, Identifiable {
    case official
    case fanmadeOfficialOnly = "fanmade_official_only"
    case fanmadeHighDiff = "fanmade_high_diff"
    case fanmadeChallenge = "fanmade_challenge"
    case fanmadeAdventure = "fanmade_adventure"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .official: return "公式ステージ"
        case .fanmadeOfficialOnly: return "妄想（公式駒縛り）"
        case .fanmadeHighDiff: return "妄想（高難易度版）"
        case .fanmadeChallenge: return "妄想（極限・19筋）"
        case .fanmadeAdventure: return "妄想（アドベンチャー）"
        }
    }

    public var isFanmade: Bool {
        self != .official
    }
}

/// モード・難易度・裏フラグ・妄想切替を管理する設定構造体。
/// シークレットフラグとハード/裏フラグの排他制御を強制する。
public struct GameModeConfig: Equatable, Codable, Sendable {
    public var difficulty: Difficulty
    /// 裏フラグ①: 敵王城の HP がレベルに応じて増加する
    public var backFlagEnemyCastleHP: Bool
    /// 裏フラグ②: 自軍王城の HP が持ち越しになる（初期 HP 10）
    public var backFlagPlayerCastleCarryOver: Bool
    /// タイトル画面「シークレットを出す」（ハード/裏とは排他制御）
    public var enableSecretDraft: Bool
    /// トップシークレット: 敵専用駒使用可能モード
    public var enableEnemyOnlyPool: Bool
    /// 妄想駒をドラフトプールに含める
    public var includeFanmadePieces: Bool
    /// 使用するステージパック
    public var stagePack: StagePackID

    public init(
        difficulty: Difficulty = .normal,
        backFlagEnemyCastleHP: Bool = false,
        backFlagPlayerCastleCarryOver: Bool = false,
        enableSecretDraft: Bool = false,
        enableEnemyOnlyPool: Bool = false,
        includeFanmadePieces: Bool = false,
        stagePack: StagePackID = .official
    ) {
        self.difficulty = difficulty
        self.backFlagEnemyCastleHP = backFlagEnemyCastleHP
        self.backFlagPlayerCastleCarryOver = backFlagPlayerCastleCarryOver
        self.enableSecretDraft = enableSecretDraft
        self.enableEnemyOnlyPool = enableEnemyOnlyPool
        self.includeFanmadePieces = includeFanmadePieces
        self.stagePack = stagePack
        normalizeExclusivity()
    }

    /// 両方の裏フラグが ON の場合に裏モード（Lv17「終末」解禁）となる。
    public var isBackMode: Bool {
        backFlagEnemyCastleHP && backFlagPlayerCastleCarryOver
    }

    /// いずれかの裏フラグが ON の場合はシークレット排出不可。
    public var hasAnyBackFlag: Bool {
        backFlagEnemyCastleHP || backFlagPlayerCastleCarryOver
    }

    /// ハードモード時は通常ゴールドレアを抽選除外する。
    public var allowsGold: Bool {
        difficulty == .normal
    }

    /// ハードまたは裏モードでは上級コモン・上級シルバーを解禁する。
    public var allowsAdvanced: Bool {
        difficulty == .hard || isBackMode
    }

    /// 公式ステージの最終レベル（表16 / 裏17）。
    public var maxOfficialLevel: Int {
        isBackMode ? 17 : 16
    }

    /// モードラベル（UI 表示用）。
    public var modeLabel: String {
        let frontBack = isBackMode ? "裏" : "表"
        let diff = difficulty.displayName
        var extras: [String] = []
        if enableSecretDraft { extras.append("シークレット") }
        if enableEnemyOnlyPool { extras.append("敵専用") }
        if includeFanmadePieces || stagePack.isFanmade { extras.append("妄想") }
        if extras.isEmpty {
            return "\(frontBack)\(diff)"
        }
        return "\(frontBack)\(diff) [\(extras.joined(separator: "/"))]"
    }

    /// シークレットとハード・裏フラグの排他制御を正規化する。
    public mutating func normalizeExclusivity() {
        if difficulty == .hard || hasAnyBackFlag {
            enableSecretDraft = false
        }
    }

    /// 「シークレットを出す」を ON にする場合はハード・裏フラグを解除する。
    public mutating func setSecretDraft(_ enabled: Bool) {
        if enabled {
            difficulty = .normal
            backFlagEnemyCastleHP = false
            backFlagPlayerCastleCarryOver = false
            enableSecretDraft = true
        } else {
            enableSecretDraft = false
        }
    }
}
