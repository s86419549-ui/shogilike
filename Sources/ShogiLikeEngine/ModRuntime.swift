import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

public struct ModManifest: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let loaderApi: String
    public let type: String
    public let priority: Int
    public let dependencies: [String]
    public let overrides: [String]
    public let entry: String
    public let configSchema: String?
}

public struct LoadedMod: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let type: String
    public let priority: Int
    public var enabled: Bool
    public let directoryURL: URL
    public let entryURL: URL
    public var registeredPieceCount: Int
    public var registeredModeCount: Int
    public var loadError: String?
}

public struct ModProfile: Codable, Equatable, Sendable {
    public var name: String
    public var savedAt: String
    public var enabled: [String: Bool]
    public var manualOrder: [String]
}

public final class ModRuntime {
    public private(set) var loadedMods: [LoadedMod] = []
    public private(set) var profiles: [ModProfile] = []
    public private(set) var logs: [String] = []
    public private(set) var hookHitCounts: [String: Int] = [
        "onMatchStart": 0,
        "onTurnStart": 0,
        "onTurnEnd": 0,
        "onMove": 0,
        "onAttack": 0,
        "onTakeDamage": 0,
        "onDead": 0
    ]
    public private(set) var registeredModeIds: [String] = []
    public private(set) var activeModeId: String?
    public private(set) var turnMode: String = "turn"

    public var onLog: ((String) -> Void)?
    public var onVisualEffect: ((String, String) -> Void)?
    public var onAudioEvent: ((String, String) -> Void)?

    private var enabledOverrides: [String: Bool] = [:]
    private var rngState: UInt64 = 0xD1B54A32D192ED03
    private var pieceStateStore: [Int: [String: String]] = [:]
    private var pendingTileStatuses: [(BoardPos, String, Int)] = []
    private var pendingFieldEffects: [String: String] = [:]

    #if canImport(JavaScriptCore)
    private var jsContext: JSContext?
    #endif

    public init(seed: UInt64 = 0xD1B54A32D192ED03) {
        self.rngState = seed == 0 ? 0xD1B54A32D192ED03 : seed
        resetJSContext()
    }

    public func setEnabled(_ enabled: Bool, for modId: String) {
        enabledOverrides[modId] = enabled
        if let idx = loadedMods.firstIndex(where: { $0.id == modId }) {
            loadedMods[idx].enabled = enabled
        }
        appendLog("[ModRuntime] \(modId) -> \(enabled ? "ON" : "OFF")")
    }

    public func applyProfile(_ profile: ModProfile) {
        for (modId, isOn) in profile.enabled {
            enabledOverrides[modId] = isOn
        }
        appendLog("[Profile] 適用: \(profile.name)")
    }

    public func resetCounters() {
        for key in hookHitCounts.keys {
            hookHitCounts[key] = 0
        }
    }

    public func appendLog(_ message: String) {
        logs.append(message)
        if logs.count > 200 {
            logs.removeFirst(logs.count - 200)
        }
        onLog?(message)
    }

    public func drainTileStatuses() -> [(BoardPos, String, Int)] {
        let out = pendingTileStatuses
        pendingTileStatuses.removeAll()
        return out
    }

    public func drainFieldEffects() -> [String: String] {
        let out = pendingFieldEffects
        pendingFieldEffects.removeAll()
        return out
    }

    public func syncPieceState(from board: BoardState) {
        for piece in board.pieces {
            pieceStateStore[piece.uid] = piece.customState
        }
    }

    public func applyPieceState(to board: inout BoardState) {
        for idx in board.pieces.indices {
            let uid = board.pieces[idx].uid
            if let st = pieceStateStore[uid] {
                board.pieces[idx].customState = st
            }
        }
    }

    // MARK: - ディレクトリ読み込み（Documents/Mods/ 統一・ShogiModPack v3.1.0 互換）

    /// `Documents/Mods/` をルートとして配下の `<pack_id>/manifest.json` を読み込む。
    public func loadAll(fromModsRoot rootURL: URL) {
        let fm = FileManager.default
        let profilesURL = rootURL.appendingPathComponent("profiles", isDirectory: true)
        try? fm.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try? fm.createDirectory(at: profilesURL, withIntermediateDirectories: true)

        // 旧構成 (`mods/` サブディレクトリ) があれば優先し、通常は `rootURL` 直下を走査
        let legacyModsSubdir = rootURL.appendingPathComponent("mods", isDirectory: true)
        var isDir: ObjCBool = false
        let scanURL = (fm.fileExists(atPath: legacyModsSubdir.path, isDirectory: &isDir) && isDir.boolValue)
            ? legacyModsSubdir
            : rootURL

        loadPacks(scanDirectory: scanURL, profilesDirectory: profilesURL)
    }

