import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

/// 再利用可能な和風金市松・すやり霞襖パネル（TitleView 背景・RootView 遷移共用）。
struct FusumaDoorsOverlay: View {
    let offsetRatio: CGFloat

    var body: some View {
        GeometryReader { geo in
            let halfW = geo.size.width * 0.5
            HStack(spacing: 0) {
                fusumaPanel(side: .leading, width: halfW, height: geo.size.height)
                    .offset(x: -halfW * offsetRatio)
                fusumaPanel(side: .trailing, width: halfW, height: geo.size.height)
                    .offset(x: halfW * offsetRatio)
            }
        }
        .ignoresSafeArea()
    }

    private enum FusumaSide {
        case leading, trailing
    }

    private func fusumaPanel(side: FusumaSide, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            // 細かい上品な黄金市松模様＋曲線で繋がる本格和風すやり霞
            Canvas { context, size in
                let tile: CGFloat = 14
                let cols = Int(ceil(size.width / tile))
                let rows = Int(ceil(size.height / tile))
                let goldLight = Color(red: 0xFB / 255.0, green: 0xE3 / 255.0, blue: 0x70 / 255.0)
                let goldDark = Color(red: 0xDF / 255.0, green: 0xB6 / 255.0, blue: 0x38 / 255.0)
                for r in 0..<rows {
                    for c in 0..<cols {
                        let color = (r + c) % 2 == 0 ? goldLight : goldDark
                        let rect = CGRect(x: CGFloat(c) * tile, y: CGFloat(r) * tile, width: tile, height: tile)
                        context.fill(Path(rect), with: .color(color))
                    }
                }

                // 曲線で繋がったすやり霞（白雲・縁の淡金影付き）
                let mistPath = buildSuyariGasumi(side: side, size: size)
                context.fill(mistPath, with: .color(Color.white.opacity(0.88)))
                context.stroke(mistPath, with: .color(Color(red: 0.90, green: 0.78, blue: 0.42).opacity(0.55)), lineWidth: 1.0)
            }

            // 中央の細身黒合わせ縁（各襖 5.5pt）
            HStack(spacing: 0) {
                if side == .leading {
                    Spacer()
                    Rectangle()
                        .fill(Color(red: 0.11, green: 0.09, blue: 0.08))
                        .frame(width: 5.5)
                } else {
                    Rectangle()
                        .fill(Color(red: 0.11, green: 0.09, blue: 0.08))
                        .frame(width: 5.5)
                    Spacer()
                }
            }

            // 左右の丸い引き手（ロゴとチェックボックスの間の空き帯 y=0.44h に配置）
            VStack(spacing: 0) {
                Spacer().frame(height: height * 0.44)
                HStack {
                    if side == .leading {
                        Spacer()
                        hikiteHandle.padding(.trailing, 22)
                    } else {
                        hikiteHandle.padding(.leading, 22)
                        Spacer()
                    }
                }
                Spacer()
            }
        }
        .frame(width: width, height: height)
    }

    private func buildSuyariGasumi(side: FusumaSide, size: CGSize) -> Path {
        let w = size.width
        let h = size.height
        let yTop = h * 0.48
        var p = Path()

        if side == .leading {
            // 上帯 -> くびれ -> 下帯が一筆で滑らかに連なるすやり霞
            p.move(to: CGPoint(x: -4, y: yTop))
            p.addLine(to: CGPoint(x: w * 0.62, y: yTop))
            p.addCurve(
                to: CGPoint(x: w * 0.62, y: yTop + 18),
                control1: CGPoint(x: w * 0.76, y: yTop),
                control2: CGPoint(x: w * 0.76, y: yTop + 18)
            )
            p.addLine(to: CGPoint(x: w * 0.28, y: yTop + 18))
            p.addCurve(
                to: CGPoint(x: w * 0.28, y: yTop + 34),
                control1: CGPoint(x: w * 0.16, y: yTop + 18),
                control2: CGPoint(x: w * 0.16, y: yTop + 34)
            )
            p.addLine(to: CGPoint(x: w * 0.78, y: yTop + 34))
            p.addCurve(
                to: CGPoint(x: w * 0.78, y: yTop + 52),
                control1: CGPoint(x: w * 0.90, y: yTop + 34),
                control2: CGPoint(x: w * 0.90, y: yTop + 52)
            )
            p.addLine(to: CGPoint(x: w * 0.36, y: yTop + 52))
            p.addCurve(
                to: CGPoint(x: w * 0.36, y: yTop + 68),
                control1: CGPoint(x: w * 0.24, y: yTop + 52),
                control2: CGPoint(x: w * 0.24, y: yTop + 68)
            )
            p.addLine(to: CGPoint(x: w * 0.54, y: yTop + 68))
            p.addCurve(
                to: CGPoint(x: w * 0.54, y: yTop + 82),
                control1: CGPoint(x: w * 0.65, y: yTop + 68),
                control2: CGPoint(x: w * 0.65, y: yTop + 82)
            )
            p.addLine(to: CGPoint(x: -4, y: yTop + 82))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: w + 4, y: yTop + 6))
            p.addLine(to: CGPoint(x: w * 0.36, y: yTop + 6))
            p.addCurve(
                to: CGPoint(x: w * 0.36, y: yTop + 24),
                control1: CGPoint(x: w * 0.22, y: yTop + 6),
                control2: CGPoint(x: w * 0.22, y: yTop + 24)
            )
            p.addLine(to: CGPoint(x: w * 0.72, y: yTop + 24))
            p.addCurve(
                to: CGPoint(x: w * 0.72, y: yTop + 40),
                control1: CGPoint(x: w * 0.84, y: yTop + 24),
                control2: CGPoint(x: w * 0.84, y: yTop + 40)
            )
            p.addLine(to: CGPoint(x: w * 0.22, y: yTop + 40))
            p.addCurve(
                to: CGPoint(x: w * 0.22, y: yTop + 58),
                control1: CGPoint(x: w * 0.10, y: yTop + 40),
                control2: CGPoint(x: w * 0.10, y: yTop + 58)
            )
            p.addLine(to: CGPoint(x: w * 0.64, y: yTop + 58))
            p.addCurve(
                to: CGPoint(x: w * 0.64, y: yTop + 74),
                control1: CGPoint(x: w * 0.76, y: yTop + 58),
                control2: CGPoint(x: w * 0.76, y: yTop + 74)
            )
            p.addLine(to: CGPoint(x: w * 0.44, y: yTop + 74))
            p.addCurve(
                to: CGPoint(x: w * 0.44, y: yTop + 88),
                control1: CGPoint(x: w * 0.33, y: yTop + 74),
                control2: CGPoint(x: w * 0.33, y: yTop + 88)
            )
            p.addLine(to: CGPoint(x: w + 4, y: yTop + 88))
            p.closeSubpath()
        }
        return p
    }

    private var hikiteHandle: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.20, green: 0.16, blue: 0.13))
                .frame(width: 38, height: 38)
            Circle()
                .stroke(Color.black, lineWidth: 2.2)
                .frame(width: 38, height: 38)
            Circle()
                .stroke(Color(red: 0.85, green: 0.72, blue: 0.38).opacity(0.45), lineWidth: 1.0)
                .frame(width: 28, height: 28)
        }
    }
}

