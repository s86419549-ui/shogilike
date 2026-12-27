import Foundation

public enum AnimationSpeed: String, Codable, CaseIterable, Sendable {
    case normal
    case fast

    public var displayName: String {
        self == .normal ? "普通" : "高速"
    }

    public var aiThinkDelay: Double {
        self == .normal ? 0.45 : 0.12
    }

    public var autoMoveDelay: Double {
        self == .normal ? 0.25 : 0.08
    }
}

public struct BattleLogEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let text: String
    public let side: Side?

    public init(id: UUID = UUID(), text: String, side: Side? = nil) {
        self.id = id
        self.text = text
        self.side = side
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var playerName: String
    public var bgmVolume: Double
    public var seVolume: Double
    public var hapticsEnabled: Bool
    public var animationSpeed: AnimationSpeed
    public var infinityNotation: InfinityNotation
    public var enableFanmadePieces: Bool
    public var selectedFanmadeStagePack: String?
    public var confirmSurrenderDialog: Bool
    public var showClearDataHardPrompt: Bool

    public init(
        schemaVersion: Int = 1,
        playerName: String = "プレイヤー",
        bgmVolume: Double = 0.7,
        seVolume: Double = 0.8,
        hapticsEnabled: Bool = true,
        animationSpeed: AnimationSpeed = .normal,
        infinityNotation: InfinityNotation = .infinity,
        enableFanmadePieces: Bool = false,
        selectedFanmadeStagePack: String? = nil,
        confirmSurrenderDialog: Bool = true,
        showClearDataHardPrompt: Bool = true
    ) {
        self.schemaVersion = schemaVersion
        self.playerName = playerName
        self.bgmVolume = bgmVolume
        self.seVolume = seVolume
        self.hapticsEnabled = hapticsEnabled
        self.animationSpeed = animationSpeed
        self.infinityNotation = infinityNotation
        self.enableFanmadePieces = enableFanmadePieces
        self.selectedFanmadeStagePack = selectedFanmadeStagePack
        self.confirmSurrenderDialog = confirmSurrenderDialog
        self.showClearDataHardPrompt = showClearDataHardPrompt
    }
}

public enum ContentNamespace: String, Codable, Equatable, Sendable {
    case official
    case fanmade
    case mod
}

public struct ClearRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var namespace: ContentNamespace
    public var modeKey: String
    public var usedSecret: Bool
    public var usedTopSecret: Bool
    public var usedFanmadePieces: Bool
    public var activeModPackIDs: [String]
    public var seed: UInt64
    public var clearedAtISO8601: String
    public var totalTurns: Int
    public var totalMoves: Int
    public var playerName: String

    public init(
        id: UUID = UUID(),
        namespace: ContentNamespace,
        modeKey: String,
        usedSecret: Bool,
        usedTopSecret: Bool,
        usedFanmadePieces: Bool,
        activeModPackIDs: [String],
        seed: UInt64,
        clearedAtISO8601: String,
        totalTurns: Int,
        totalMoves: Int,
        playerName: String
    ) {
        self.id = id
        self.namespace = namespace
        self.modeKey = modeKey
        self.usedSecret = usedSecret
        self.usedTopSecret = usedTopSecret
        self.usedFanmadePieces = usedFanmadePieces
        self.activeModPackIDs = activeModPackIDs
        self.seed = seed
        self.clearedAtISO8601 = clearedAtISO8601
        self.totalTurns = totalTurns
        self.totalMoves = totalMoves
        self.playerName = playerName
    }
}

public struct ProgressionData: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var backFlag1Unlocked: Bool
    public var backFlag2Unlocked: Bool
    public var secretRareUnlocked: Bool
    public var topSecretUnlocked: Bool
    public var clearRecords: [ClearRecord]
    public var discoveredPieceIDs: Set<String>

    public init(
        schemaVersion: Int = 1,
        backFlag1Unlocked: Bool = false,
        backFlag2Unlocked: Bool = false,
        secretRareUnlocked: Bool = false,
        topSecretUnlocked: Bool = false,
        clearRecords: [ClearRecord] = [],
        discoveredPieceIDs: Set<String> = []
    ) {
        self.schemaVersion = schemaVersion
        self.backFlag1Unlocked = backFlag1Unlocked
        self.backFlag2Unlocked = backFlag2Unlocked
        self.secretRareUnlocked = secretRareUnlocked
        self.topSecretUnlocked = topSecretUnlocked
        self.clearRecords = clearRecords
        self.discoveredPieceIDs = discoveredPieceIDs
    }
}

