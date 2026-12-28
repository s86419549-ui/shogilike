import Foundation
import AVFoundation
#if canImport(UIKit)
import UIKit
#endif

/// MIDI → SoundFont → MP3 フラットバンドル音源とハプティクスを一元管理するマネージャー。
/// - `AVAudioSession.Category.ambient` でサイレントスイッチを尊重
/// - 二次音量カーブ (`gain = slider^2`, `0.0` でミュート)
/// - レガシー BGM 名の自動エイリアス解決
/// - ジングル切替時のバトル BGM フェードアウト & 割り込み・フォアグラウンド復帰自動再開
/// - 未配置スロットはサイレントで無視しクラッシュさせない
@MainActor
final class SoundAndHapticsManager {
    static let shared = SoundAndHapticsManager()

    private var bgmPlayer: AVAudioPlayer?
    private var fadingOutPlayer: AVAudioPlayer?
    private var currentBGMTrackID: String?
    private var sePlayers: [AVAudioPlayer] = []
    private var bgmSlider: Double = 0.7
    private var seSlider: Double = 0.8
    private var hapticsEnabled: Bool = true
    private var notificationObservers: [NSObjectProtocol] = []

    private let nonLoopingBGMTracks: Set<String> = [
        "bgm_victory",
        "bgm_defeat"
    ]

    private let legacyBGMAliases: [String: String] = [
        "bgm_battle_normal": "bgm_battle_early",
        "bgm_shining_star": "bgm_override_shining_star",
        "bgm_star_mario": "bgm_override_hoshi_mari",
        "bgm_hero": "bgm_override_hope"
    ]

    private init() {
        configureAudioSession()
        registerLifecycleObservers()
    }