struct TitleView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var isOpeningFusuma = false
    @State private var uiHidden = false

    // クリアデータ検知モーダル状態（0.17s scale 0.6→1.0 出現 / 0.10s 退場）
    @State private var showClearPrompt = false
    @State private var clearPromptScale: CGFloat = 0.6
    @State private var clearPromptOpacity: Double = 0.0
    @State private var clearPromptSelectYes: Bool = true
    @State private var editedPlayerName: String = ""

    var body: some View {
        ZStack {
            // 閉じた金市松・すやり霞襖
            FusumaDoorsOverlay(offsetRatio: 0.0)

            // タイトルUI（ロゴ・はじめるを上部、引き手を中央の空き帯、チェック群を下部へ分離）
            VStack(spacing: 0) {
                Spacer()
                    .frame(minHeight: 42, maxHeight: 110)

                VStack(spacing: 18) {
                    OutlinedText(
                        text: "将棋ライク",
                        font: .system(size: 56, weight: .black, design: .serif),
                        textColor: .white,
                        strokeColor: .black,
                        lineWidth: 4.2
                    )

                    VStack(spacing: 8) {
                        Button {
                            onStartTapped()
                        } label: {
                            OutlinedText(
                                text: "はじめる",
                                font: .system(size: 32, weight: .black, design: .serif),
                                textColor: .white,
                                strokeColor: .black,
                                lineWidth: 3.0
                            )
                            .padding(.horizontal, 28)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                        .disabled(isOpeningFusuma || showClearPrompt)

                        if viewModel.hasMidRunSave {
                            Button {
                                viewModel.resumeMidRun()
                            } label: {
                                OutlinedText(
                                    text: "途中から再開",
                                    font: .system(size: 16, weight: .bold),
                                    textColor: Color(red: 1.0, green: 0.94, blue: 0.65),
                                    strokeColor: .black,
                                    lineWidth: 1.8
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(isOpeningFusuma || showClearPrompt)
                        }
                    }
                }

                Spacer(minLength: 96)

                // チェックボックス群（橙駒＋ON時赤チェック、妄想切替を公式と分離配置）
                VStack(alignment: .leading, spacing: 5.5) {
                    fusumaCheckbox(
                        label: "敵専用駒を出す",
                        isOn: Binding(
                            get: { viewModel.modeConfig.enableEnemyOnlyPool },
                            set: { viewModel.updateEnemyOnlyPool($0) }
                        )
                    )
                    fusumaCheckbox(
                        label: "シークレット（ノーマル限定。コンティニュー出来ない）",
                        isOn: Binding(
                            get: { viewModel.modeConfig.enableSecretDraft },
                            set: { viewModel.updateSecretDraft($0) }
                        )
                    )
                    .opacity((viewModel.modeConfig.difficulty == .hard || viewModel.modeConfig.hasAnyBackFlag) && !viewModel.modeConfig.enableSecretDraft ? 0.62 : 1.0)
                    fusumaCheckbox(
                        label: "敵王城の体力がレベルに応じて増加",
                        isOn: Binding(
                            get: { viewModel.modeConfig.backFlagEnemyCastleHP },
                            set: { viewModel.updateBackFlagEnemyCastleHP($0) }
                        )
                    )
                    fusumaCheckbox(
                        label: "自軍王城の体力持ち越し（初期HP10）",
                        isOn: Binding(
                            get: { viewModel.modeConfig.backFlagPlayerCastleCarryOver },
                            set: { viewModel.updateBackFlagPlayerCastleCarryOver($0) }
                        )
                    )
                    fusumaCheckbox(
                        label: "ハードモード（ゴールドレアが出現しない）",
                        isOn: Binding(
                            get: { viewModel.modeConfig.difficulty == .hard },
                            set: { viewModel.updateDifficulty($0 ? .hard : .normal) }
                        )
                    )
                    fusumaCheckbox(
                        label: "妄想駒を出す（公式と分離）",
                        isOn: Binding(
                            get: { viewModel.modeConfig.includeFanmadePieces },
                            set: { viewModel.updateIncludeFanmadePieces($0) }
                        )
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.bottom, 14)

                // 下部: 左に BGM/SE スライダー、右にサブメニュー（図鑑・Mod管理・名前変更・ライセンス）
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        OrangeShogiSlider(
                            label: "BGM",
                            value: Binding(
                                get: { viewModel.bgmVolume },
                                set: { viewModel.updateBGMVolume($0) }
                            ),
                            trackWidth: 88
                        )
                        OrangeShogiSlider(
                            label: "SE",
                            value: Binding(
                                get: { viewModel.seVolume },
                                set: { viewModel.updateSEVolume($0) }
                            ),
                            trackWidth: 88
                        )
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 5) {
                        if viewModel.isFanmadeActive {
                            Text("妄想モードON")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.purple.opacity(0.80), in: Capsule())
                                .foregroundColor(.white)
                        }
                        HStack(spacing: 12) {
                            subMenuButton("図鑑") {
                                viewModel.showEncyclopedia = true
                            }
                            subMenuButton("Mod管理") {
                                viewModel.showModManager = true
                            }
                        }
                        HStack(spacing: 12) {
                            subMenuButton("名前変更") {
                                editedPlayerName = viewModel.settings.playerName
                                viewModel.showPlayerNameAlert = true
                            }
                            subMenuButton("ライセンス") {
                                viewModel.showLicenseMenu = true
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
            .opacity(uiHidden ? 0.0 : 1.0)

            // クリアデータ検知モーダル
            if showClearPrompt {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                clearDataModal
                    .scaleEffect(clearPromptScale)
                    .opacity(clearPromptOpacity)
            }
        }
        .onAppear {
            isOpeningFusuma = false
            uiHidden = false
            showClearPrompt = false
            viewModel.soundManager.playBGM("bgm_title")
        }
        .sheet(isPresented: $viewModel.showLicenseMenu) {
            LicenseAndSubmenuSheet(viewModel: viewModel)
        }
        .alert("プレイヤー名変更", isPresented: $viewModel.showPlayerNameAlert) {
            TextField("プレイヤー名", text: $editedPlayerName)
            Button("キャンセル", role: .cancel) {}
            Button("OK") {
                viewModel.updatePlayerName(editedPlayerName)
            }
        } message: {
            Text("クリア記録に保存される名前を入力してください。")
        }
    }

    // MARK: - クリアデータ検知モーダル

    private var clearDataModal: some View {
        VStack(spacing: 16) {
            Text("クリアデータを検知しました。\nゴールドレアが出なくなる\n高難易度モードで始めますか？")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            HStack(spacing: 32) {
                Button {
                    clearPromptSelectYes = true
                    dismissClearPromptAndOpenFusuma(enableHard: true)
                } label: {
                    HStack(spacing: 4) {
                        Text(clearPromptSelectYes ? "▶" : "  ")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Text("はい")
                            .font(.system(size: 18, weight: .black))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    clearPromptSelectYes = false
                    dismissClearPromptAndOpenFusuma(enableHard: false)
                } label: {
                    HStack(spacing: 4) {
                        Text(!clearPromptSelectYes ? "▶" : "  ")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Text("いいえ")
                            .font(.system(size: 18, weight: .black))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 22)
        .background(Color.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white, lineWidth: 2))
        .padding(.horizontal, 28)
    }

    private func onStartTapped() {
        guard !isOpeningFusuma, !showClearPrompt else { return }
        if viewModel.hasOfficialClearData
            && !viewModel.modeConfig.enableSecretDraft
            && viewModel.modeConfig.difficulty == .normal
            && viewModel.settings.showClearDataHardPrompt {
            clearPromptSelectYes = true
            clearPromptScale = 0.6
            clearPromptOpacity = 0.0
            showClearPrompt = true
            let dur = viewModel.isFastMode ? 0.10 : 0.17
            withAnimation(.easeOut(duration: dur)) {
                clearPromptScale = 1.0
                clearPromptOpacity = 1.0
            }
        } else {
            openFusumaAndStart()
        }
    }

    private func dismissClearPromptAndOpenFusuma(enableHard: Bool) {
        viewModel.soundManager.playSE("se_select")
        if enableHard {
            viewModel.updateDifficulty(.hard)
        }
        let closeDur = viewModel.isFastMode ? 0.06 : 0.10
        withAnimation(.easeIn(duration: closeDur)) {
            clearPromptScale = 0.6
            clearPromptOpacity = 0.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + closeDur) {
            showClearPrompt = false
            openFusumaAndStart()
        }
    }

    /// UIフェードアウト直後に RootView 側の襖オーバーレイへ引き渡し、背後に DraftView を描画したまま開く
    private func openFusumaAndStart() {
        guard !isOpeningFusuma else { return }
        isOpeningFusuma = true
        let fadeDur = viewModel.isFastMode ? 0.06 : 0.12
        withAnimation(.easeOut(duration: fadeDur)) {
            uiHidden = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + fadeDur) {
            viewModel.beginFusumaTransitionToDraft()
        }
    }

    private func subMenuButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            viewModel.soundManager.playSE("se_select")
            action()
        } label: {
            OutlinedText(
                text: title,
                font: .system(size: 13.5, weight: .bold),
                textColor: .white,
                strokeColor: .black,
                lineWidth: 1.5
            )
        }
        .buttonStyle(.plain)
    }

    private func fusumaCheckbox(label: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
            viewModel.soundManager.playSE("se_select")
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    ShogiPieceShape()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0xF6 / 255.0, green: 0xA9 / 255.0, blue: 0x69 / 255.0),
                                         Color(red: 0xF2 / 255.0, green: 0x9D / 255.0, blue: 0x58 / 255.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 21, height: 23)
                    if isOn.wrappedValue {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .black))
                            .foregroundColor(ShogiPalette.statATK)
                            .offset(y: 1.5)
                    }
                }

                OutlinedText(
                    text: label,
                    font: .system(size: 12.2, weight: .bold),
                    textColor: .white,
                    strokeColor: .black,
                    lineWidth: 1.3
                )
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
        }
        .buttonStyle(.plain)
    }
}
