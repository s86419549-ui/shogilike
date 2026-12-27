import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

/// `BattleView` の上に半透明暗幕として重なる本家準拠のドラフトオーバーレイ。
struct DraftView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        ZStack {
            // 背後 BattleView をうっすら透かす暗幕
            Color.black.opacity(0.58)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                // ヘッダー情報（動画準拠）
                HStack {
                    Text(viewModel.turnHeaderLabel)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                    Spacer()
                    Text("Turn: \(viewModel.turn)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                    Spacer()
                    Text(viewModel.levelHeaderLabel)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                // 上部: 2段構成のミニ配置プレビュー（次に追加される枠を黄色ハイライト）
                miniPlacementPreview
                    .padding(.horizontal, 14)

                // 中央: 大きな五角形の将棋駒カード（3択／希望1択）
                Spacer(minLength: 4)

                HStack(spacing: 14) {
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
                                .frame(width: viewModel.draftChoices.count == 1 ? 128 : 96, height: viewModel.draftChoices.count == 1 ? 140 : 108)
                                .scaleEffect(isSelected ? 1.06 : 1.0)
                                .shadow(color: isSelected ? Color.yellow.opacity(0.85) : Color.black.opacity(0.45), radius: isSelected ? 10 : 4)
                                .animation(.easeOut(duration: 0.14), value: isSelected)

                                if shown.source == .fanmade {
                                    Text("妄想")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.pink.opacity(0.75), in: Capsule())
                                        .foregroundColor(.white)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)

                Spacer(minLength: 4)

                // 下部: 未選択時メッセージ / 選択時は暗い半透明詳細パネル + 決定ボタン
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
                        Button {
                            viewModel.confirmDraftChoice()
                        } label: {
                            OutlinedText(
                                text: "決定",
                                font: .system(size: 28, weight: .black, design: .serif),
                                textColor: .white,
                                strokeColor: .black,
                                lineWidth: 2.5
                            )
                            .padding(.horizontal, 40)
                            .padding(.vertical, 7)
                            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.88), lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    } else {
                        freePlacementGrid
                    }
                } else {
                    Text("編成に加える駒を選んでください")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .shadow(color: .black, radius: 2)
                        .padding(.vertical, 28)
                }

                // 下部 BGM / SE コンパクトスライダー
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        OrangeShogiSlider(
                            label: "BGM",
                            value: Binding(
                                get: { viewModel.bgmVolume },
                                set: { viewModel.updateBGMVolume($0) }
                            ),
                            trackWidth: 74
                        )
                        OrangeShogiSlider(
                            label: "SE",
                            value: Binding(
                                get: { viewModel.seVolume },
                                set: { viewModel.updateSEVolume($0) }
                            ),
                            trackWidth: 74
                        )
                    }
                    Spacer()
                    Text(viewModel.nextDraftSlotLabel)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.9))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }

            // ステージクリア直後のみ短時間フェード表示（カードに重ならないようタップ透過）
            if viewModel.shouldShowVictoryUnderDraft {
                BattleBannerOverlay(kind: .victory)
                    .scaleEffect(0.82)
                    .offset(y: -48)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
    }

    private var miniPlacementPreview: some View {
        let cols = viewModel.previewBoardWidth
        let highlight = viewModel.nextDraftHighlightPos
        let cell: CGFloat = cols >= 9 ? 31 : (cols >= 7 ? 36 : 42)
        let nextStage = viewModel.engine.stageRepository.officialStage(level: min(viewModel.isInitialDraft ? 1 : viewModel.level + 1, 17))

        return VStack(spacing: 4) {
            Text("配置場所：")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 2) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(0..<cols, id: \.self) { x in
                            let isHighlight = (highlight?.x == x && highlight?.y == row)
                            let isKing = (row == 1 && x == cols / 2)
                            let placedName = existingPieceName(row: row, x: x, stage: nextStage)
                            ZStack {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(isHighlight ? Color.yellow.opacity(0.88) : Color.white.opacity(0.22))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .stroke(isHighlight ? Color.orange : Color.white.opacity(0.55), lineWidth: isHighlight ? 2 : 0.8)
                                    )
                                if isKing {
                                    Text("王城")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.black)
                                        .padding(2)
                                        .background(Color(red: 0.99, green: 0.72, blue: 0.40), in: RoundedRectangle(cornerRadius: 2))
                                } else if let placedName {
                                    Text(String(placedName.prefix(2)))
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundColor(.white)
                                } else if isHighlight {
                                    Text("★")
                                        .font(.system(size: 11, weight: .black))
                                        .foregroundColor(.black)
                                }
                            }
                            .frame(width: cell, height: cell * 0.78)
                        }
                    }
                }
            }
            .padding(6)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.5), lineWidth: 1))
        }
    }

    private func existingPieceName(row: Int, x: Int, stage: StageDefinition?) -> String? {
        guard let stage else { return nil }
        let rowKey = row == 0 ? "front" : "back"
        for (pickIdx, defId) in viewModel.engine.pickedRoster.enumerated() {
            if let slot = stage.playerSlots.first(where: { $0.pickIndex == pickIdx }),
               slot.row == rowKey && slot.x == x {
                return viewModel.engine.pieceRepository.definition(for: defId).displayName
            }
        }
        return nil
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
