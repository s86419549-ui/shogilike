import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

struct TitleView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.96, green: 0.85, blue: 0.34), Color(red: 0.84, green: 0.67, blue: 0.16)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 6) {
                        Text("将棋ライク")
                            .font(.system(size: 46, weight: .black))
                            .foregroundStyle(.black)
                        Text("ShogiLike Standalone Edition")
                            .font(.subheadline.bold())
                            .foregroundStyle(.black.opacity(0.65))
                        Text(viewModel.modeConfig.modeLabel)
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.15), in: Capsule())
                            .foregroundStyle(.black)
                    }
                    .padding(.top, 32)

                    Button {
                        viewModel.startOfficialGame()
                    } label: {
                        Text("はじめる")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: 260)
                            .padding(.vertical, 14)
                            .background(Color.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 14))
                    }

                    if viewModel.hasMidRunSave {
                        Button {
                            viewModel.resumeMidRun()
                        } label: {
                            Text("途中から再開")
                                .font(.headline.bold())
                                .foregroundStyle(.black)
                                .frame(maxWidth: 260)
                                .padding(.vertical, 10)
                                .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }

                    // モード・フラグ設定パネル
                    VStack(alignment: .leading, spacing: 10) {
                        Text("モード設定")
                            .font(.caption.bold())
                            .foregroundStyle(.black.opacity(0.75))

                        Picker("難易度", selection: Binding(
                            get: { viewModel.modeConfig.difficulty },
                            set: { viewModel.updateDifficulty($0) }
                        )) {
                            ForEach(Difficulty.allCases, id: \.self) { diff in
                                Text(diff.displayName).tag(diff)
                            }
                        }
                        .pickerStyle(.segmented)

                        Toggle("裏① 敵王城HP増", isOn: Binding(
                            get: { viewModel.modeConfig.backFlagEnemyCastleHP },
                            set: { viewModel.updateBackFlagEnemyCastleHP($0) }
                        ))
                        Toggle("裏② 自軍王城HP持越（初期10）", isOn: Binding(
                            get: { viewModel.modeConfig.backFlagPlayerCastleCarryOver },
                            set: { viewModel.updateBackFlagPlayerCastleCarryOver($0) }
                        ))
                        Toggle("シークレットを出す（初期1体）", isOn: Binding(
                            get: { viewModel.modeConfig.enableSecretDraft },
                            set: { viewModel.updateSecretDraft($0) }
                        ))
                        Toggle("敵専用駒使用可能モード", isOn: Binding(
                            get: { viewModel.modeConfig.enableEnemyOnlyPool },
                            set: { viewModel.updateEnemyOnlyPool($0) }
                        ))

                        Divider()

                        Toggle("妄想駒をプールに含める", isOn: Binding(
                            get: { viewModel.modeConfig.includeFanmadePieces },
                            set: { viewModel.updateIncludeFanmadePieces($0) }
                        ))

                        HStack {
                            Text("無効/無限表記")
                            Spacer()
                            Picker("無効/無限表記", selection: Binding(
                                get: { viewModel.settings.infinityNotation },
                                set: { viewModel.updateInfinityNotation($0) }
                            )) {
                                ForEach(InfinityNotation.allCases, id: \.self) { notation in
                                    Text(notation.displayName).tag(notation)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 100)
                        }

                        HStack {
                            Text("ステージパック")
                            Spacer()
                            Picker("ステージパック", selection: Binding(
                                get: { viewModel.modeConfig.stagePack },
                                set: { viewModel.updateStagePack($0) }
                            )) {
                                ForEach(StagePackID.allCases) { pack in
                                    Text(pack.displayName).tag(pack)
                                }
                            }
                            .tint(.black)
                        }
                    }
                    .font(.caption)
                    .padding(14)
                    .background(.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(.black)
                    .frame(maxWidth: 340)

                    if !viewModel.registeredModeIds.isEmpty {
                        VStack(spacing: 8) {
                            Text("Mod モード")
                                .font(.caption.bold())
                                .foregroundStyle(.black.opacity(0.7))
                            ForEach(viewModel.registeredModeIds, id: \.self) { modeId in
                                Button(modeId) {
                                    viewModel.startNewGame(modeId: modeId)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.indigo)
                            }
                        }
                    }

                    VStack(spacing: 4) {
                        Text("公式データ: \(viewModel.officialPieceCount)駒 / \(viewModel.officialStageCount)ステージ")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.black.opacity(0.75))
                        Text("妄想データ: \(viewModel.fanmadePieceCount)駒 / \(viewModel.fanmadeStageCount)ステージ")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.black.opacity(0.65))
                        Text("ロード済み Mod: \(viewModel.loadedMods.filter { $0.enabled }.count)/\(viewModel.loadedMods.count)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.black.opacity(0.65))
                        Text("Documents/Mods/ を自動読込")
                            .font(.caption2)
                            .foregroundStyle(.black.opacity(0.55))
                    }
                    .padding(.bottom, 24)
                }
                .padding(.horizontal)
            }
        }
    }
}
