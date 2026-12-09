import AVFoundation
import Foundation

/// What to say for one speaker button: the server's pre-recorded clip when the API published one, and the text the
/// on-device Japanese voice reads when there is no clip or it cannot be played (offline, removed, too slow).
struct Pronunciation: Equatable {
    let text: String
    let audioURL: URL?

    init(text: String, audioURL: URL? = nil) {
        self.text = text
        self.audioURL = audioURL
    }
}

/// Resolves an audio or image URL returned by the API. Only the API's own scheme is trusted for plain HTTP
/// (local development); anything else must be HTTPS. A path such as `/api/media/tts-audio/<hash>.mp3` (the backend
/// emits one when it has no public origin configured) is resolved against the API origin.
enum APIContentMediaURL {
    static func resolve(_ raw: String?, apiBaseURL: String = EnvironmentConfig.baseUrl()) -> URL? {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, text.count <= 2048,
              let api = URL(string: apiBaseURL), let apiScheme = api.scheme?.lowercased(), api.host != nil else { return nil }
        if text.hasPrefix("/") {
            guard !text.hasPrefix("//"), var components = URLComponents(url: api, resolvingAgainstBaseURL: false) else { return nil }
            components.path = ""
            components.query = nil
            components.fragment = nil
            guard let origin = components.url, let url = URL(string: text, relativeTo: origin)?.absoluteURL else { return nil }
            return url
        }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), url.host != nil,
              url.user == nil, url.password == nil else { return nil }
        if scheme == "https" { return url }
        if scheme == "http", apiScheme == "http", url.host == api.host,
           (url.port ?? 80) == (api.port ?? 80) { return url }
        return nil
    }
}

/// Plays one remote clip at a time. `onFailure` is called on the main thread, at most once, when the clip cannot be
/// played; it is never called after `stop()` or after another `play`.
protocol AudioClipPlaying: AnyObject {
    func play(_ url: URL, onFailure: @escaping () -> Void)
    func stop()
}

/// The single speaker entry point for entry screens: a hosted clip first, the system voice as the fallback.
protocol PronunciationPlayerInterface: AnyObject {
    /// `speakFallback` is the screen's own TTS path (it checks that a Japanese voice exists).
    func play(_ pronunciation: Pronunciation, speakFallback: @escaping (String) -> Void)
    func stop()
}

final class PronunciationPlayer: PronunciationPlayerInterface {
    private let clips: AudioClipPlaying

    init(clips: AudioClipPlaying = RemoteAudioClipPlayer.shared) {
        self.clips = clips
    }

    func play(_ pronunciation: Pronunciation, speakFallback: @escaping (String) -> Void) {
        clips.stop()
        guard let url = pronunciation.audioURL else { return speakFallback(pronunciation.text) }
        let text = pronunciation.text
        clips.play(url) { speakFallback(text) }
    }

    func stop() { clips.stop() }
}

/// `AVPlayer`-backed clip player. A clip that is not ready within `readyTimeout` counts as failed so a slow network
/// never leaves a tap silent. Only touched from the main thread (presenters call in from there).
final class RemoteAudioClipPlayer: NSObject, AudioClipPlaying {
    static let shared = RemoteAudioClipPlayer()

    var hasActiveClip: Bool { player.currentItem != nil }

    private let readyTimeout: TimeInterval
    nonisolated(unsafe) private let player = AVPlayer()
    nonisolated(unsafe) private var statusObservation: NSKeyValueObservation?
    nonisolated(unsafe) private var notificationTokens: [NSObjectProtocol] = []
    nonisolated(unsafe) private var timeout: DispatchWorkItem?
    nonisolated(unsafe) private var onFailure: (() -> Void)?

    init(readyTimeout: TimeInterval = 4) {
        self.readyTimeout = readyTimeout
        super.init()
        player.automaticallyWaitsToMinimizeStalling = false
    }

    func play(_ url: URL, onFailure: @escaping () -> Void) {
        stop()
        self.onFailure = onFailure
        let item = AVPlayerItem(url: url)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self, self.player.currentItem === item else { return }
                switch item.status {
                case .readyToPlay:
                    self.timeout?.cancel()
                    self.timeout = nil
                case .failed:
                    self.fail()
                default:
                    break
                }
            }
        }
        let center = NotificationCenter.default
        notificationTokens = [
            center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] notification in
                guard let self, self.player.currentItem === (notification.object as? AVPlayerItem) else { return }
                self.fail()
            },
            center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] notification in
                guard let self, self.player.currentItem === (notification.object as? AVPlayerItem) else { return }
                self.finish()
            }
        ]
        let deadline = DispatchWorkItem { [weak self] in self?.fail() }
        timeout = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + readyTimeout, execute: deadline)

        player.replaceCurrentItem(with: item)
        player.play()
    }

    func stop() {
        let wasPlaying = player.currentItem != nil
        tearDown()
        if wasPlaying { deactivateSession() }
    }

    private func fail() {
        guard let failure = onFailure else { return }
        tearDown()
        deactivateSession()
        failure()
    }

    private func finish() {
        tearDown()
        deactivateSession()
    }

    private func tearDown() {
        onFailure = nil
        timeout?.cancel()
        timeout = nil
        statusObservation?.invalidate()
        statusObservation = nil
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
        notificationTokens = []
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
