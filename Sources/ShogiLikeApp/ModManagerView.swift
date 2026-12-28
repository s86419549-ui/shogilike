import SwiftUI

struct ModManagerView: View {
    @ObservedObject var viewModel: GameViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("フック発火回数（リアルタイム検証）") {
                    ForEach(viewModel.hookHitCounts.sorted(by: { $0.key < $1.key }), id: \.key) { key, count in
                        HStack {
                            Text(key).font(.subheadline.monospaced())
                            Spacer()
                            Text("\(count)").font(.subheadline.bold().monospaced())
                                .foregroundStyle(count > 0 ? .green : .secondary)
                        }
                    }
                }

                if !viewModel.profiles.isEmpty {
                    Section("プロファイル") {
                        ForEach(viewModel.profiles, id: \.name) { profile in
                            Button("適用: \(profile.name)") {
                                viewModel.applyProfile(profile)
                            }
                        }
                    }
                }

                Section("検出済み Mod (\(viewModel.loadedMods.filter { $0.enabled }.count)/\(viewModel.loadedMods.count))") {
                    if viewModel.loadedMods.isEmpty {
                        Text("Documents/Mods/ に Mod フォルダを配置して Reload してください。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.loadedMods) { mod in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(mod.name) v\(mod.version)")
                                        .font(.subheadline.bold())
                                    Text("\(mod.id)  pieces=\(mod.registeredPieceCount) modes=\(mod.registeredModeCount)")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                    if let err = mod.loadError {
                                        Text(err).font(.caption2).foregroundStyle(.red)
                                    }
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { mod.enabled },
                                    set: { viewModel.toggleMod(mod.id, enabled: $0) }
                                ))
                                .labelsHidden()
                            }
                        }
                    }
                }

                Section("最新ログ") {
                    ForEach(Array(viewModel.modLogs.suffix(30).reversed().enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption2.monospaced())
                    }
                }
            }
            .navigationTitle("ShogiLike Mod 管理")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reload") {
                        viewModel.reloadMods()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") {
                        dismiss()
                    }
                }
            }
        }
        .tint(Color(red: 0.78, green: 0.16, blue: 0.16))
    }
}
