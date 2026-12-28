import Foundation

public struct BoardPos: Equatable, Hashable, Codable, Sendable {
    public let x: Int
    public let y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }
}

public struct PieceInstance: Identifiable, Equatable, Codable, Sendable {
    public let uid: Int
    public var definitionId: String
    public var modPieceId: String
    public var side: Side
    public var pos: BoardPos
    public var atk: Int
    public var def: Int
    public var hp: Int
    public var maxHP: Int
    public var atkIsInfinity: Bool
    public var defIsInfinity: Bool
    public var hpIsInfinity: Bool
    public var resistances: ResistanceFlags
    public var promoted: Bool
    public var customState: [String: String]

    public var id: Int { uid }

    public var definition: PieceDefinition {
        PieceRepository.shared.definition(for: definitionId)
    }

    public init(
        uid: Int,
        definition: PieceDefinition,
        side: Side,
        pos: BoardPos,
        promoted: Bool = false
    ) {
        self.uid = uid
        self.definitionId = definition.id
        self.modPieceId = definition.modPieceId
        self.side = side
        self.pos = pos
        self.atk = definition.atk
        self.def = definition.def
        let safeHP = definition.hpIsInfinity ? definition.hp : max(1, definition.hp)
        self.hp = safeHP
        self.maxHP = safeHP
        self.atkIsInfinity = definition.atkIsInfinity
        self.defIsInfinity = definition.defIsInfinity
        self.hpIsInfinity = definition.hpIsInfinity
        self.resistances = definition.resistances
        self.promoted = promoted
        self.customState = [:]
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

    /// 成り駒（赤文字描画）かどうか。
    public var isPromotedRedText: Bool {
        promoted || definition.acquisition == .promoted
    }

    /// 成り・変化時にステータスと耐性を新定義へ完全置換する（旧ステータスを引き継がない）。
    public mutating func replaceDefinition(_ newDef: PieceDefinition, markPromoted: Bool) {
        self.definitionId = newDef.id
        self.modPieceId = newDef.modPieceId
        self.atk = newDef.atk
        self.def = newDef.def
        let safeHP = newDef.hpIsInfinity ? newDef.hp : max(1, newDef.hp)
        self.hp = safeHP
        self.maxHP = safeHP
        self.atkIsInfinity = newDef.atkIsInfinity
        self.defIsInfinity = newDef.defIsInfinity
        self.hpIsInfinity = newDef.hpIsInfinity
        self.resistances = newDef.resistances
        self.promoted = markPromoted
    }

    public var statusBadges: [String] {
        var badges = resistances.badgeLabels
        let custom: [String] = customState.sorted(by: { $0.key < $1.key }).compactMap { (pair: (key: String, value: String)) -> String? in
            if pair.key.hasPrefix("_") { return nil }
            if pair.value == "0" || pair.value.isEmpty { return nil }
            return "\(pair.key):\(pair.value)"
        }
        badges.append(contentsOf: custom)
        return badges
    }
}

public struct TileStatus: Equatable, Codable, Sendable {
    public let name: String
    public var turnsRemaining: Int

    public init(name: String, turnsRemaining: Int) {
        self.name = name
        self.turnsRemaining = turnsRemaining
    }
}

public struct BoardState: Equatable, Codable, Sendable {
    public var width: Int
    public var height: Int
    public var pieces: [PieceInstance]
    public var tileStatuses: [String: TileStatus]
    public var fieldEffects: [String: String]
    public var nextUID: Int

    public init(width: Int = 5, height: Int = 5) {
        self.width = max(3, width)
        self.height = max(3, height)
        self.pieces = []
        self.tileStatuses = [:]
        self.fieldEffects = [:]
        self.nextUID = 1
    }

    public func isInside(_ pos: BoardPos) -> Bool {
        pos.x >= 0 && pos.x < width && pos.y >= 0 && pos.y < height
    }

    public func piece(at pos: BoardPos) -> PieceInstance? {
        pieces.first(where: { $0.pos == pos })
    }

    public func piece(uid: Int) -> PieceInstance? {
        pieces.first(where: { $0.uid == uid })
    }

    public mutating func spawn(
        definitionId: String,
        side: Side,
        at pos: BoardPos,
        repository: PieceRepository = .shared
    ) -> PieceInstance {
        let def = repository.definition(for: definitionId)
        let instance = PieceInstance(uid: nextUID, definition: def, side: side, pos: pos)
        nextUID += 1
        pieces.append(instance)
        return instance
    }

    public mutating func remove(uid: Int) {
        pieces.removeAll(where: { $0.uid == uid })
    }

    public mutating func setTileStatus(_ status: String, at pos: BoardPos, turns: Int) {
        guard isInside(pos) else { return }
        tileStatuses["\(pos.x),\(pos.y)"] = TileStatus(name: status, turnsRemaining: max(1, turns))
    }

    public func tileStatus(at pos: BoardPos) -> TileStatus? {
        tileStatuses["\(pos.x),\(pos.y)"]
    }

    public mutating func tickTileStatuses() {
        var updated: [String: TileStatus] = [:]
        for (k, var v) in tileStatuses {
            v.turnsRemaining -= 1
            if v.turnsRemaining > 0 {
                updated[k] = v
            }
        }
        tileStatuses = updated
    }
}