    public func loadAll(fromShogiModRoot rootURL: URL) {
        loadAll(fromModsRoot: rootURL)
    }

    private func loadPacks(scanDirectory modsURL: URL, profilesDirectory profilesURL: URL) {
        let fm = FileManager.default
        profiles = loadProfiles(from: profilesURL)
        loadedMods.removeAll()
        registeredModeIds.removeAll()
        resetJSContext()

        guard let children = try? fm.contentsOfDirectory(
            at: modsURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            appendLog("[ModRuntime] Documents/Mods フォルダが空です: \(modsURL.path)")
            return
        }

        var discovered: [(ModManifest, URL, URL)] = []
        let decoder = JSONDecoder()

        for dir in children {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else { continue }
            let manifestURL = dir.appendingPathComponent("manifest.json")
            guard let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? decoder.decode(ModManifest.self, from: data),
                  manifest.loaderApi == "1.0" else {
                continue
            }
            let entryURL = dir.appendingPathComponent(manifest.entry)
            discovered.append((manifest, dir, entryURL))
        }

        discovered.sort { lhs, rhs in
            if lhs.0.priority != rhs.0.priority { return lhs.0.priority > rhs.0.priority }
            return lhs.0.id < rhs.0.id
        }

        for (manifest, dir, entryURL) in discovered {
            let isEnabled = enabledOverrides[manifest.id] ?? true
            var record = LoadedMod(
                id: manifest.id,
                name: manifest.name,
                version: manifest.version,
                type: manifest.type,
                priority: manifest.priority,
                enabled: isEnabled,
                directoryURL: dir,
                entryURL: entryURL,
                registeredPieceCount: 0,
                registeredModeCount: 0,
                loadError: nil
            )
            if isEnabled {
                if let source = try? String(contentsOf: entryURL, encoding: .utf8) {
                    let counts = evaluateScript(modId: manifest.id, source: source)
                    record.registeredPieceCount = counts.pieces
                    record.registeredModeCount = counts.modes
                    record.loadError = counts.error
                } else {
                    record.loadError = "entry not found: \(manifest.entry)"
                }
            }
            loadedMods.append(record)
        }

        appendLog("[ModRuntime] リロード完了: loaded=\(loadedMods.filter { $0.enabled }.count)/\(loadedMods.count)")
    }

