import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

@main
struct ShogiLikeApp: App {
    @StateObject private var viewModel = GameViewModel()

    var body: some Scene {
        WindowGroup {
            RootView(viewModel: viewModel)
        }
    }
}

struct RootView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        ZStack {
            switch viewModel.phase {
            case .title:
                TitleView(viewModel: viewModel)

            case .battle:
                BattleView(viewModel: viewModel)

            case .draft:
                ZStack {
                    BattleView(viewModel: viewModel)
                        .allowsHitTesting(false)
                    DraftView(viewModel: viewModel)
                }

            case .victory:
                ClearScreenView(viewModel: viewModel)

            case .defeat:
                ZStack {
                    BattleView(viewModel: viewModel)
                        .allowsHitTesting(false)
                    Color.black.opacity(0.55)
                        .ignoresSafeArea()
                    VStack(spacing: 24) {
                        BattleBannerOverlay(kind: .defeat)
                        Button {
                            viewModel.returnToTitle()
                        } label: {
                            OutlinedText(
                                text: "タイトルに戻る",
                                font: .system(size: 20, weight: .bold),
                                textColor: .white,
                                strokeColor: .black,
                                lineWidth: 1.6
                            )
                            .padding(.horizontal, 26)
                            .padding(.vertical, 10)
                            .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.65), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .sheet(isPresented: $viewModel.showModManager) {
            ModManagerView(viewModel: viewModel)
        }
    }
}

/// 動画 `36:53`〜`37:14` 準拠の完全制覇画面。
struct ClearScreenView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var showThankYou = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()

                if !showThankYou {
                    Text("完全制覇")
                        .font(.system(size: 56, weight: .black, design: .serif))
                        .foregroundColor(.white)
                        .transition(.opacity)
                } else {
                    Text("Thank you for playing!")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(.white)

                    if !viewModel.newlyUnlockedMessages.isEmpty {
                        VStack(spacing: 6) {
                            ForEach(viewModel.newlyUnlockedMessages, id: \.self) { msg in
                                Text(msg)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(Color(red: 1.0, green: 0.90, blue: 0.45))
                            }
                        }
                        .padding(.top, 4)
                    } else {
                        Text("\(viewModel.modeConfig.modeLabel) クリア（\(viewModel.turn)ターン / \(viewModel.totalMoves)手）")
                            .font(.subheadline)
                            .foregroundColor(.white.opacity(0.8))
                    }

                    Button {
                        viewModel.returnToTitle()
                    } label: {
                        Text("タイトルに戻る")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 28)
                            .padding(.vertical, 12)
                            .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.65), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 14)
                }

                Spacer()

                HStack {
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
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                withAnimation(.easeInOut(duration: 0.5)) {
                    showThankYou = true
                }
            }
        }
    }
}
