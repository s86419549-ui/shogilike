import SwiftUI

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
        ZStack(alignment: .topTrailing) {
            Group {
                switch viewModel.phase {
                case .title:
                    TitleView(viewModel: viewModel)
                case .battle:
                    BattleView(viewModel: viewModel)
                case .draft:
                    DraftView(viewModel: viewModel)
                case .victory, .defeat:
                    BattleView(viewModel: viewModel)
                        .overlay(
                            VStack(spacing: 16) {
                                Text(viewModel.phase == .victory ? "勝利！" : "敗北…")
                                    .font(.largeTitle.bold())
                                    .foregroundStyle(.white)
                                Button("タイトルへ") {
                                    viewModel.returnToTitle()
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(32)
                            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 20))
                        )
                }
            }

            Button {
                viewModel.showModManager = true
            } label: {
                Text("SM")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.black.opacity(0.65), in: Circle())
            }
            .padding(.top, 12)
            .padding(.trailing, 14)
        }
        .sheet(isPresented: $viewModel.showModManager) {
            ModManagerView(viewModel: viewModel)
        }
    }
}