    private func loadProfiles(from dir: URL) -> [ModProfile] {
        let fm = FileManager.default
        let decoder = JSONDecoder()
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        return items
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(ModProfile.self, from: data)
            }
            .sorted { $0.name < $1.name }
    }

    // MARK: - JSContext 初期化・評価

    public func resetJSContext() {
        #if canImport(JavaScriptCore)
        let ctx = JSContext()!
        ctx.exceptionHandler = { [weak self] _, exception in
            let msg = exception?.toString() ?? "unknown JS error"
            self?.appendLog("[JS ERROR] \(msg)")
        }

        let bootstrap = """
        var __slPieces = {};
        var __slModes = {};
        var __slLastPieceDelta = 0;
        var __slLastModeDelta = 0;
        function registerPiece(id, handlers) {
            if (!id || !handlers) return;
            if (!__slPieces[id]) __slPieces[id] = [];
            __slPieces[id].push(handlers);
            __slLastPieceDelta += 1;
        }
        function registerMode(id, handlers) {
            if (!id || !handlers) return;
            __slModes[id] = handlers;
            __slLastModeDelta += 1;
        }
        """
        ctx.evaluateScript(bootstrap)

        let logBlock: @convention(block) (String) -> Void = { [weak self] msg in
            self?.appendLog("[Mod] \(msg)")
        }
        let randBlock: @convention(block) () -> Double = { [weak self] in
            guard let self else { return 0.5 }
            self.rngState = self.rngState &* 6364136223846793005 &+ 1442695040888963407
            return Double(self.rngState >> 11) / Double(1 << 53)
        }
        let getStateBlock: @convention(block) (Int, String) -> String = { [weak self] uid, key in
            self?.pieceStateStore[uid]?[key] ?? ""
        }
        let setStateBlock: @convention(block) (Int, String, JSValue) -> Void = { [weak self] uid, key, val in
            guard let self else { return }
            var dict = self.pieceStateStore[uid] ?? [:]
            dict[key] = val.toString() ?? ""
            self.pieceStateStore[uid] = dict
        }
        let setTileStatusBlock: @convention(block) (Int, Int, String, JSValue) -> Void = { [weak self] x, y, status, opts in
            let turnsVal = opts.forProperty("turns")
            let turns = (turnsVal != nil && !turnsVal!.isUndefined) ? Int(turnsVal!.toInt32()) : 2
            self?.pendingTileStatuses.append((BoardPos(x: x, y: y), status, max(1, turns)))
        }
        let setTurnModeBlock: @convention(block) (String) -> Void = { [weak self] mode in
            self?.turnMode = mode
        }
        let addFieldEffectBlock: @convention(block) (String, JSValue) -> Void = { [weak self] key, val in
            self?.pendingFieldEffects[key] = val.toString() ?? "active"
        }
        let vfxBlock: @convention(block) (String, String) -> Void = { [weak self] kind, name in
            self?.onVisualEffect?(kind, name)
            self?.appendLog("[VFX] \(kind): \(name)")
        }
        let audioBlock: @convention(block) (String, String) -> Void = { [weak self] kind, path in
            self?.onAudioEvent?(kind, path)
            self?.appendLog("[Audio] \(kind): \(path)")
        }

        let ctxObj = JSValue(newObjectIn: ctx)!
        ctxObj.setObject(logBlock, forKeyedSubscript: "log" as NSString)
        ctxObj.setObject(randBlock, forKeyedSubscript: "random" as NSString)
        ctxObj.setObject(getStateBlock, forKeyedSubscript: "getState" as NSString)
        ctxObj.setObject(setStateBlock, forKeyedSubscript: "setState" as NSString)
        ctxObj.setObject(setTileStatusBlock, forKeyedSubscript: "setTileStatus" as NSString)
        ctxObj.setObject(setTurnModeBlock, forKeyedSubscript: "setTurnMode" as NSString)
        ctxObj.setObject(addFieldEffectBlock, forKeyedSubscript: "addFieldEffect" as NSString)
        ctx.setObject(ctxObj, forKeyedSubscript: "__slCtx" as NSString)
        ctx.setObject(vfxBlock, forKeyedSubscript: "__slVfx" as NSString)
        ctx.setObject(audioBlock, forKeyedSubscript: "__slAudio" as NSString)

        ctx.evaluateScript("""
        var vfx = {
            shader: function(name) { __slVfx("shader", String(name || "")); },
            particle: function(name) { __slVfx("particle", String(name || "")); },
            tileAura: function(x, y, name) { __slVfx("tileAura", String(name || "")); }
        };
        var fx = {
            haptic: function(style) { __slVfx("haptic", String(style || "light")); },
            hitstop: function(sec) { __slVfx("hitstop", String(sec || 0)); },
            shake: function(power) { __slVfx("shake", String(power || 0)); }
        };
        var audio = {
            playSE: function(path) { __slAudio("SE", String(path || "")); },
            playBGM: function(path) { __slAudio("BGM", String(path || "")); }
        };
        """)

        self.jsContext = ctx
        #endif
    }

    @discardableResult
    public func evaluateScript(modId: String, source: String) -> (pieces: Int, modes: Int, error: String?) {
        #if canImport(JavaScriptCore)
        guard let ctx = jsContext else { return (0, 0, "JSContext unavailable") }
        ctx.evaluateScript("__slLastPieceDelta = 0; __slLastModeDelta = 0;")
        var capturedError: String?
        let prevHandler = ctx.exceptionHandler
        ctx.exceptionHandler = { [weak self] _, ex in
            let msg = ex?.toString() ?? "JS error"
            capturedError = msg
            self?.appendLog("[\(modId)] ERROR: \(msg)")
        }
        ctx.evaluateScript(source)
        ctx.exceptionHandler = prevHandler

        let pCount = Int(ctx.objectForKeyedSubscript("__slLastPieceDelta")?.toInt32() ?? 0)
        let mCount = Int(ctx.objectForKeyedSubscript("__slLastModeDelta")?.toInt32() ?? 0)
        if let keys = ctx.evaluateScript("Object.keys(__slModes)")?.toArray() as? [String] {
            registeredModeIds = keys.sorted()
        }
        appendLog("[\(modId)] ロード完了: pieces=\(pCount), modes=\(mCount)")
        return (pCount, mCount, capturedError)
        #else
        return (0, 0, nil)
        #endif
    }

    // MARK: - モード・フック実行

    public func activateMode(_ modeId: String) -> (width: Int, height: Int)? {
        activeModeId = modeId
        #if canImport(JavaScriptCore)
        guard let ctx = jsContext,
              let modeObj = ctx.objectForKeyedSubscript("__slModes")?.forProperty(modeId),
              !modeObj.isUndefined else {
            return nil
        }
        let w = Int(modeObj.forProperty("boardSize")?.forProperty("width")?.toInt32() ?? 5)
        let h = Int(modeObj.forProperty("boardSize")?.forProperty("height")?.toInt32() ?? 5)
        if let fn = modeObj.forProperty("onMatchStart"), !fn.isUndefined {
            fn.call(withArguments: [ctx.objectForKeyedSubscript("__slCtx")!])
            incrementHook("onMatchStart")
        }
        return (max(3, w), max(3, h))
        #else
        return nil
        #endif
    }

    public func invokeMatchStart() {
        incrementHook("onMatchStart")
        if let modeId = activeModeId {
            _ = activateMode(modeId)
        }
    }

    public func invokeTurnStart(piece: PieceInstance) {
        callVoidHook("onTurnStart", piece: piece, extraArgs: [])
    }

    public func invokeTurnEnd(piece: PieceInstance) {
        callVoidHook("onTurnEnd", piece: piece, extraArgs: [])
    }

    public func invokeMove(piece: PieceInstance, from: BoardPos, to: BoardPos) {
        #if canImport(JavaScriptCore)
        guard let ctx = jsContext else { return }
        let fromObj = JSValue(object: ["x": from.x, "y": from.y], in: ctx)!
        let toObj = JSValue(object: ["x": to.x, "y": to.y], in: ctx)!
        callVoidHook("onMove", piece: piece, extraArgs: [fromObj, toObj])
        #endif
    }

    public func invokeDead(piece: PieceInstance) {
        callVoidHook("onDead", piece: piece, extraArgs: [])
    }

    public func invokeAttack(attacker: PieceInstance, target: PieceInstance, baseDamage: Int) -> Int {
        incrementHook("onAttack")
        #if canImport(JavaScriptCore)
        guard let ctx = jsContext,
              let list = ctx.objectForKeyedSubscript("__slPieces")?.forProperty(attacker.modPieceId),
              list.isArray else {
            return max(0, baseDamage)
        }
        var current = baseDamage
        let count = Int(list.forProperty("length")?.toInt32() ?? 0)
        let ctxObj = ctx.objectForKeyedSubscript("__slCtx")!
        let selfObj = makePieceJSObject(attacker, in: ctx)
        let targetObj = makePieceJSObject(target, in: ctx)
        for i in 0..<count {
            let entry = list.atIndex(i)
            if let fn = entry?.forProperty("onAttack"), !fn.isUndefined,
               let ret = fn.call(withArguments: [ctxObj, selfObj, targetObj, current]),
               ret.isNumber {
                current = max(0, Int(ret.toInt32()))
            }
        }
        return current
        #else
        return max(0, baseDamage)
        #endif
    }

    public func invokeTakeDamage(target: PieceInstance, attacker: PieceInstance, damage: Int) -> Int {
        incrementHook("onTakeDamage")
        #if canImport(JavaScriptCore)
        guard let ctx = jsContext,
              let list = ctx.objectForKeyedSubscript("__slPieces")?.forProperty(target.modPieceId),
              list.isArray else {
            return max(0, damage)
        }
        var current = damage
        let count = Int(list.forProperty("length")?.toInt32() ?? 0)
        let ctxObj = ctx.objectForKeyedSubscript("__slCtx")!
        let selfObj = makePieceJSObject(target, in: ctx)
        let attackerObj = makePieceJSObject(attacker, in: ctx)
        for i in 0..<count {
            let entry = list.atIndex(i)
            if let fn = entry?.forProperty("onTakeDamage"), !fn.isUndefined,
               let ret = fn.call(withArguments: [ctxObj, selfObj, attackerObj, current]),
               ret.isNumber {
                current = max(0, Int(ret.toInt32()))
            }
        }
        return current
        #else
        return max(0, damage)
        #endif
    }

    private func callVoidHook(_ hookName: String, piece: PieceInstance, extraArgs: [Any]) {
        incrementHook(hookName)
        #if canImport(JavaScriptCore)
        guard let ctx = jsContext,
              let list = ctx.objectForKeyedSubscript("__slPieces")?.forProperty(piece.modPieceId),
              list.isArray else {
            return
        }
        let count = Int(list.forProperty("length")?.toInt32() ?? 0)
        let ctxObj = ctx.objectForKeyedSubscript("__slCtx")!
        let selfObj = makePieceJSObject(piece, in: ctx)
        for i in 0..<count {
            let entry = list.atIndex(i)
            if let fn = entry?.forProperty(hookName), !fn.isUndefined {
                fn.call(withArguments: [ctxObj, selfObj] + extraArgs)
            }
        }
        #endif
    }

    #if canImport(JavaScriptCore)
    private func makePieceJSObject(_ p: PieceInstance, in ctx: JSContext) -> JSValue {
        JSValue(object: [
            "uid": p.uid,
            "id": p.definitionId,
            "modPieceId": p.modPieceId,
            "side": p.side.rawValue,
            "x": p.pos.x,
            "y": p.pos.y,
            "hp": p.hp,
            "atk": p.atk,
            "def": p.def,
            "screenX": 0.5,
            "screenY": 0.5
        ], in: ctx)!
    }
    #endif

    private func incrementHook(_ name: String) {
        hookHitCounts[name] = (hookHitCounts[name] ?? 0) + 1
    }
}