    private func configureAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // オーディオセッション初期化に失敗してもアプリ本体をクラッシュさせない
        }
        #endif
    }

    private func activateAudioSession() {
        #if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // サイレントフォールバック
        }
        #endif
    }

    private func registerLifecycleObservers() {
        #if os(iOS)
        let center = NotificationCenter.default
        let interruptObs = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor [weak self] in
                guard let self,
                      let raw = typeRaw,
                      let type = AVAudioSession.InterruptionType(rawValue: raw),
                      type == .ended else {
                    return
                }
                self.resumeLoopingBGMIfNeeded()
            }
        }
        let fgObs = center.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.resumeLoopingBGMIfNeeded()
            }
        }
        notificationObservers.append(interruptObs)
        notificationObservers.append(fgObs)
        #endif
    }

    private func resumeLoopingBGMIfNeeded() {
        activateAudioSession()
        let gain = quadraticGain(for: bgmSlider)
        guard gain > 0.0,
              let track = currentBGMTrackID,
              !nonLoopingBGMTracks.contains(track) else {
            return
        }
        if let player = bgmPlayer {
            player.volume = gain
            if !player.isPlaying {
                player.play()
            }
        } else {
            playBGM(track, forceRestart: false)
        }
    }

    private func normalizedTrackID(_ raw: String) -> String {
        legacyBGMAliases[raw] ?? raw
    }

    private func quadraticGain(for slider: Double) -> Float {
        let clamped = min(max(slider, 0.0), 1.0)
        if clamped <= 0.001 { return 0.0 }
        return Float(clamped * clamped)
    }

    private func resolveAudioURL(slot: String) -> URL? {
        if let flat = Bundle.main.url(forResource: slot, withExtension: "mp3") {
            return flat
        }
        if let nested = Bundle.main.url(forResource: slot, withExtension: "mp3", subdirectory: "Audio") {
            return nested
        }
        return nil
    }

    // MARK: - 設定同期

    func updateBGMVolume(_ slider: Double) {
        let clamped = min(max(slider, 0.0), 1.0)
        bgmSlider = clamped
        let gain = quadraticGain(for: clamped)
        bgmPlayer?.volume = gain
        if gain == 0.0 {
            if bgmPlayer?.isPlaying == true {
                bgmPlayer?.pause()
            }
        } else if let player = bgmPlayer, !player.isPlaying, currentBGMTrackID != nil {
            if player.numberOfLoops == -1 {
                activateAudioSession()
                player.play()
            }
        }
    }

    func updateSEVolume(_ slider: Double) {
        seSlider = min(max(slider, 0.0), 1.0)
        let gain = quadraticGain(for: seSlider)
        for p in sePlayers {
            p.volume = gain
        }
    }

    func updateHapticsEnabled(_ enabled: Bool) {
        hapticsEnabled = enabled
    }

    // MARK: - BGM 再生

    func playBGM(_ rawTrackID: String, forceRestart: Bool = false) {
        let trackID = normalizedTrackID(rawTrackID)
        guard !trackID.isEmpty else { return }
        let shouldLoop = !nonLoopingBGMTracks.contains(trackID)

        if !forceRestart && currentBGMTrackID == trackID && shouldLoop, let existing = bgmPlayer {
            let gain = quadraticGain(for: bgmSlider)
            existing.volume = gain
            if gain > 0.0 && !existing.isPlaying {
                activateAudioSession()
                existing.play()
            }
            return
        }

        let previous = bgmPlayer
        bgmPlayer = nil
        currentBGMTrackID = trackID

        if !shouldLoop, let old = previous, old.isPlaying {
            fadingOutPlayer?.stop()
            fadingOutPlayer = old
            old.setVolume(0.0, fadeDuration: 0.18)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) { [weak self] in
                if self?.fadingOutPlayer === old {
                    old.stop()
                    self?.fadingOutPlayer = nil
                }
            }
        } else {
            fadingOutPlayer?.stop()
            fadingOutPlayer = nil
            previous?.stop()
        }

        guard let url = resolveAudioURL(slot: trackID) else {
            return
        }
        activateAudioSession()
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = shouldLoop ? -1 : 0
            player.volume = quadraticGain(for: bgmSlider)
            player.prepareToPlay()
            bgmPlayer = player
            if quadraticGain(for: bgmSlider) > 0.0 {
                player.play()
            }
        } catch {
            bgmPlayer = nil
        }
    }

    func stopBGM() {
        fadingOutPlayer?.stop()
        fadingOutPlayer = nil
        bgmPlayer?.stop()
        bgmPlayer = nil
        currentBGMTrackID = nil
    }

    // MARK: - SE 再生 & ハプティクス

    func playSE(_ slot: String) {
        triggerHaptic(for: slot)

        let gain = quadraticGain(for: seSlider)
        guard gain > 0.0 else { return }
        guard let url = resolveAudioURL(slot: slot) else { return }

        activateAudioSession()

        // 再生終了済みを整理し、同時再生数を最大8に制限
        sePlayers.removeAll { !$0.isPlaying }
        if sePlayers.count >= 8 {
            sePlayers.removeFirst().stop()
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = gain
            player.prepareToPlay()
            player.play()
            sePlayers.append(player)
        } catch {
            // 無音フォールバック
        }
    }

    private func triggerHaptic(for slot: String) {
        guard hapticsEnabled else { return }
        #if canImport(UIKit)
        switch slot {
        case "se_fusuma_open", "se_move", "se_transform", "se_evade":
            let gen = UIImpactFeedbackGenerator(style: .light)
            gen.prepare()
            gen.impactOccurred()
        case "se_select":
            let gen = UISelectionFeedbackGenerator()
            gen.prepare()
            gen.selectionChanged()
        case "se_attack_hit", "se_promote":
            let gen = UIImpactFeedbackGenerator(style: .medium)
            gen.prepare()
            gen.impactOccurred()
        case "se_destroy", "se_guts":
            let gen = UIImpactFeedbackGenerator(style: .heavy)
            gen.prepare()
            gen.impactOccurred()
        case "se_beam_fire":
            let genHeavy = UIImpactFeedbackGenerator(style: .heavy)
            genHeavy.prepare()
            genHeavy.impactOccurred()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                guard let self, self.hapticsEnabled else { return }
                let genMed = UIImpactFeedbackGenerator(style: .medium)
                genMed.impactOccurred()
            }
        case "se_warning":
            let gen = UINotificationFeedbackGenerator()
            gen.prepare()
            gen.notificationOccurred(.warning)
        case "se_blocked":
            let gen = UINotificationFeedbackGenerator()
            gen.prepare()
            gen.notificationOccurred(.error)
        default:
            break
        }
        #endif
    }
}
