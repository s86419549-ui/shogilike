import Foundation

private struct PieceBundleDTO: Codable {
    let schemaVersion: Int
    let source: String
    let generatedAtISO8601: String
    let pieces: [PieceDefinitionDTO]
}

private struct PieceDefinitionDTO: Codable {
    let id: String
    let modPieceId: String
    let name: String
    let source: SourceNamespace
    let rarity: PieceRarity
    let specialColor: String?
    let tier: PieceTier
    let acquisition: PieceAcquisition
    let supportTier: SupportTier
    let appExclusive: Bool
    let stats: PieceStatsDTO
    let isKing: Bool
    let isStatic: Bool
    let canMoveAnywhere: Bool
    let stepMoves: [GridOffset]
    let slideDirections: [GridOffset]
    let effectRange: [GridOffset]
    let promotesTo: String?
    let promotionChain: [String]
    let promoteCausesDeath: Bool
    let resistances: [String]
    let abilities: [AbilityEntryDTO]
    let vfxProfile: String?
    let bgmOverride: String?
    let description: String
    let notes: String?
    let origin: String?
}

/// 公式駒・妄想駒の JSON リソースを名前空間分離してロード・キャッシュするリポジトリ。
public final class PieceRepository: @unchecked Sendable {
    public static let shared = PieceRepository()

    /// 既存スキャフォールド／Mod テスト用の旧 ID → 公式 ID エイリアス
    public static let legacyAliases: [String: String] = [
        "king_castle": "official:piece:king_castle",
        "pawn": "official:piece:pawn",
        "lance": "official:piece:lance",
        "knight": "official:piece:knight",
        "silver": "official:piece:silver",
        "gold": "official:piece:gold",
        "bishop": "official:piece:bishop",
        "rook": "official:piece:rook",
        "dragon": "official:piece:dragon",
        "horse": "official:piece:horse",
        "cannon": "official:piece:cannon",
        "stable": "official:piece:stable",
        "wild_horse": "official:piece:wild_horse",
        "curse": "official:piece:curse",
        "evil_sword": "official:piece:evil_sword"
    ]

    public private(set) var officialPieces: [PieceDefinition] = []
    public private(set) var officialById: [String: PieceDefinition] = [:]
    public private(set) var fanmadePieces: [PieceDefinition] = []
    public private(set) var fanmadeById: [String: PieceDefinition] = [:]
    public private(set) var isFanmadeLoaded: Bool = false
    public private(set) var warnings: [String] = []
    private let shouldLoadBundledResources: Bool

    public init(loadBundledResources: Bool = true) {
        self.shouldLoadBundledResources = loadBundledResources
        if loadBundledResources {
            loadOfficial()
            // `fanmade_pieces.json` は起動速度・メモリ節約のため遅延ロード（docs/16 準拠）
        }
        if officialPieces.isEmpty {
            let fallback = Self.fallbackCorePieces()
            officialPieces = fallback
            officialById = Dictionary(uniqueKeysWithValues: fallback.map { ($0.id, $0) })
            warnings.append("official_pieces.json を読み込めなかったため最小コア定義で起動しました")
        }
    }

    /// 妄想駒データ（`fanmade_pieces.json`）を初回1回のみ遅延ロードする。
    public func ensureFanmadeLoaded() {
        guard !isFanmadeLoaded else { return }
        isFanmadeLoaded = true
        if shouldLoadBundledResources {
            loadFanmade()
        }
    }

    public func canonicalId(for idOrAlias: String) -> String {
        Self.legacyAliases[idOrAlias] ?? idOrAlias
    }

    public func definition(for idOrAlias: String) -> PieceDefinition {
        if let found = findDefinition(for: idOrAlias) {
            return found
        }
        return officialById["official:piece:pawn"] ?? officialPieces[0]
    }

    public func findDefinition(for idOrAlias: String) -> PieceDefinition? {
        let key = canonicalId(for: idOrAlias)
        if let off = officialById[key] { return off }
        if key.hasPrefix("fanmade:") {
            ensureFanmadeLoaded()
        }
        if let fan = fanmadeById[key] { return fan }
        return nil
    }

