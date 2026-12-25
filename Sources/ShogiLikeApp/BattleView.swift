import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

struct BattleView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var showSurrenderAlert = false

    var body: some View {
        VStack(spacing: 10) {
            // ヘッダー
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lv.\(viewModel.level) \(viewModel.currentStageName)")
                        .font(.headline)
                    if viewModel.isFanmadeActive {
                        Text("妄想モード")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.25), in: Capsule())
                    }
                }
                Spacer()
                Text("ターン: \(viewModel.turn)")
                    .font(.subheadline.bold())
                Spacer()
                Text("手数: \(viewModel.totalMoves)")
                    .font(.subheadline)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            // 選択中の駒詳細パネル
            pieceDetailCard
                .padding(.horizontal)

            if let banner = viewModel.lastVFXBanner {
                Text("VFX: \(banner)")
                    .font(.caption2.monospaced())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.purple.opacity(0.2), in: Capsule())
            }
            Text("BGM: \(viewModel.activeBGMTrackID)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)

            // 盤面
            boardGrid
                .padding(.horizontal, 10)

            // 操作ボタン
            HStack(spacing: 14) {
                Button("投了", role: .destructive) {
                    if viewModel.settings.confirmSurrenderDialog {
                        showSurrenderAlert = true
                    } else {
                        viewModel.resign()
                    }
                }
                .buttonStyle(.bordered)

                Button("途中保存") {
                    viewModel.saveMidRun()
                }
                .buttonStyle(.bordered)

                Button("パス") {
                    viewModel.passTurn()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.currentSide != .player)
            }

            // 下部コントロール & 行動ログ
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("BGM", isOn: $viewModel.isBGMEnabled)
                    Toggle("SE", isOn: $viewModel.isSEEnabled)
                    Toggle("振動", isOn: Binding(
                        get: { viewModel.settings.hapticsEnabled },
                        set: { viewModel.updateHapticsEnabled($0) }
                    ))
                    Toggle("高速", isOn: Binding(
                        get: { viewModel.settings.animationSpeed == .fast },
                        set: { viewModel.updateAnimationSpeed($0 ? .fast : .normal) }
                    ))
                }
                .font(.caption)
                .frame(width: 110)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(viewModel.actionLogs.suffix(12).enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.caption2.monospaced())
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(height: 92)
                .padding(6)
                .background(.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .background(backgroundGradient(for: viewModel.backgroundTheme).ignoresSafeArea())
        .alert("投了しますか？", isPresented: $showSurrenderAlert) {
            Button("キャンセル", role: .cancel) {}
            Button("投了する", role: .destructive) {
                viewModel.resign()
            }
        } message: {
            Text("このステージを投了してタイトルに戻ります。")
        }
    }

    private var pieceDetailCard: some View {
        HStack(spacing: 12) {
            if let piece = viewModel.selectedPiece {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("\(piece.definition.displayName)\(piece.promoted ? "（成）" : "")")
                            .font(.headline)
                        Text(piece.definition.rarity.displayName)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.1), in: Capsule())
                    }
                    Text("攻:\(piece.displayATK)  防:\(piece.displayDEF)  体:\(piece.displayHP(notation: viewModel.settings.infinityNotation))")
                        .font(.caption.monospaced())
                    if !piece.statusBadges.isEmpty {
                        Text(piece.statusBadges.joined(separator: " "))
                            .font(.caption2.bold())
                            .foregroundStyle(.purple)
                    }
                }
                Spacer()
                Text(piece.definition.abilityText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(4)
                    .frame(maxWidth: 165)
            } else {
                Text(viewModel.currentSide == .player ? "自分の駒をタップして移動" : "AI 思考中…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(10)
        .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
    }

    private var boardGrid: some View {
        let w = viewModel.board.width
        let h = viewModel.board.height
        return GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(w), geo.size.height / CGFloat(h))
            let badgeFont = max(6, min(9, cell * 0.16))
            VStack(spacing: w >= 11 ? 1 : 2) {
                ForEach(0..<h, id: \.self) { y in
                    HStack(spacing: w >= 11 ? 1 : 2) {
                        ForEach(0..<w, id: \.self) { x in
                            let pos = BoardPos(x: x, y: y)
                            let piece = viewModel.board.piece(at: pos)
                            let isSelected = viewModel.selectedPos == pos
                            let isMove = viewModel.legalDestinations.contains(pos)
                            let isAttack = viewModel.attackDestinations.contains(pos)
                            let tileStatus = viewModel.board.tileStatus(at: pos)

                            Button {
                                viewModel.handleTap(at: pos)
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: w >= 11 ? 3 : 6)
                                        .fill(tileBackground(isSelected: isSelected, isMove: isMove, isAttack: isAttack, hasStatus: tileStatus != nil))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: w >= 11 ? 3 : 6)
                                                .stroke(isSelected ? Color.yellow : Color.black.opacity(0.25), lineWidth: isSelected ? 3 : 1)
                                        )

                                    if let piece {
                                        VStack(spacing: 0) {
                                            Text(piece.definition.shortLabel)
                                                .font(.system(size: max(8, cell * 0.24), weight: .bold))
                                                .lineSpacing(-2)
                                                .minimumScaleFactor(0.5)
                                                .foregroundStyle(piece.isPromotedRedText ? .red : .black)
                                                .rotationEffect(.degrees(piece.side == .enemy ? 180 : 0))
                                        }
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(Color(red: 0.96, green: 0.85, blue: 0.56), in: RoundedRectangle(cornerRadius: w >= 11 ? 2 : 5))
                                        .padding(w >= 11 ? 1 : 3)

                                        if w <= 11 {
                                            VStack {
                                                HStack {
                                                    Text(piece.displayATK)
                                                        .font(.system(size: badgeFont, weight: .bold))
                                                        .foregroundStyle(.red)
                                                    Spacer()
                                                    Text(piece.displayHP(notation: viewModel.settings.infinityNotation))
                                                        .font(.system(size: badgeFont, weight: .bold))
                                                        .foregroundStyle(piece.resistances.contains(.damageImmune) ? .purple : .green)
                                                }
                                                Spacer()
                                                HStack {
                                                    Spacer()
                                                    Text(piece.displayDEF)
                                                        .font(.system(size: badgeFont, weight: .bold))
                                                        .foregroundStyle(.blue)
                                                }
                                            }
                                            .padding(w >= 9 ? 2 : 4)
                                        }
                                    }
                                }
                                .frame(width: cell - (w >= 11 ? 1 : 2), height: cell - (w >= 11 ? 1 : 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(CGFloat(w) / CGFloat(h), contentMode: .fit)
    }

    private func backgroundGradient(for theme: BackgroundTheme) -> LinearGradient {
        switch theme {
        case .pinkMagenta:
            return LinearGradient(colors: [Color(red: 0.99, green: 0.88, blue: 0.94), Color(red: 0.95, green: 0.78, blue: 0.88)], startPoint: .top, endPoint: .bottom)
        case .purpleLavender:
            return LinearGradient(colors: [Color(red: 0.92, green: 0.86, blue: 0.98), Color(red: 0.80, green: 0.72, blue: 0.94)], startPoint: .top, endPoint: .bottom)
        case .blueViolet:
            return LinearGradient(colors: [Color(red: 0.85, green: 0.88, blue: 0.98), Color(red: 0.74, green: 0.76, blue: 0.94)], startPoint: .top, endPoint: .bottom)
        case .deepIndigo:
            return LinearGradient(colors: [Color(red: 0.78, green: 0.80, blue: 0.94), Color(red: 0.62, green: 0.65, blue: 0.86)], startPoint: .top, endPoint: .bottom)
        case .crimsonSakura:
            return LinearGradient(colors: [Color(red: 0.96, green: 0.78, blue: 0.82), Color(red: 0.84, green: 0.56, blue: 0.64)], startPoint: .top, endPoint: .bottom)
        case .endgameWhiteSakura:
            return LinearGradient(colors: [Color(red: 0.98, green: 0.96, blue: 0.97), Color(red: 0.90, green: 0.88, blue: 0.92)], startPoint: .top, endPoint: .bottom)
        }
    }

    private func tileBackground(isSelected: Bool, isMove: Bool, isAttack: Bool, hasStatus: Bool) -> Color {
        if isAttack { return Color.red.opacity(0.45) }
        if isMove { return Color.yellow.opacity(0.45) }
        if isSelected { return Color.orange.opacity(0.4) }
        if hasStatus { return Color.purple.opacity(0.32) }
        return Color.white.opacity(0.45)
    }
}
