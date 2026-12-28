import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

/// ライブ盤面（勝利後は「勝利」バナー残留）上の半透明黒オーバーレイドラフト画面。
/// 上部の「配置場所：★」ミニ盤面プレビュー枠は完全廃止。
struct DraftView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        ZStack {
            // ライブ盤面＋勝利バナーを透かす半透明黒オーバーレイ
            Color.black.opacity(0.56)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                Spacer()

                // 中央: 大型フラット将棋駒 3枚（または裏最終戦前「希望」1枚単独）
                HStack(spacing: 16) {
                    ForEach(viewModel.draftChoices) { choice in
                        let isSelected = viewModel.selectedDraftChoice?.id == choice.id
                        let shown = viewModel.displayedDefinition(for: choice)
                        let isPreviewing = (viewModel.previewStepByChoiceId[choice.id] ?? 0) > 0

                        Button {
                            viewModel.selectDraftChoice(choice)
                        } label: {
                            VStack(spacing: 4) {
                                ShogiPieceView.from(
                                    definition: shown,
                                    isPromoted: isPreviewing || shown.acquisition == .promoted,
                                    showsStats: false,
                                    notation: viewModel.settings.infinityNotation,
                                    isSelected: isSelected
                                )
                                .frame(
                                    width: viewModel.draftChoices.count == 1 ? 132 : 98,
                                    height: viewModel.draftChoices.count == 1 ? 148 : 112
                                )
                                .scaleEffect(isSelected ? 1.06 : 1.0)
                                .animation(.easeOut(duration: 0.14), value: isSelected)

                                if shown.source == .fanmade {
                                    Text("妄想")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.pink.opacity(0.80), in: Capsule())
                                        .foregroundColor(.white)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)

                // 常時表示の独立案内文
                OutlinedText(
                    text: "編成に加える駒を選んでください",
                    font: .system(size: 16, weight: .black),
                    textColor: .white,
                    strokeColor: .black,
                    lineWidth: 1.8
                )
                .padding(.vertical, 2)

                // 下部: 統一詳細パネル（選択時のみ表示）
                if let choice = viewModel.selectedDraftChoice {
                    let shown = viewModel.displayedDefinition(for: choice)
                    let isPreviewing = (viewModel.previewStepByChoiceId[choice.id] ?? 0) > 0

                    PieceDetailPanelView(
                        definition: shown,
                        atkDisplay: shown.displayATK,
                        defDisplay: shown.displayDEF,
                        hpDisplay: shown.displayHP(notation: viewModel.settings.infinityNotation),
                        isPromoted: isPreviewing || shown.acquisition == .promoted,
                        isPreviewingPromotion: isPreviewing,
                        resistanceBadges: shown.resistances.badgeLabels,
                        hasPromotionChain: viewModel.hasPromotionChain(for: choice),
                        onCyclePromotion: { viewModel.cyclePromotionPreview(for: choice) },
                        panelHeight: 126
                    )
                    .padding(.horizontal, 12)

                    if viewModel.isUsingAutoDraftSlots {
                        // 枠なし・極太白文字＋太黒フチの「決定」ボタン
                        Button {
                            viewModel.confirmDraftChoice()
                        } label: {
                            OutlinedText(
                                text: "決定",
                                font: .system(size: 32, weight: .black, design: .serif),
                                textColor: .white,
                                strokeColor: .black,
                                lineWidth: 3.0
                            )
                            .padding(.horizontal, 36)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    } else {
                        freePlacementGrid
                    }
                } else {
                    Spacer().frame(height: 126)
                }

                Spacer(minLength: 16)
            }
        }
    }

    private var freePlacementGrid: some View {
        let w = viewModel.board.width
        let h = viewModel.board.height
        return VStack(spacing: 4) {
            Text("配置する空きマスをタップ")
                .font(.caption2.bold())
                .foregroundColor(.white.opacity(0.9))
            ForEach((h - 2)..<h, id: \.self) { y in
                HStack(spacing: 4) {
                    ForEach(0..<w, id: \.self) { x in
                        let pos = BoardPos(x: x, y: y)
                        let occupied = viewModel.engine.roster.contains(where: { $0.pos == pos }) || (x == w / 2 && y == h - 1)
                        Button {
                            viewModel.placeDraftPiece(at: pos)
                        } label: {
                            Text(occupied ? "済" : "+")
                                .font(.caption.bold())
                                .frame(width: 44, height: 34)
                                .background(occupied ? Color.gray.opacity(0.45) : Color.green.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                                .foregroundColor(.white)
                        }
                        .disabled(occupied)
                    }
                }
            }
        }
    }
}