    public func findDefinitionByName(_ name: String) -> PieceDefinition? {
        if let off = officialPieces.first(where: { $0.displayName == name }) {
            return off
        }
        if isFanmadeLoaded, let fan = fanmadePieces.first(where: { $0.displayName == name }) {
            return fan
        }
        return nil
    }

    /// `▼ 成りを見る` プレビュー用の成りチェーン定義配列（元駒を含まず、成り順）。
    public func promotionChainDefinitions(for idOrAlias: String) -> [PieceDefinition] {
        guard let base = findDefinition(for: idOrAlias) else { return [] }
        return base.promotionChain.compactMap { findDefinition(for: $0) }
    }

    /// モード・進行状況・既所持駒に応じてドラフト抽選プールを構築する。
    public func draftPool(
        for config: GameModeConfig,
        completedLevel: Int,
        pickIndex: Int,
        ownedPieceIds: Set<String> = []
    ) -> [PieceDefinition] {
        // 開始時シークレット確定（一撃・輝星・五条・葬送・勇次）
        if pickIndex == 0 && config.enableSecretDraft {
            let excludedSecrets: Set<String> = [
                "official:piece:kibou",
                "official:piece:kyuusei",
                "official:piece:hoshi_mario"
            ]
            return officialPieces.filter {
                $0.rarity == .secret
                    && $0.acquisition == .pickable
                    && !excludedSecrets.contains($0.id)
            }
        }

        let hasIppei = ownedPieceIds.contains("official:piece:ippei")
            || ownedPieceIds.contains("official:piece:naripei")

        var pool: [PieceDefinition] = []
        for p in officialPieces {
            if p.isKing || p.id == "official:piece:pawn" { continue }
            if p.id == "official:piece:ootani" && !hasIppei { continue }

            // 通常ピック可能駒
            let isNormalPickable = (p.acquisition == .pickable && p.tier == .normal)
            // ハード・裏モード解禁の上級駒
            let isAdvancedPickable = (p.tier == .advanced && p.acquisition == .pickable && config.allowsAdvanced)
            // トップシークレット（敵専用駒使用可能モード）
            let isEnemyTopSecret = config.enableEnemyOnlyPool && (
                p.acquisition == .enemyOnly
                    || p.id == "official:piece:utsusemi"
                    || p.id == "official:piece:onifu"
            )
            // 輝星・花畑・希望は通常プール除外
            if p.id == "official:piece:kibou"
                || p.id == "official:piece:hanabatake"
                || p.id == "official:piece:kisei_star"
                || p.id == "official:piece:ichigeki"
                || p.id == "official:piece:gojou"
                || p.id == "official:piece:sousou"
                || p.id == "official:piece:yuuji" {
                continue
            }

            guard isNormalPickable || isAdvancedPickable || isEnemyTopSecret else { continue }

            // Lv2 クリア後: シルバー3枚確定
            if completedLevel == 2 {
                if p.rarity == .silver || (config.enableEnemyOnlyPool && p.tier == .enemyOnly && (p.rarity == .gold || p.rarity == .specialColor)) {
                    pool.append(p)
                }
                continue
            }

            // Lv9 クリア後（表ノーマル等ゴールド許可時）: ゴールド3枚確定
            if completedLevel == 9 && config.allowsGold {
                if p.rarity == .gold {
                    pool.append(p)
                }
                continue
            }

            // ハードモードでは通常ゴールドを除外（敵専用モード時の特別枠は許可）
            if !config.allowsGold && p.rarity == .gold && !isEnemyTopSecret {
                continue
            }

            // 通常モードでは Lv6 以降でゴールド出現開始（docs/03_GAME_RULES_REF.md 準拠）
            if completedLevel < 5 && p.rarity == .gold && !isEnemyTopSecret {
                continue
            }

            pool.append(p)
        }

        // 妄想駒プール ON 時は遅延ロードの上で Tier A のみ安全に混入（シークレット・Tier C は常時除外）
        if config.includeFanmadePieces {
            ensureFanmadeLoaded()
            for fp in fanmadePieces where fp.supportTier == .tierA {
                if fp.rarity == .secret { continue }
                if completedLevel == 2 && fp.rarity != .silver { continue }
                if completedLevel == 9 && config.allowsGold && fp.rarity != .gold { continue }
                if !config.allowsGold && fp.rarity == .gold { continue }
                if completedLevel < 5 && fp.rarity == .gold { continue }
                pool.append(fp)
            }
        }

        if ownedPieceIds.contains("official:piece:kakuhen") {
            let goldExtras = pool.filter { $0.rarity == .gold }
            pool.append(contentsOf: goldExtras)
        }

        return pool
    }

