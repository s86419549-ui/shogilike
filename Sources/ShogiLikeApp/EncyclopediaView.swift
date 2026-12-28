import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

/// `公式` / `妄想` / `Mod` タブ完全分離の図鑑画面。
/// - 検索・レアリティ絞り込み対応
/// - 7×7 移動範囲グリッド・多段「成りを見る」巡回対応
/// - Tier C 妄想駒には「閲覧専用」バッジとスキップ理由を表示
struct EncyclopediaView: View {
    @ObservedObject var viewModel: GameViewModel
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable, Identifiable {
        case official = "公式"
        case fanmade = "妄想"
        case mod = "Mod"
        var id: String { rawValue }
    }

    @State private var selectedTab: Tab = .official
    @State private var searchText: String = ""
    @State private var selectedRarity: PieceRarity? = nil
    @State private var selectedPiece: PieceDefinition? = nil
    @State private var previewStep: Int = 0

    private let gridColumns = [GridItem(.adaptive(minimum: 74, maximum: 92), spacing: 10)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                // タブ切替（公式 / 妄想 / Mod 完全分離）
                Picker("カテゴリ", selection: $selectedTab) {
                    ForEach(Tab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .onChange(of: selectedTab) { tab in
                    if tab == .fanmade {
                        viewModel.engine.pieceRepository.ensureFanmadeLoaded()
                    }
                    selectedPiece = nil
                    previewStep = 0
                }

                // レアリティ絞り込みピル
                if selectedTab != .mod {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            rarityChip(title: "すべて", rarity: nil)
                            ForEach(PieceRarity.allCases, id: \.self) { rarity in
                                rarityChip(title: rarity.displayName, rarity: rarity)
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                }

                // 選択中の駒詳細パネル（7×7 グリッド・多段成り確認）
                if let piece = selectedPiece {
                    let chain = viewModel.engine.pieceRepository.promotionChainDefinitions(for: piece.id)
                    let shown = (previewStep > 0 && !chain.isEmpty) ? chain[(previewStep - 1) % chain.count] : piece
                    let isPreviewing = previewStep > 0 && !chain.isEmpty

                    VStack(spacing: 4) {
                        PieceDetailPanelView(
                            definition: shown,
                            atkDisplay: shown.displayATK,
                            defDisplay: shown.displayDEF,
                            hpDisplay: shown.displayHP(notation: viewModel.settings.infinityNotation),
                            isPromoted: isPreviewing || shown.acquisition == .promoted,
                            isPreviewingPromotion: isPreviewing,
                            resistanceBadges: shown.resistances.badgeLabels,
                            hasPromotionChain: !piece.promotionChain.isEmpty,
                            onCyclePromotion: {
                                let count = piece.promotionChain.count
                                guard count > 0 else { return }
                                previewStep = (previewStep + 1) % (count + 1)
                                viewModel.soundManager.playSE("se_select")
                            },
                            panelHeight: 122
                        )
                        .id(shown.id)
                        if piece.supportTier == .tierC {
                            HStack(spacing: 6) {
                                Text("閲覧専用 (Tier C)")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.85), in: Capsule())
                                    .foregroundColor(.white)
                                Text(piece.notes ?? "複雑な未対応記述を含むため通常ドラフト・実行からスキップされます。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                Spacer()
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                }

                // 一覧
                if selectedTab == .mod {
                    modListView
                } else {
                    let list = filteredPieces
                    if list.isEmpty {
                        Spacer()
                        Text("該当する駒が見つかりませんでした。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVGrid(columns: gridColumns, spacing: 10) {
                                ForEach(list) { piece in
                                    Button {
                                        selectedPiece = piece
                                        previewStep = 0
                                        viewModel.soundManager.playSE("se_select")
                                    } label: {
                                        VStack(spacing: 3) {
                                            ZStack(alignment: .topTrailing) {
                                                ShogiPieceView.from(
                                                    definition: piece,
                                                    showsStats: true,
                                                    notation: viewModel.settings.infinityNotation,
                                                    isSelected: selectedPiece?.id == piece.id
                                                )
                                                .frame(width: 64, height: 70)

                                                if piece.supportTier == .tierC {
                                                    Text("閲覧専用")
                                                        .font(.system(size: 7.5, weight: .bold))
                                                        .padding(.horizontal, 4)
                                                        .padding(.vertical, 1)
                                                        .background(Color.orange, in: Capsule())
                                                        .foregroundColor(.white)
                                                        .offset(x: 4, y: -4)
                                                }
                                            }
                                            Text(piece.displayName)
                                                .font(.caption2.bold())
                                                .foregroundColor(.primary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                        }
                    }
                }
            }
            .navigationTitle("図鑑 (\(selectedTab.rawValue))")
            .searchable(text: $searchText, prompt: "駒名・能力で検索")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .tint(Color(red: 0.78, green: 0.16, blue: 0.16))
    }

    private var filteredPieces: [PieceDefinition] {
        let base: [PieceDefinition]
        switch selectedTab {
        case .official:
            base = viewModel.engine.pieceRepository.officialPieces
        case .fanmade:
            base = viewModel.engine.pieceRepository.fanmadePieces
        case .mod:
            base = []
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return base.filter { piece in
            if let r = selectedRarity, piece.rarity != r { return false }
            if !query.isEmpty {
                let hitName = piece.displayName.localizedCaseInsensitiveContains(query)
                let hitText = piece.abilityText.localizedCaseInsensitiveContains(query)
                let hitId = piece.id.localizedCaseInsensitiveContains(query)
                if !hitName && !hitText && !hitId { return false }
            }
            return true
        }
    }

    private var modListView: some View {
        List {
            if viewModel.loadedMods.isEmpty {
                Text("Documents/Mods/ にインストールされた Mod パックはありません。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.loadedMods) { mod in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\(mod.name) v\(mod.version)")
                                .font(.headline)
                            Spacer()
                            Text(mod.enabled ? "有効" : "無効")
                                .font(.caption.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(mod.enabled ? Color.green.opacity(0.2) : Color.gray.opacity(0.2), in: Capsule())
                        }
                        Text("ID: \(mod.id) / 駒登録: \(mod.registeredPieceCount) / モード登録: \(mod.registeredModeCount)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        if let err = mod.loadError {
                            Text("読込エラー: \(err)")
                                .font(.caption2)
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func rarityChip(title: String, rarity: PieceRarity?) -> some View {
        let isSelected = (selectedRarity == rarity)
        return Button {
            selectedRarity = rarity
            viewModel.soundManager.playSE("se_select")
        } label: {
            Text(title)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.18), in: Capsule())
                .foregroundColor(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}
