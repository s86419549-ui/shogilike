import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

struct TitleView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var fusumaOffsetRatio: CGFloat = 0.0
    @State private var isOpeningFusuma = false

    var body: some View {
        GeometryReader { geo in
            let halfW = geo.size.width * 0.5
            ZStack {
                // 襖の奥（開始時に露出）
                JapaneseFloralBackgroundView(theme: .pinkMagenta)

                // 左右の金市松模様の襖パネル
                HStack(spacing: 0) {
                    fusumaPanel(side: .leading, width: halfW, height: geo.size.height)
                        .offset(x: -halfW * fusumaOffsetRatio)
                    fusumaPanel(side: .trailing, width: halfW, height: geo.size.height)
                        .offset(x: halfW * fusumaOffsetRatio)
                }
                .ignoresSafeArea()

                // タイトルロゴ・ボタン・チェックボックス・スライダー・ライセンス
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
                        .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 4)

                        VStack(spacing: 10) {
                            Button {
                                openFusumaAndStart()
                            } label: {
                                OutlinedText(
                                    text: "はじめる",
                                    font: .system(size: 30, weight: .black, design: .serif),
                                    textColor: .white,
                                    strokeColor: .black,
                                    lineWidth: 2.6
                                )
                                .padding(.horizontal, 28)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                            .disabled(isOpeningFusuma)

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
                            }
                        }
                    }

                    Spacer()

                    // コンパクトな動画準拠チェックボックス群
                    VStack(alignment: .leading, spacing: 8) {
                        fusumaCheckbox(
                            label: "敵専用駒を出す",
                            isOn: Binding(
                                get: { viewModel.modeConfig.enableEnemyOnlyPool },
                                set: { viewModel.updateEnemyOnlyPool($0) }
                            )
                        )
                        fusumaCheckbox(
                            label: "シークレットを出す（表ノーマル限定）",
                            isOn: Binding(
                                get: { viewModel.modeConfig.enableSecretDraft },
                                set: { viewModel.updateSecretDraft($0) }
                            )
                        )
                        .opacity((viewModel.modeConfig.difficulty == .hard || viewModel.modeConfig.hasAnyBackFlag) && !viewModel.modeConfig.enableSecretDraft ? 0.68 : 1.0)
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

                    // 下部: 左に BGM/SE オレンジスライダー、右に ライセンス（Mod管理導線含む）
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

                        VStack(alignment: .trailing, spacing: 4) {
                            if viewModel.isFanmadeActive {
                                Text("妄想モードON")
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.purple.opacity(0.75), in: Capsule())
                                    .foregroundColor(.white)
                            }
                            Button {
                                viewModel.showLicenseMenu = true
                            } label: {
                                OutlinedText(
                                    text: "ライセンス",
                                    font: .system(size: 14, weight: .bold),
                                    textColor: .white,
                                    strokeColor: .black,
                                    lineWidth: 1.5
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
                }
                .opacity(Double(max(0, 1.0 - fusumaOffsetRatio * 1.4)))
            }
            .onAppear {
                fusumaOffsetRatio = 0.0
                isOpeningFusuma = false
            }
        }
        .sheet(isPresented: $viewModel.showLicenseMenu) {
            LicenseAndSubmenuSheet(viewModel: viewModel)
        }
    }

    private func openFusumaAndStart() {
        guard !isOpeningFusuma else { return }
        isOpeningFusuma = true
        let duration: Double = viewModel.isFastMode ? 0.25 : 0.55
        withAnimation(.easeInOut(duration: duration)) {
            fusumaOffsetRatio = 1.05
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            viewModel.startOfficialGame()
            fusumaOffsetRatio = 0.0
            isOpeningFusuma = false
        }
    }

    private func fusumaCheckbox(label: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    ShogiPieceShape()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 1.0, green: 0.72, blue: 0.34), Color(red: 0.90, green: 0.48, blue: 0.16)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(ShogiPieceShape().stroke(Color.black.opacity(0.6), lineWidth: 0.8))
                        .frame(width: 20, height: 22)
                    if isOn.wrappedValue {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .black))
                            .foregroundColor(.black)
                            .offset(y: 1.5)
                    }
                }

                OutlinedText(
                    text: label,
                    font: .system(size: 13.5, weight: .bold),
                    textColor: .white,
                    strokeColor: .black,
                    lineWidth: 1.3
                )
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

                // 左右の白い和雲装飾（動画準拠：下部のチェックボックスと重ならない位置）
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

            // 中央の太い黒い合わせ目
            HStack(spacing: 0) {
                if side == .leading {
                    Spacer()
                    Rectangle()
                        .fill(Color(red: 0.12, green: 0.11, blue: 0.10))
                        .frame(width: 9)
                } else {
                    Rectangle()
                        .fill(Color(red: 0.12, green: 0.11, blue: 0.10))
                        .frame(width: 9)
                    Spacer()
                }
            }

            // 左右の丸い黒い引き手
            VStack {
                Spacer()
                HStack {
                    if side == .leading {
                        Spacer()
                        hikiteHandle
                            .padding(.trailing, 32)
                    } else {
                        hikiteHandle
                            .padding(.leading, 32)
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
