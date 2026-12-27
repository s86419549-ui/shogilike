import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

struct BattleView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var showSurrenderAlert = false

    var body: some View {
        ZStack {
            JapaneseFloralBackgroundView(
                theme: viewModel.backgroundTheme,
                level: viewModel.engine.currentStage?.pack == "official" ? viewModel.level : nil
            )

            VStack(spacing: 6) {
                // ヘッダー: あなたのターン/相手のターン・Turn・Level
                HStack(spacing: 8) {
                    Text(viewModel.turnHeaderLabel)
                        .font(.system(size: 14, weight: .black))
                        .foregroundColor(viewModel.currentSide == .player ? Color(red: 0.08, green: 0.14, blue: 0.56) : Color(red: 0.72, green: 0.08, blue: 0.08))
                        .shadow(color: .white.opacity(0.75), radius: 1)

                    Spacer()

                    Text("Turn: \(viewModel.turn)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(headerTextColor)

                    Spacer()

                    HStack(spacing: 4) {
                        Text(viewModel.levelHeaderLabel)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(headerTextColor)
                        if viewModel.isFanmadeActive {
                            Text("妄想")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.purple.opacity(0.8), in: Capsule())
                                .foregroundColor(.white)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)

                // 上部詳細パネル（暗い半透明角丸＋白枠・5×5グリッド・スクロール・成りを見る）
                detailPanelArea
                    .padding(.horizontal, 10)

                // メイン盤面（白枠線＋敵陣薄青／自陣薄ピンク＋五角形駒＋VFX＋バナー）
                boardArea
                    .padding(.horizontal, 8)

                // 操作バー: 遊び方・赤字パス・投了
                HStack(spacing: 24) {
                    Button {
                        viewModel.showHowToPlay = true
                    } label: {
                        OutlinedText(
                            text: "遊び方",
                            font: .system(size: 19, weight: .black, design: .serif),
                            textColor: .black,
                            strokeColor: .white,
                            lineWidth: 2.0
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        viewModel.passTurn()
                    } label: {
                        OutlinedText(
                            text: "パス",
                            font: .system(size: 21, weight: .black, design: .serif),
                            textColor: viewModel.currentSide == .player ? Color(red: 0.78, green: 0.06, blue: 0.10) : .gray,
                            strokeColor: .white,
                            lineWidth: 2.2
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.currentSide != .player)

                    Button {
                        if viewModel.settings.confirmSurrenderDialog {
                            showSurrenderAlert = true
                        } else {
                            viewModel.resign()
                        }
                    } label: {
                        OutlinedText(
                            text: "投了",
                            font: .system(size: 19, weight: .black, design: .serif),
                            textColor: Color(red: 0.16, green: 0.18, blue: 0.56),
                            strokeColor: .white,
                            lineWidth: 2.0
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 2)

                // 下部: 左コンパクト設定 + 右カラーバトルログ
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        OrangeShogiSlider(
                            label: "BGM",
                            value: Binding(
                                get: { viewModel.bgmVolume },
                                set: { viewModel.updateBGMVolume($0) }
                            ),
                            trackWidth: 68
                        )
                        OrangeShogiSlider(
                            label: "SE",
                            value: Binding(
                                get: { viewModel.seVolume },
                                set: { viewModel.updateSEVolume($0) }
                            ),
                            trackWidth: 68
                        )
                        HStack(spacing: 4) {
                            miniChipButton(
                                title: viewModel.settings.hapticsEnabled ? "振動:有" : "振動:無",
                                action: { viewModel.updateHapticsEnabled(!viewModel.settings.hapticsEnabled) }
                            )
                            miniChipButton(
                                title: viewModel.settings.animationSpeed == .fast ? "演出:速" : "演出:普",
                                action: { viewModel.updateAnimationSpeed(viewModel.settings.animationSpeed == .fast ? .normal : .fast) }
                            )
                        }
                        HStack(spacing: 4) {
                            miniChipButton(title: "途中保存", action: { viewModel.saveMidRun() })
                        }
                    }
                    .frame(width: 124, alignment: .leading)

                    battleLogPanel
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }

            // 軽量トースト（手動攻撃不可・途中保存など）
            if let toast = viewModel.lastToastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.78), in: Capsule())
                        .padding(.bottom, 130)
                }
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $viewModel.showHowToPlay) {
            HowToPlaySheet()
        }
        .alert("投了しますか？", isPresented: $showSurrenderAlert) {
            Button("キャンセル", role: .cancel) {}
            Button("投了する", role: .destructive) {
                viewModel.resign()
            }
        } message: {
            Text("このステージを投了してタイトルに戻ります。")
        }
    }

    private var headerTextColor: Color {
        if viewModel.engine.currentStage?.pack == "official" {
            if (8...14).contains(viewModel.level) || viewModel.level == 16 {
                return .white
            }
            return Color(red: 0.08, green: 0.14, blue: 0.56)
        }
        switch viewModel.backgroundTheme {
        case .deepIndigo, .crimsonSakura:
            return .white
        default:
            return Color(red: 0.08, green: 0.14, blue: 0.56)
        }
    }

    @ViewBuilder
    private var detailPanelArea: some View {
        if let piece = viewModel.selectedPiece,
           let displayed = viewModel.battleDetailDisplayedDefinition {
            let isPreviewing = viewModel.battleDetailIsPreviewingPromotion
            PieceDetailPanelView(
                definition: displayed,
                atkDisplay: isPreviewing ? displayed.displayATK : piece.displayATK,
                defDisplay: isPreviewing ? displayed.displayDEF : piece.displayDEF,
                hpDisplay: isPreviewing
                    ? displayed.displayHP(notation: viewModel.settings.infinityNotation)
                    : piece.displayHP(notation: viewModel.settings.infinityNotation),
                isPromoted: isPreviewing || piece.isPromotedRedText,
                isPreviewingPromotion: isPreviewing,
                resistanceBadges: isPreviewing ? displayed.resistances.badgeLabels : piece.statusBadges,
                hasPromotionChain: viewModel.battleDetailHasPromotionChain,
                onCyclePromotion: { viewModel.cycleBattlePromotionPreview() },
                panelHeight: 116,
                isEnemy: piece.side == .enemy
            )
        } else {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lv.\(viewModel.level)「\(viewModel.currentStageName)」")
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                    Text(viewModel.currentSide == .player ? "駒をタップして移動・詳細確認" : "相手の手番を処理中…")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                }
                Spacer()
                if viewModel.engine.currentStage?.id == "official:stage:17" {
                    Text("希望耐久 \(min(viewModel.turn, 20))/20T")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.18), in: Capsule())
                        .foregroundColor(.white)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 116)
            .background(Color.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.75), lineWidth: 1.5))
        }
    }

    private var boardArea: some View {
        let w = viewModel.board.width
        let h = viewModel.board.height
        return GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(w), geo.size.height / CGFloat(h))
            let boardW = cell * CGFloat(w)
            let boardH = cell * CGFloat(h)

            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<h, id: \.self) { y in
                        HStack(spacing: 0) {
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
                                        Rectangle()
                                            .fill(tileColor(y: y, totalH: h, isSelected: isSelected, isMove: isMove, isAttack: isAttack, hasStatus: tileStatus != nil))
                                            .overlay(
                                                Rectangle()
                                                    .stroke(
                                                        isSelected ? Color.yellow : Color.white.opacity(0.85),
                                                        lineWidth: isSelected ? 2.5 : (w >= 11 ? 0.6 : 1.0)
                                                    )
                                            )

                                        if let piece {
                                            ShogiPieceView.from(
                                                instance: piece,
                                                notation: viewModel.settings.infinityNotation,
                                                isSelected: isSelected
                                            )
                                            .padding(w >= 11 ? 0.5 : 2.0)
                                        }

                                        if tileStatus?.name == "毒沼" {
                                            VStack {
                                                Spacer()
                                                HStack {
                                                    Text("毒")
                                                        .font(.system(size: max(6, cell * 0.18), weight: .black))
                                                        .foregroundColor(.purple)
                                                    Spacer()
                                                }
                                            }
                                            .padding(1)
                                        }

                                        if isAttack {
                                            Text("⚠️")
                                                .font(.system(size: max(7, cell * 0.21)))
                                                .offset(y: -cell * 0.36)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .frame(width: cell, height: cell)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .overlay(Rectangle().stroke(Color.white, lineWidth: 2))

                BoardVFXOverlay(
                    effects: viewModel.activeVFXEffects,
                    boardWidth: w,
                    boardHeight: h,
                    cellSize: cell
                )

                if let banner = viewModel.activeBanner, viewModel.phase == .battle {
                    BattleBannerOverlay(kind: banner)
                }
            }
            .frame(width: boardW, height: boardH)
            .position(x: geo.size.width * 0.5, y: geo.size.height * 0.5)
        }
        .aspectRatio(CGFloat(w) / CGFloat(h), contentMode: .fit)
    }

    private func tileColor(y: Int, totalH: Int, isSelected: Bool, isMove: Bool, isAttack: Bool, hasStatus: Bool) -> Color {
        if isSelected { return Color.yellow.opacity(0.70) }
        if isAttack { return Color(red: 1.0, green: 0.36, blue: 0.32).opacity(0.58) }
        if isMove { return Color.yellow.opacity(0.42) }
        if hasStatus { return Color.purple.opacity(0.45) }

        let mid = Double(totalH) / 2.0
        if Double(y) < mid - 0.5 {
            // 敵陣: 薄青〜紫
            return Color(red: 0.56, green: 0.66, blue: 0.98).opacity(0.45)
        } else if Double(y) > mid + 0.5 {
            // 自陣: 薄ピンク〜赤
            return Color(red: 0.98, green: 0.44, blue: 0.56).opacity(0.48)
        } else {
            return Color.white.opacity(0.24)
        }
    }

    private func miniChipButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.45), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    private var battleLogPanel: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(viewModel.actionLogs.suffix(18).reversed().enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(logColor(for: line))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(6)
        }
        .frame(height: 92)
        .background(Color.black.opacity(0.64), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.65), lineWidth: 1))
    }

    private func logColor(for line: String) -> Color {
        if line.contains("撃破") || line.contains("破壊") || line.contains("敗北") {
            return Color(red: 1.0, green: 0.48, blue: 0.48)
        }
        if line.contains("ダメージ") {
            return Color(red: 1.0, green: 0.78, blue: 0.42)
        }
        if line.contains("成った") || line.contains("変化") {
            return Color(red: 0.78, green: 0.72, blue: 1.0)
        }
        if line.contains("生成") || line.contains("回復") || line.contains("勝利") {
            return Color(red: 0.56, green: 0.96, blue: 0.68)
        }
        return .white.opacity(0.92)
    }
}
