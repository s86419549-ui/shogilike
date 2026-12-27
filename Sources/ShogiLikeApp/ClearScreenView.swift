import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

/// 完全制覇画面（黒画面 → 白文字「完全制覇」 → タップスキップ可能クレジット → アンロック通知 → 枠なし「タイトルに戻る」）。
/// 本家出典とスタンドアロン再実装・自作 MIDI/SoundFont 音源クレジットを明確に区分して表示する。
struct ClearScreenView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var stage: Int = 0
    @State private var creditsOffset: CGFloat = 280

    private let creditSections: [(heading: String, lines: [String])] = [
        ("将棋ライク Standalone Edition", []),
        ("参考原作・オリジナル", [
            "企画 / システム / グラフィック / モーションデザイン等: こめも・ぺんぎー",
            "参考オリジナルサウンド: DOVA-SYNDROME"
        ]),
        ("スタンドアロン再実装（本アプリ）", [
            "ゲームエンジン / UI・VFX: ShogiLikeEngine & ShogiLikeApp (Swift / SwiftUI)",
            "Mod 互換ランタイム: ShogiModPack v3.1.0 (loaderApi 1.0 / JavaScriptCore)"
        ]),
        ("自作音源パイプライン", [
            "作曲・編曲: assets_src/midi/*.mid (マルチトラック GM MIDI)",
            "レンダリング: FluidSynth + GeneralUser GS SoundFont",
            "マスタリング: FFmpeg loudnorm 192kbps MP3"
        ])
    ]

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    if stage < 2 {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            stage = 2
                        }
                    }
                }

            VStack(spacing: 22) {
                Spacer()

                if stage == 0 {
                    Text("完全制覇")
                        .font(.system(size: 56, weight: .black, design: .serif))
                        .foregroundColor(.white)
                        .transition(.opacity)
                } else if stage == 1 {
                    VStack(spacing: 18) {
                        ForEach(Array(creditSections.enumerated()), id: \.offset) { _, section in
                            VStack(spacing: 5) {
                                Text(section.heading)
                                    .font(.system(size: section.lines.isEmpty ? 22 : 16, weight: .bold))
                                    .foregroundColor(section.lines.isEmpty ? .white : Color(red: 1.0, green: 0.88, blue: 0.52))
                                ForEach(section.lines, id: \.self) { line in
                                    Text(line)
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.92))
                                        .multilineTextAlignment(.center)
                                }
                            }
                        }
                        Text("（画面タップでスキップ）")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.45))
                            .padding(.top, 10)
                    }
                    .padding(.horizontal, 24)
                    .offset(y: creditsOffset)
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

                    // 枠なし「タイトルに戻る」
                    Button {
                        viewModel.soundManager.playSE("se_select")
                        viewModel.returnToTitle()
                    } label: {
                        OutlinedText(
                            text: "タイトルに戻る",
                            font: .system(size: 24, weight: .black, design: .serif),
                            textColor: .white,
                            strokeColor: .black,
                            lineWidth: 2.0
                        )
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 18)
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
            viewModel.soundManager.playBGM("bgm_credits")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard stage == 0 else { return }
                withAnimation(.easeInOut(duration: 0.45)) {
                    stage = 1
                }
                withAnimation(.linear(duration: 5.5)) {
                    creditsOffset = -260
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 7.2) {
                guard stage < 2 else { return }
                withAnimation(.easeInOut(duration: 0.5)) {
                    stage = 2
                }
            }
        }
    }
}