public struct MidRunSaveData: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var savedAtISO8601: String
    public var runConfig: GameModeConfig
    public var activeModPackIDs: [String]
    public var rngState: UInt64
    public var activeSeed: UInt64
    public var stageLevel: Int
    public var turnCount: Int
    public var totalMoveCount: Int
    public var phase: String
    public var currentSide: Side
    public var boardState: BoardState
    public var playerKingCarryHP: Int?
    public var pickedRoster: [String]
    public var pendingPickIndex: Int
    public var isUsingAutoDraftSlots: Bool
    public var currentDraftChoiceIDs: [String]
    public var activeBGMTrackID: String?
    public var activeBGMOverride: BGMOverride?
    public var battleLogTail: [String]
    public var battleLogEntries: [BattleLogEntry]?

    public init(
        schemaVersion: Int = 1,
        savedAtISO8601: String,
        runConfig: GameModeConfig,
        activeModPackIDs: [String],
        rngState: UInt64,
        activeSeed: UInt64,
        stageLevel: Int,
        turnCount: Int,
        totalMoveCount: Int,
        phase: String,
        currentSide: Side,
        boardState: BoardState,
        playerKingCarryHP: Int?,
        pickedRoster: [String],
        pendingPickIndex: Int,
        isUsingAutoDraftSlots: Bool,
        currentDraftChoiceIDs: [String],
        activeBGMTrackID: String?,
        activeBGMOverride: BGMOverride?,
        battleLogTail: [String],
        battleLogEntries: [BattleLogEntry]? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.savedAtISO8601 = savedAtISO8601
        self.runConfig = runConfig
        self.activeModPackIDs = activeModPackIDs
        self.rngState = rngState
        self.activeSeed = activeSeed
        self.stageLevel = stageLevel
        self.turnCount = turnCount
        self.totalMoveCount = totalMoveCount
        self.phase = phase
        self.currentSide = currentSide
        self.boardState = boardState
        self.playerKingCarryHP = playerKingCarryHP
        self.pickedRoster = pickedRoster
        self.pendingPickIndex = pendingPickIndex
        self.isUsingAutoDraftSlots = isUsingAutoDraftSlots
        self.currentDraftChoiceIDs = currentDraftChoiceIDs
        self.activeBGMTrackID = activeBGMTrackID
        self.activeBGMOverride = activeBGMOverride
        self.battleLogTail = battleLogTail
        self.battleLogEntries = battleLogEntries
    }
}

