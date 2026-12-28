import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

struct BattleView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var showSurrenderAlert = false
    @State private var boardZoom: CGFloat = 1.0
    @State private var boardPan: CGSize = .zero
    @GestureState private var gestureZoom: CGFloat = 1.0
    @GestureState private var gesturePan: CGSize = .zero

    var body: some View {
        ZStack {
            JapaneseFloralBackgroundView(
                theme: viewModel.backgroundTheme,
                level: viewModel.engine.currentStage?.pack == "official" ? viewModel.level : nil
            )

            VStack(spacing: 6) {
                // ヘッダー: 左 Level / 中央 ターン / 右 合計手数（すべて白文字＋極太黒フチ）
                headerBar
                    .padding(.horizontal, 12)
                    .padding(.top, 6)

                // 上部詳細パネル（未選択時は完全透明の固定高さスペース、選択後は敵ターンでも維持）
                detailPanelArea
                    .padding(.horizontal, 10)

                // メイン盤面エリア（陣地ティント・⚠️危険予告・スライド移動・VFX・バナー）
                boardArea
                    .padding(.horizontal, 8)

                // 盤面直下の操作バー: 左 青「投了」 / 右 赤「パス」（敵ターン中は完全非表示）
                HStack {
                    Button {
                        if viewModel.settings.confirmSurrenderDialog {
                            showSurrenderAlert = true
                        } else {
                            viewModel.resign()
                        }
                    } label: {
                        OutlinedText(
                            text: "投了",
                            font: .system(size: 22, weight: .black, design: .serif),
                            textColor: ShogiPalette.buttonBlue,
                            strokeColor: .white,
                            lineWidth: 2.4
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        viewModel.passTurn()
                    } label: {
                        OutlinedText(
                            text: "パス",
                            font: .system(size: 22, weight: .black, design: .serif),
                            textColor: ShogiPalette.buttonRed,
                            strokeColor: .white,
                            lineWidth: 2.4
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .opacity(viewModel.currentSide == .player && viewModel.phase == .battle ? 1.0 : 0.0)
                    .allowsHitTesting(viewModel.currentSide == .player && viewModel.phase == .battle)
                }
                .padding(.horizontal, 18)

                // 下部2カラムUI: 左 コントロール / 右 白背景・降順・陣営色分けバトルログ
                HStack(alignment: .bottom, spacing: 8) {
                    lowerLeftControls
                        .frame(width: 176, alignment: .leading)

                    battleLogPanel
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }

            // 開始!! 4段階演出 / 勝利シャインスイープ
            if let banner = viewModel.activeBanner, viewModel.phase == .battle {
                BattleBannerOverlay(kind: banner, isFastMode: viewModel.isFastMode)
                    .id(viewModel.activeBannerToken)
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
        .onAppear {
            if viewModel.phase == .battle {
                viewModel.ensureBattleBGMPlaying()
            }
        }
        .onChange(of: viewModel.board.width) { _ in
            boardZoom = 1.0
            boardPan = .zero
        }
    }

    // MARK: - ヘッダー

    private var headerBar: some View {
        VStack(spacing: 3) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    OutlinedText(
                        text: viewModel.levelHeaderLabel,
                        font: .system(size: 16, weight: .black),
                        textColor: .white,
                        strokeColor: .black,
                        lineWidth: 2.4
                    )
                    if viewModel.isFanmadeActive {
                        Text("妄想")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.purple.opacity(0.85), in: Capsule())
                            .foregroundColor(.white)
                    }
                    if !viewModel.activeModPackIDs.isEmpty {
                        Text("Mod")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.blue.opacity(0.85), in: Capsule())
                            .foregroundColor(.white)
                    }
                }

                Spacer()

                OutlinedText(
                    text: "ターン：\(viewModel.turn)",
                    font: .system(size: 16, weight: .black),
                    textColor: .white,
                    strokeColor: .black,
                    lineWidth: 2.4
                )

                Spacer()

                OutlinedText(
                    text: "合計手数：\(viewModel.totalMoves)",
                    font: .system(size: 15, weight: .black),
                    textColor: .white,
                    strokeColor: .black,
                    lineWidth: 2.4
                )
            }

            // 特殊カウントピル（必要ステージのみ）
            if viewModel.engine.currentStage?.id == "official:stage:17" || viewModel.umayaRemainingTurns != nil {
                HStack(spacing: 8) {
                    if let remain = viewModel.umayaRemainingTurns {
                        Text("救世まで残り \(remain) T")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: 1))
                            .foregroundColor(.white)
                    }
                    if viewModel.engine.currentStage?.id == "official:stage:17" {
                        Text("希望耐久 \(min(viewModel.turn, 20)) / 20 T")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.68), in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: 1))
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }

    // MARK: - 上部詳細パネル（未選択時は完全透過）

    @ViewBuilder
    private var detailPanelArea: some View {
        if let piece = viewModel.inspectedPiece,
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
                panelHeight: 118,
                isEnemy: piece.side == .enemy
            )
        } else {
            // 未選択時は完全に透明・非表示（固定高さの透過スペースのみ確保）
            Color.clear
                .frame(height: 118)
        }
    }

    // MARK: - メイン盤面

    private var boardArea: some View {
        let w = viewModel.board.width
        let h = viewModel.board.height
        let supportsZoom = (w >= 11)
        let activeScale = max(1.0, min(3.2, boardZoom * gestureZoom))
        let activeOffset = CGSize(
            width: boardPan.width + gesturePan.width,
            height: boardPan.height + gesturePan.height
        )

        return GeometryReader { geo in
            let cell = min(geo.size.width / CGFloat(w), geo.size.height / CGFloat(h))
            let boardW = cell * CGFloat(w)
            let boardH = cell * CGFloat(h)

            ZStack(alignment: .topLeading) {
                ZStack {
                    // 下層: 静的陣地ティント & タップ判定グリッド
                    VStack(spacing: 0) {
                        ForEach(0..<h, id: \.self) { y in
                            HStack(spacing: 0) {
                                ForEach(0..<w, id: \.self) { x in
                                    let pos = BoardPos(x: x, y: y)
                                    let isSelected = viewModel.selectedPos == pos
                                    let isMove = viewModel.legalDestinations.contains(pos)
                                    let isAttack = viewModel.attackDestinations.contains(pos)
                                    let isEnemyThreat = isMove && viewModel.enemyThreatenedPositions.contains(pos)
                                    let isWarningTile = viewModel.warningTilePositions.contains(pos)
                                    let tileStatus = viewModel.board.tileStatus(at: pos)

                                    Button {
                                        viewModel.handleTap(at: pos)
                                    } label: {
                                        ZStack {
                                            Rectangle()
                                                .fill(tileColor(y: y, totalH: h, isSelected: isSelected, isMove: isMove, isAttack: isAttack, hasStatus: tileStatus != nil))

                                            // 用途A・B 統合表示（重複描画を防止）
                                            if isEnemyThreat || isWarningTile {
                                                Text("⚠️")
                                                    .font(.system(size: max(9, cell * (isEnemyThreat ? 0.40 : 0.34))))
                                                    .opacity(isEnemyThreat ? 0.78 : 0.86)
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
                                        }
                                        .frame(width: cell, height: cell)
                                        .overlay(
                                            Rectangle()
                                                .stroke(
                                                    isAttack
                                                        ? Color(red: 1.0, green: 0.22, blue: 0.28)
                                                        : (isSelected ? Color.yellow : Color.white.opacity(0.85)),
                                                    lineWidth: isAttack ? 2.5 : (isSelected ? 2.4 : 0.8)
                                                )
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // 中層: 駒レイヤー（easeOut 0.12s / 高速0.06s スライド + 攻撃ランジ踏み込み、タップ透過）
                    ZStack {
                        ForEach(viewModel.board.pieces) { piece in
                            let isSelected = (viewModel.selectedPos == piece.pos)
                            let lunge = viewModel.lungeOffsets[piece.uid] ?? .zero
                            ShogiPieceView.from(
                                instance: piece,
                                notation: viewModel.settings.infinityNotation,
                                isSelected: isSelected
                            )
                            .frame(width: cell, height: cell)
                            .offset(x: lunge.width * cell * 0.34, y: lunge.height * cell * 0.34)
                            .position(
                                x: (CGFloat(piece.pos.x) + 0.5) * cell,
                                y: (CGFloat(piece.pos.y) + 0.5) * cell
                            )
                            .animation(
                                .easeOut(duration: viewModel.isFastMode ? 0.06 : 0.12),
                                value: piece.pos
                            )
                            .animation(
                                .easeOut(duration: viewModel.isFastMode ? 0.05 : 0.10),
                                value: lunge
                            )
                        }
                    }
                    .frame(width: boardW, height: boardH)
                    .allowsHitTesting(false)

                    // 上層: VFX レイヤー（斬撃・グロー球・爆発・ビーム・数値ポップアップ）
                    BoardVFXOverlay(
                        effects: viewModel.activeVFXEffects,
                        boardWidth: w,
                        boardHeight: h,
                        cellSize: cell,
                        isFastMode: viewModel.isFastMode
                    )
                    .frame(width: boardW, height: boardH)
                    .zIndex(10)
                }
                .frame(width: boardW, height: boardH)
                .overlay(Rectangle().stroke(Color.white, lineWidth: 1.0))
                .scaleEffect(supportsZoom ? activeScale : 1.0)
                .offset(supportsZoom && activeScale > 1.01 ? activeOffset : .zero)
                .gesture(
                    MagnificationGesture()
                        .updating($gestureZoom) { value, state, _ in
                            if supportsZoom { state = value }
                        }
                        .onEnded { value in
                            if supportsZoom {
                                boardZoom = max(1.0, min(3.2, boardZoom * value))
                                if boardZoom <= 1.02 { boardPan = .zero }
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture()
                        .updating($gesturePan) { value, state, _ in
                            if supportsZoom && boardZoom > 1.02 {
                                state = value.translation
                            }
                        }
                        .onEnded { value in
                            if supportsZoom && boardZoom > 1.02 {
                                boardPan.width += value.translation.width
                                boardPan.height += value.translation.height
                            }
                        }
                )
                .clipped()
                .position(x: geo.size.width * 0.5, y: geo.size.height * 0.5)

                // 敵手番中: 盤面左上に赤文字＋白フチ「AI思考中...」
                if viewModel.currentSide == .enemy && viewModel.phase == .battle {
                    OutlinedText(
                        text: "AI思考中...",
                        font: .system(size: 16, weight: .black),
                        textColor: ShogiPalette.buttonRed,
                        strokeColor: .white,
                        lineWidth: 2.0
                    )
                    .padding(.leading, 8)
                    .padding(.top, 6)
                    .allowsHitTesting(false)
                }

                // 11筋 / 19×19 ズームリセットボタン
                if supportsZoom && boardZoom > 1.05 {
                    VStack {
                        HStack {
                            Spacer()
                            Button("全体表示") {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    boardZoom = 1.0
                                    boardPan = .zero
                                }
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.75), in: Capsule())
                            .overlay(Capsule().stroke(Color.white, lineWidth: 1))
                        }
                        Spacer()
                    }
                    .padding(6)
                }
            }
        }
        .aspectRatio(CGFloat(w) / CGFloat(h), contentMode: .fit)
    }

    private func tileColor(y: Int, totalH: Int, isSelected: Bool, isMove: Bool, isAttack: Bool, hasStatus: Bool) -> Color {
        if isSelected { return Color.yellow.opacity(0.70) }
        if isAttack { return Color(red: 0.96, green: 0.14, blue: 0.24).opacity(0.84) }
        if isMove { return Color.yellow.opacity(0.56) }
        if hasStatus { return Color.purple.opacity(0.45) }

        if y < 2 {
            // 敵陣上2段: 濃い青紫 #3A1EB8 (0.72)
            return ShogiPalette.territoryEnemy.opacity(0.72)
        } else if y >= totalH - 2 {
            // 自陣下2段: 濃いローズピンク #D82848 (0.68)
            return ShogiPalette.territoryPlayer.opacity(0.68)
        } else {
            // 中央段: ほぼ透明（桜背景が透ける）
            return Color.white.opacity(0.08)
        }
    }

    // MARK: - 下部左カラムコントロール

    private var lowerLeftControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 上段: BGM スライダー + 振動 [有り/無し]（黒背景チップなし）
            HStack(spacing: 4) {
                OrangeShogiSlider(
                    label: "BGM",
                    value: Binding(
                        get: { viewModel.bgmVolume },
                        set: { viewModel.updateBGMVolume($0) }
                    ),
                    trackWidth: 62
                )
                Button {
                    viewModel.updateHapticsEnabled(!viewModel.settings.hapticsEnabled)
                } label: {
                    OutlinedText(
                        text: viewModel.settings.hapticsEnabled ? "振動 [有り]" : "振動 [無し]",
                        font: .system(size: 11.5, weight: .black),
                        textColor: .white,
                        strokeColor: .black,
                        lineWidth: 1.4
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
                .buttonStyle(.plain)
            }

            // 中段: SE スライダー + 速度 [普通/高速]（黒背景チップなし）
            HStack(spacing: 4) {
                OrangeShogiSlider(
                    label: "SE",
                    value: Binding(
                        get: { viewModel.seVolume },
                        set: { viewModel.updateSEVolume($0) }
                    ),
                    trackWidth: 62
                )
                Button {
                    viewModel.updateAnimationSpeed(viewModel.settings.animationSpeed == .fast ? .normal : .fast)
                } label: {
                    OutlinedText(
                        text: viewModel.settings.animationSpeed == .fast ? "速度 [高速]" : "速度 [普通]",
                        font: .system(size: 11.5, weight: .black),
                        textColor: .white,
                        strokeColor: .black,
                        lineWidth: 1.4
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
                .buttonStyle(.plain)
            }

            // 下段: 赤 #E62020 + 太白フチの「遊び方」「途中保存」
            HStack(spacing: 14) {
                Button {
                    viewModel.showHowToPlay = true
                } label: {
                    OutlinedText(
                        text: "遊び方",
                        font: .system(size: 16, weight: .black, design: .serif),
                        textColor: ShogiPalette.buttonRed,
                        strokeColor: .white,
                        lineWidth: 2.0
                    )
                }
                .buttonStyle(.plain)

                Button {
                    viewModel.saveMidRun()
                } label: {
                    OutlinedText(
                        text: "途中保存",
                        font: .system(size: 16, weight: .black, design: .serif),
                        textColor: ShogiPalette.buttonRed,
                        strokeColor: .white,
                        lineWidth: 2.0
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - 下部右カラム（白背景・降順・陣営色分けバトルログ）

    private var battleLogPanel: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(viewModel.battleLogEntries.reversed())) { entry in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.text)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(logColor(for: entry.side))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3.5)

                        Divider()
                            .background(Color.gray.opacity(0.35))
                    }
                }
            }
        }
        .frame(height: 92)
        .background(Color.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.65), lineWidth: 1))
    }

    private func logColor(for side: Side?) -> Color {
        switch side {
        case .player: return ShogiPalette.logPlayerBlue
        case .enemy: return ShogiPalette.logEnemyRed
        case nil: return Color(white: 0.22)
        }
    }
}
