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
                    // 勝利後は「勝利」バナーを暗転の背後に残留させ、シャインスイープを妨げずに見せる
                    if viewModel.shouldShowVictoryUnderDraft {
                        VictoryShineBannerView(isFastMode: viewModel.isFastMode)
                            .allowsHitTesting(false)
                    }
                    DraftView(viewModel: viewModel)
                        .opacity(viewModel.draftOverlayOpacity)
                        .allowsHitTesting(viewModel.draftOverlayOpacity > 0.5)
                }

            case .victory:
                ClearScreenView(viewModel: viewModel)

            case .defeat:
                DefeatOverlayHost(viewModel: viewModel)
            }

            // 襖トランジション（DraftView を背後に描画したまま左右へスライドオープン）
            if viewModel.isFusumaOverlayVisible {
                FusumaDoorsOverlay(offsetRatio: viewModel.fusumaOffsetRatio)
                    .allowsHitTesting(true)
                    .zIndex(50)
            }
        }
        .sheet(isPresented: $viewModel.showModManager) {
            ModManagerView(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showEncyclopedia) {
            EncyclopediaView(viewModel: viewModel)
        }
    }
}

/// 敗北バナー表示後、通常時は 1.40s（高速 0.70s）経過またはタップでタイトルへ戻る。
/// `凶真` 等で `hasUnlimitedRetry == true` の場合は自動帰還を止め、同ステージ再挑戦ボタンとタイトルへ戻るボタンを表示する。
private struct DefeatOverlayHost: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var didReturn = false

    var body: some View {
        ZStack {
            BattleView(viewModel: viewModel)
                .allowsHitTesting(false)
            Color.black.opacity(0.60)
                .ignoresSafeArea()
            VStack(spacing: 20) {
                BattleBannerOverlay(kind: .defeat, isFastMode: viewModel.isFastMode)

                if viewModel.hasUnlimitedRetry {
                    Text("凶真効果：リトライ無制限")
                        .font(.caption.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color(red: 1.0, green: 0.80, blue: 0.25))
                        )
                        .overlay(
                            Capsule()
                                .stroke(Color.black, lineWidth: 2)
                        )

                    VStack(spacing: 12) {
                        Button {
                            didReturn = true
                            viewModel.retryCurrentStage()
                        } label: {
                            Text("同じステージを再挑戦")
                                .font(.headline.bold())
                                .foregroundColor(.white)
                                .frame(minWidth: 220)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color(red: 0.90, green: 0.42, blue: 0.08))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.black, lineWidth: 2.5)
                                )
                        }

                        Button {
                            triggerReturn()
                        } label: {
                            Text("タイトルへ戻る")
                                .font(.subheadline.bold())
                                .foregroundColor(.white.opacity(0.92))
                                .frame(minWidth: 180)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color.black.opacity(0.55))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.white.opacity(0.5), lineWidth: 1.5)
                                )
                        }
                    }
                } else {
                    Text("タップしてタイトルへ戻る")
                        .font(.caption.bold())
                        .foregroundColor(.white.opacity(0.8))
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if !viewModel.hasUnlimitedRetry {
                triggerReturn()
            }
        }
        .onAppear {
            guard !viewModel.hasUnlimitedRetry else { return }
            let delay = viewModel.isFastMode ? 0.70 : 1.40
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if !viewModel.hasUnlimitedRetry {
                    triggerReturn()
                }
            }
        }
    }

    private func triggerReturn() {
        guard !didReturn else { return }
        didReturn = true
        viewModel.returnToTitle()
    }
}
