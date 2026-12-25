import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

struct DraftView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text(viewModel.isInitialDraft ? "最初の駒を 1 体選択" : "勝利！次の駒を 1 体選択")
                    .font(.title2.bold())
                Text(viewModel.nextDraftSlotLabel)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 20)

            // 選択カード（1〜3択）
            HStack(alignment: .top, spacing: 8) {
                ForEach(viewModel.draftChoices) { choice in
                    let isSelected = viewModel.selectedDraftChoice?.id == choice.id
                    let shown = viewModel.displayedDefinition(for: choice)
                    let isPreviewing = (viewModel.previewStepByChoiceId[choice.id] ?? 0) > 0

                    VStack(spacing: 6) {
                        Button {
                            viewModel.selectDraftChoice(choice)
                        } label: {
                            VStack(spacing: 6) {
                                HStack(spacing: 4) {
                                    Text(shown.rarity.displayName)
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(.black.opacity(0.14), in: Capsule())
                                    if shown.source == .fanmade {
                                        Text("妄想")
                                            .font(.system(size: 9, weight: .bold))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 2)
                                            .background(Color.purple.opacity(0.25), in: Capsule())
                                    }
                                }

                                Text(shown.displayName)
                                    .font(.headline.bold())
                                    .foregroundStyle(.black)
                                if isPreviewing {
                                    Text("成りプレビュー")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.purple)
                                }

                                Text("攻:\(shown.displayATK) 防:\(shown.displayDEF) 体:\(shown.displayHP(notation: viewModel.settings.infinityNotation))")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.black.opacity(0.8))

                                let badges = shown.resistances.badgeLabels
                                if !badges.isEmpty {
                                    Text(badges.prefix(2).joined(separator: " / "))
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(.indigo)
                                }

                                Text(shown.abilityText.isEmpty ? "通常移動駒" : shown.abilityText)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.black.opacity(0.72))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(5)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, minHeight: 156, alignment: .top)
                            .background(rarityBackground(shown.rarity), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isSelected ? Color.black : Color.black.opacity(0.15), lineWidth: isSelected ? 3 : 1)
                            )
                        }
                        .buttonStyle(.plain)

                        if viewModel.hasPromotionChain(for: choice) {
                            Button {
                                viewModel.cyclePromotionPreview(for: choice)
                            } label: {
                                Text("▼ 成りを見る")
                                    .font(.caption2.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .background(Color.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                                    .foregroundStyle(.black)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 10)

            if viewModel.isUsingAutoDraftSlots {
                Button {
                    viewModel.confirmDraftChoice()
                } label: {
                    Text(viewModel.selectedDraftChoice.map { "「\($0.definition.displayName)」で出撃" } ?? "駒を選択してください")
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .frame(maxWidth: 280)
                        .padding(.vertical, 12)
                        .background(
                            viewModel.selectedDraftChoice != nil ? Color.black.opacity(0.88) : Color.gray,
                            in: RoundedRectangle(cornerRadius: 12)
                        )
                }
                .disabled(viewModel.selectedDraftChoice == nil)
                .padding(.top, 8)
            } else {
                Text("配置する自陣の空きマス（下2段）をタップ")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                let w = viewModel.board.width
                let h = viewModel.board.height
                VStack(spacing: 4) {
                    ForEach((h - 2)..<h, id: \.self) { y in
                        HStack(spacing: 4) {
                            ForEach(0..<w, id: \.self) { x in
                                let pos = BoardPos(x: x, y: y)
                                let occupied = viewModel.engine.roster.contains(where: { $0.pos == pos }) || (x == w / 2 && y == h - 1)
                                Button {
                                    viewModel.placeDraftPiece(at: pos)
                                } label: {
                                    Text(occupied ? "済" : "+")
                                        .font(.headline)
                                        .frame(width: 54, height: 54)
                                        .background(occupied ? Color.gray.opacity(0.35) : Color.green.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                                }
                                .disabled(occupied || viewModel.selectedDraftChoice == nil)
                            }
                        }
                    }
                }
            }

            Spacer()
        }
        .background(Color(red: 0.99, green: 0.93, blue: 0.85).ignoresSafeArea())
    }

    private func rarityBackground(_ rarity: PieceRarity) -> Color {
        switch rarity {
        case .common: return Color(red: 0.96, green: 0.93, blue: 0.84)
        case .silver: return Color(red: 0.86, green: 0.89, blue: 0.94)
        case .gold: return Color(red: 0.98, green: 0.87, blue: 0.42)
        case .secret: return Color(red: 0.92, green: 0.82, blue: 0.98)
        case .specialColor: return Color(red: 0.98, green: 0.78, blue: 0.74)
        }
    }
}