/// `docs/10_SAVE_AND_PROGRESSION_SPEC.md` 準拠の永続化マネージャー。
/// 全ファイルは一時ファイル → アトミック置換で保存し、破損時は `.corrupted.json` へ退避する。
public final class SaveManager {
    public let baseDirectory: URL
    public var settingsURL: URL { baseDirectory.appendingPathComponent("settings.json") }
    public var progressionURL: URL { baseDirectory.appendingPathComponent("progression.json") }
    public var midRunSaveURL: URL { baseDirectory.appendingPathComponent("mid_run_save.json") }
    public var corruptedMidRunURL: URL { baseDirectory.appendingPathComponent("mid_run_save.corrupted.json") }

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.baseDirectory = appSupport.appendingPathComponent("ShogiLike", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.baseDirectory, withIntermediateDirectories: true)

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = enc
        self.decoder = JSONDecoder()
    }

    // MARK: - settings.json

    public func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsURL),
              let decoded = try? decoder.decode(AppSettings.self, from: data),
              decoded.schemaVersion == 1 else {
            return AppSettings()
        }
        return decoded
    }

    public func saveSettings(_ settings: AppSettings) {
        atomicWrite(settings, to: settingsURL)
    }

    // MARK: - progression.json

    public func loadProgression() -> ProgressionData {
        guard let data = try? Data(contentsOf: progressionURL),
              let decoded = try? decoder.decode(ProgressionData.self, from: data),
              decoded.schemaVersion == 1 else {
            return ProgressionData()
        }
        return decoded
    }

    public func saveProgression(_ progression: ProgressionData) {
        atomicWrite(progression, to: progressionURL)
    }

    /// クリア記録を保存し、**純公式ランのみ**公式アンロックフラグを更新する。
    @discardableResult
    public func recordClear(
        config: GameModeConfig,
        activeModPackIDs: [String],
        seed: UInt64,
        totalTurns: Int,
        totalMoves: Int,
        playerName: String
    ) -> ProgressionData {
        var progression = loadProgression()
        let isPureOfficial = !config.includeFanmadePieces
            && !config.stagePack.isFanmade
            && activeModPackIDs.isEmpty

        let namespace: ContentNamespace
        if !activeModPackIDs.isEmpty {
            namespace = .mod
        } else if config.includeFanmadePieces || config.stagePack.isFanmade {
            namespace = .fanmade
        } else {
            namespace = .official
        }

        let frontBack = config.isBackMode ? "back" : "front"
        let modeKey = "\(frontBack)_\(config.difficulty.rawValue)"

        let record = ClearRecord(
            namespace: namespace,
            modeKey: modeKey,
            usedSecret: config.enableSecretDraft,
            usedTopSecret: config.enableEnemyOnlyPool,
            usedFanmadePieces: config.includeFanmadePieces,
            activeModPackIDs: activeModPackIDs,
            seed: seed,
            clearedAtISO8601: Self.isoNow(),
            totalTurns: totalTurns,
            totalMoves: totalMoves,
            playerName: playerName
        )
        progression.clearRecords.append(record)

        // 純公式クリアのみアンロック算入
        if isPureOfficial {
            progression.backFlag1Unlocked = true
            progression.backFlag2Unlocked = true
            if config.difficulty == .hard {
                progression.secretRareUnlocked = true
            }
            if config.isBackMode && config.difficulty == .hard {
                progression.topSecretUnlocked = true
            }
        }

        saveProgression(progression)
        return progression
    }

    // MARK: - mid_run_save.json

    public var hasMidRunSave: Bool {
        FileManager.default.fileExists(atPath: midRunSaveURL.path)
    }

    public func saveMidRun(_ data: MidRunSaveData) {
        atomicWrite(data, to: midRunSaveURL)
    }

    public func loadMidRun() -> MidRunSaveData? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: midRunSaveURL.path) else { return nil }
        do {
            let raw = try Data(contentsOf: midRunSaveURL)
            let decoded = try decoder.decode(MidRunSaveData.self, from: raw)
            guard decoded.schemaVersion == 1 else {
                backupCorruptedMidRun()
                return nil
            }
            return decoded
        } catch {
            backupCorruptedMidRun()
            return nil
        }
    }

    public func deleteMidRunSave() {
        try? FileManager.default.removeItem(at: midRunSaveURL)
    }

    private func backupCorruptedMidRun() {
        let fm = FileManager.default
        try? fm.removeItem(at: corruptedMidRunURL)
        try? fm.moveItem(at: midRunSaveURL, to: corruptedMidRunURL)
    }

    // MARK: - アトミック書き込み

    private func atomicWrite<T: Encodable>(_ value: T, to url: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        guard let encoded = try? encoder.encode(value) else { return }
        let tmpURL = url.appendingPathExtension("tmp")
        do {
            try encoded.write(to: tmpURL, options: .atomic)
            if fm.fileExists(atPath: url.path) {
                _ = try fm.replaceItemAt(url, withItemAt: tmpURL)
            } else {
                try fm.moveItem(at: tmpURL, to: url)
            }
        } catch {
            try? fm.removeItem(at: tmpURL)
        }
    }

    public static func isoNow() -> String {
        let fmt = ISO8601DateFormatter()
        return fmt.string(from: Date())
    }
}
