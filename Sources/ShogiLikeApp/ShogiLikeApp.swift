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
                    // 勝利後は「勝利」バナーを暗転の背後に残留させる
                    if viewModel.shouldShowVictoryUnderDraft {
                        VictoryShineBannerView(isFastMode: viewModel.isFastMode)
                            .allowsHitTesting(false)
                    }
                    DraftView(viewModel: viewModel)
                }

            case .victory:
                ClearScreenView(viewModel: viewModel)

            case .defeat:
                DefeatOverlayHost(viewModel: viewModel)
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

/// 敗北バナー表示後、1.40s（高速 0.70s）経過またはタップで途中保存削除済み状態のままタイトルへ戻る。
private struct DefeatOverlayHost: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var didReturn = false

    var body: some View {
        ZStack {
            BattleView(viewModel: viewModel)
                .allowsHitTesting(false)
            Color.black.opacity(0.60)
                .ignoresSafeArea()
            VStack(spacing: 24) {
                BattleBannerOverlay(kind: .defeat, isFastMode: viewModel.isFastMode)
                Text("タップしてタイトルへ戻る")
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.8))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            triggerReturn()
        }
        .onAppear {
            let delay = viewModel.isFastMode ? 0.70 : 1.40
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                triggerReturn()
            }
        }
    }

    private func triggerReturn() {
        guard !didReturn else { return }
        didReturn = true
        viewModel.returnToTitle()
    }
}