    private func loadOfficial() {
        guard let url = EngineResourceLocator.url(forResource: "official_pieces", withExtension: "json") else {
            warnings.append("official_pieces.json がバンドル内に見つかりません")
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let bundle = try JSONDecoder().decode(PieceBundleDTO.self, from: data)
            let mapped = bundle.pieces.map { convert($0) }
            officialPieces = mapped
            officialById = Dictionary(uniqueKeysWithValues: mapped.map { ($0.id, $0) })
        } catch {
            warnings.append("official_pieces.json デコード失敗: \(error.localizedDescription)")
        }
    }

    private func loadFanmade() {
        guard let url = EngineResourceLocator.url(forResource: "fanmade_pieces", withExtension: "json") else {
            warnings.append("fanmade_pieces.json がバンドル内に見つかりません")
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let bundle = try JSONDecoder().decode(PieceBundleDTO.self, from: data)
            let mapped = bundle.pieces.map { convert($0) }
            fanmadePieces = mapped
            fanmadeById = Dictionary(uniqueKeysWithValues: mapped.map { ($0.id, $0) })
        } catch {
            warnings.append("fanmade_pieces.json デコード失敗: \(error.localizedDescription)")
        }
    }

    private func convert(_ dto: PieceDefinitionDTO) -> PieceDefinition {
        let (flags, unknown) = ResistanceFlags.fromTags(dto.resistances)
        if !unknown.isEmpty {
            warnings.append("\(dto.id): 未知の耐性タグを無視しました \(unknown)")
        }
        let isDraftable = dto.acquisition == .pickable && !dto.isKing && dto.supportTier != .tierC
        return PieceDefinition(
            id: dto.id,
            modPieceId: dto.modPieceId,
            displayName: dto.name,
            shortLabel: PieceDefinition.makeShortLabel(from: dto.name),
            atk: dto.stats.atk,
            def: dto.stats.def,
            hp: dto.stats.hp,
            isKing: dto.isKing,
            isStatic: dto.isStatic,
            moves: dto.stepMoves,
            abilityText: dto.description,
            isDraftable: isDraftable,
            source: dto.source,
            rarity: dto.rarity,
            specialColor: dto.specialColor,
            tier: dto.tier,
            acquisition: dto.acquisition,
            supportTier: dto.supportTier,
            appExclusive: dto.appExclusive,
            atkIsInfinity: dto.stats.atkIsInfinity,
            defIsInfinity: dto.stats.defIsInfinity,
            hpIsInfinity: dto.stats.hpIsInfinity,
            slideDirections: dto.slideDirections,
            effectRange: dto.effectRange,
            canMoveAnywhere: dto.canMoveAnywhere,
            promotesTo: dto.promotesTo,
            promotionChain: dto.promotionChain,
            promoteCausesDeath: dto.promoteCausesDeath,
            resistances: flags,
            abilities: dto.abilities,
            vfxProfile: dto.vfxProfile,
            bgmOverride: dto.bgmOverride,
            notes: dto.notes,
            origin: dto.origin
        )
    }

    private static func fallbackCorePieces() -> [PieceDefinition] {
        [
            PieceDefinition(
                id: "official:piece:king_castle",
                modPieceId: "king",
                displayName: "王城",
                shortLabel: "王\n城",
                atk: 0,
                def: 0,
                hp: 3,
                isKing: true,
                isStatic: true,
                moves: [],
                abilityText: "移動不可。HPが0になると敗北。",
                isDraftable: false,
                tier: .system,
                acquisition: .unobtainable,
                resistances: [.effectImmune]
            ),
            PieceDefinition(
                id: "official:piece:pawn",
                modPieceId: "pawn",
                displayName: "歩兵",
                shortLabel: "歩\n兵",
                atk: 1,
                def: 0,
                hp: 1,
                moves: [GridOffset(0, -1)],
                abilityText: "前方1マスへ進む基本駒。",
                isDraftable: false,
                acquisition: .unobtainable
            )
        ]
    }
}
