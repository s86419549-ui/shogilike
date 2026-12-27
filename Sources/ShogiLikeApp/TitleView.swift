import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

struct TitleView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var fusumaOffsetRatio: CGFloat = 0.0
    @State private var isOpeningFusuma = false
    @State private var uiHidden = false

    // クリアデータ検知モーダル状態（0.17s scale 0.6→1.0 出現 / 0.10s 退場）
    @State private var showClearPrompt = false
    @State private var clearPromptScale: CGFloat = 0.6
    @State private var clearPromptOpacity: Double = 0.0
    @State private var clearPromptSelectYes: Bool = true
    @State private var editedPlayerName: String = ""

    var body: some View {
        GeometryReader { geo in
            let halfW = geo.size.width * 0.5
            ZStack {
                // 襖の奥（開始時に露出）
                JapaneseFloralBackgroundView(theme: .pinkMagenta)

                // 左右の金市松模様の襖パネル（中央黒縁を保持したまま開く）
                HStack(spacing: 0) {
                    fusumaPanel(side: .leading, width: halfW, height: geo.size.height)
                        .offset(x: -halfW * fusumaOffsetRatio)
                    fusumaPanel(side: .trailing, width: halfW, height: geo.size.height)
                        .offset(x: halfW * fusumaOffsetRatio)
                }
                .ignoresSafeArea()

                // タイトルUI
                VStack(spacing: 0) {
                    Spacer()

                    VStack(spacing: 22) {
                        OutlinedText(
                            text: "将棋ライク",
                            font: .system(size: 56, weight: .black, design: .serif),
                            textColor: .white,
                            strokeColor: .black,
                            lineWidth: 3.8
                        )

                        VStack(spacing: 10) {
                            Button {
                                onStartTapped()
                            } label: {
                                OutlinedText(
                                    text: "はじめる",
                                    font: .system(size: 32, weight: .black, design: .serif),
                                    textColor: .white,
                                    strokeColor: .black,
                                    lineWidth: 2.8
                                )
                                .padding(.horizontal, 28)
                                .padding(.vertical, 8)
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

                    Spacer()

                    // チェックボックス群（橙駒＋ON時赤チェック）
                    VStack(alignment: .leading, spacing: 8) {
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
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)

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
                fusumaOffsetRatio = 0.0
                isOpeningFusuma = false
                uiHidden = false
                showClearPrompt = false
                viewModel.soundManager.playBGM("bgm_title")
            }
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

    /// 20fps実測タイムライン: UIフェードアウト → 0.30sのタメ → easeInOut 0.65s 襖オープン
    private func openFusumaAndStart() {
        guard !isOpeningFusuma else { return }
        isOpeningFusuma = true
        let pauseDur: Double = viewModel.isFastMode ? 0.10 : 0.30
        let slideDur: Double = viewModel.isFastMode ? 0.25 : 0.65

        withAnimation(.easeOut(duration: viewModel.isFastMode ? 0.08 : 0.18)) {
            uiHidden = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + pauseDur) {
            viewModel.soundManager.playSE("se_fusuma_open")
            withAnimation(.easeInOut(duration: slideDur)) {
                fusumaOffsetRatio = 1.06
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + slideDur) {
                viewModel.startOfficialGame()
                fusumaOffsetRatio = 0.0
                uiHidden = false
                isOpeningFusuma = false
            }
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
                    font: .system(size: 12.5, weight: .bold),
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

    private enum FusumaSide {
        case leading, trailing
    }

    private func fusumaPanel(side: FusumaSide, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            // 金市松模様
            Canvas { context, size in
                let tile: CGFloat = 18
                let cols = Int(ceil(size.width / tile))
                let rows = Int(ceil(size.height / tile))
                let goldLight = Color(red: 0.98, green: 0.88, blue: 0.38)
                let goldDark = Color(red: 0.86, green: 0.71, blue: 0.20)
                for r in 0..<rows {
                    for c in 0..<cols {
                        let color = (r + c) % 2 == 0 ? goldLight : goldDark
                        let rect = CGRect(x: CGFloat(c) * tile, y: CGFloat(r) * tile, width: tile, height: tile)
                        context.fill(Path(rect), with: .color(color))
                    }
                }

                // 白い和雲装飾
                let cloudColor = Color.white.opacity(0.86)
                let baseY = size.height * 0.52
                if side == .leading {
                    let bars: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                        (0.00, 0.00, 0.68, 15),
                        (0.06, 0.032, 0.48, 13),
                        (0.00, 0.068, 0.76, 16),
                        (0.12, 0.104, 0.44, 13)
                    ]
                    for (rx, dy, rw, h) in bars {
                        let rect = CGRect(x: size.width * rx, y: baseY + size.height * dy, width: size.width * rw, height: h)
                        context.fill(Path(roundedRect: rect, cornerRadius: h * 0.5), with: .color(cloudColor))
                    }
                } else {
                    let bars: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                        (0.32, 0.01, 0.68, 16),
                        (0.46, 0.045, 0.54, 13),
                        (0.22, 0.082, 0.78, 16),
                        (0.38, 0.118, 0.62, 13)
                    ]
                    for (rx, dy, rw, h) in bars {
                        let rect = CGRect(x: size.width * rx, y: baseY + size.height * dy, width: size.width * rw, height: h)
                        context.fill(Path(roundedRect: rect, cornerRadius: h * 0.5), with: .color(cloudColor))
                    }
                }
            }

            // 中央の黒い合わせ縁（スライド時もそれぞれの端に保持）
            HStack(spacing: 0) {
                if side == .leading {
                    Spacer()
                    Rectangle()
                        .fill(Color(red: 0.10, green: 0.09, blue: 0.08))
                        .frame(width: 9)
                } else {
                    Rectangle()
                        .fill(Color(red: 0.10, green: 0.09, blue: 0.08))
                        .frame(width: 9)
                    Spacer()
                }
            }

            // 左右の丸い引き手
            VStack {
                Spacer()
                HStack {
                    if side == .leading {
                        Spacer()
                        hikiteHandle.padding(.trailing, 32)
                    } else {
                        hikiteHandle.padding(.leading, 32)
                        Spacer()
                    }
                }
                .padding(.bottom, height * 0.23)
            }
        }
        .frame(width: width, height: height)
    }

    private var hikiteHandle: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.22, green: 0.18, blue: 0.15))
                .frame(width: 44, height: 44)
            Circle()
                .stroke(Color.black, lineWidth: 2.5)
                .frame(width: 44, height: 44)
            Circle()
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
                .frame(width: 34, height: 34)
        }
    }
}
