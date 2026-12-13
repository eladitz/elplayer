// Engines.swift — the two ways Elplayer decodes video.
//   AVEngine: Apple's AVFoundation (hardware decoding; MP4, MOV, HEVC, …). Tried first.
//   VLCEngine: libvlc, bundled from VLC.app; plays what AVFoundation can't (MKV, WebM, WMV, FLV, …).

import AppKit
import AVKit

enum EngineStatus {
    case loading
    case video(CGSize)
    case audioOnly
    case failed
}

protocol PlaybackEngine: AnyObject {
    var view: NSView { get }
    var status: EngineStatus { get }
    var isPlaying: Bool { get }
    var hasEnded: Bool { get }
    var currentTime: Double { get }
    var duration: Double { get }
    func load(_ url: URL)
    func play()
    func pause()
    func seek(to seconds: Double)
    func setVolume(_ volume: Float, muted: Bool)
    func stop()
}

// MARK: - AVFoundation

final class AVEngine: PlaybackEngine {
    private let player = AVPlayer()
    let view: NSView

    init() {
        let v = AVPlayerView()
        v.controlsStyle = .none
        v.player = player
        view = v
    }

    var status: EngineStatus {
        guard let item = player.currentItem else { return .loading }
        switch item.status {
        case .failed: return .failed
        case .readyToPlay:
            let s = item.presentationSize
            if s.width > 0 && s.height > 0 { return .video(s) }
            return item.tracks.contains { $0.assetTrack?.mediaType == .video } ? .loading : .audioOnly
        default: return .loading
        }
    }

    var isPlaying: Bool { player.timeControlStatus != .paused }

    var hasEnded: Bool {
        guard let item = player.currentItem, item.duration.isNumeric else { return false }
        return item.currentTime() >= item.duration
    }

    var currentTime: Double { finite(player.currentTime().seconds) }
    var duration: Double { finite(player.currentItem?.duration.seconds ?? 0) }

    func load(_ url: URL) {
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.play()
    }

    func play() { player.play() }
    func pause() { player.pause() }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func setVolume(_ volume: Float, muted: Bool) {
        player.volume = volume
        player.isMuted = muted
    }

    func stop() { player.replaceCurrentItem(with: nil) }
}

private func finite(_ x: Double) -> Double { x.isFinite && x > 0 ? x : 0 }

// MARK: - libvlc

// libvlc is loaded at run time, not linked: VLC.app ships it for Apple silicon only, and Elplayer is universal.
private struct LibVLC {
    typealias P = OpaquePointer
    let new: @convention(c) (Int32, UnsafePointer<UnsafePointer<CChar>?>?) -> P?
    let mediaNewPath: @convention(c) (P, UnsafePointer<CChar>) -> P?
    let mediaRelease: @convention(c) (P) -> Void
    let playerNew: @convention(c) (P) -> P?
    let setMedia: @convention(c) (P, P) -> Void
    let setNSObject: @convention(c) (P, UnsafeMutableRawPointer) -> Void
    let play: @convention(c) (P) -> Int32
    let setPause: @convention(c) (P, Int32) -> Void
    let stop: @convention(c) (P) -> Void
    let getTime: @convention(c) (P) -> Int64
    let getLength: @convention(c) (P) -> Int64
    let setTime: @convention(c) (P, Int64) -> Void
    let getState: @convention(c) (P) -> Int32
    let hasVout: @convention(c) (P) -> UInt32
    let videoSize: @convention(c) (P, UInt32, UnsafeMutablePointer<UInt32>, UnsafeMutablePointer<UInt32>) -> Int32
    let setVolume: @convention(c) (P, Int32) -> Int32
    let setMute: @convention(c) (P, Int32) -> Void

    init?(path: String) {
        guard let lib = dlopen(path, RTLD_NOW | RTLD_LOCAL) else { return nil }
        struct Missing: Error {}
        func sym<T>(_ name: String) throws -> T {
            guard let p = dlsym(lib, name) else { throw Missing() }
            return unsafeBitCast(p, to: T.self)
        }
        do {
            new = try sym("libvlc_new")
            mediaNewPath = try sym("libvlc_media_new_path")
            mediaRelease = try sym("libvlc_media_release")
            playerNew = try sym("libvlc_media_player_new")
            setMedia = try sym("libvlc_media_player_set_media")
            setNSObject = try sym("libvlc_media_player_set_nsobject")
            play = try sym("libvlc_media_player_play")
            setPause = try sym("libvlc_media_player_set_pause")
            stop = try sym("libvlc_media_player_stop")
            getTime = try sym("libvlc_media_player_get_time")
            getLength = try sym("libvlc_media_player_get_length")
            setTime = try sym("libvlc_media_player_set_time")
            getState = try sym("libvlc_media_player_get_state")
            hasVout = try sym("libvlc_media_player_has_vout")
            videoSize = try sym("libvlc_video_get_size")
            setVolume = try sym("libvlc_audio_set_volume")
            setMute = try sym("libvlc_audio_set_mute")
        } catch { return nil }
    }
}

final class VLCEngine: PlaybackEngine {
    // libvlc_state_t
    private enum State: Int32 { case idle, opening, buffering, playing, paused, stopped, ended, error }

    let view = NSView()
    private let vlc: LibVLC
    private let instance: OpaquePointer
    private let mp: OpaquePointer

    /// nil when the bundled libvlc is missing or can't load (Intel Macs).
    init?() {
        let root = Bundle.main.bundleURL.appendingPathComponent("Contents/Frameworks/vlc")
        guard let vlc = LibVLC(path: root.appendingPathComponent("lib/libvlc.dylib").path) else { return nil }
        setenv("VLC_PLUGIN_PATH", root.appendingPathComponent("plugins").path, 1)

        let args = ["--no-video-title-show", "--no-stats", "--no-snapshot-preview", "--quiet"]
        let cargs = args.map { strdup($0) }
        defer { cargs.forEach { free($0) } }
        let argv = cargs.map { UnsafePointer($0) }
        guard let instance = argv.withUnsafeBufferPointer({ vlc.new(Int32(args.count), $0.baseAddress) }),
              let mp = vlc.playerNew(instance) else { return nil }

        self.vlc = vlc
        self.instance = instance
        self.mp = mp
        vlc.setNSObject(mp, Unmanaged.passUnretained(view).toOpaque())
    }

    private var state: State { State(rawValue: vlc.getState(mp)) ?? .error }

    var status: EngineStatus {
        if state == .error { return .failed }
        var w: UInt32 = 0, h: UInt32 = 0
        if vlc.hasVout(mp) > 0, vlc.videoSize(mp, 0, &w, &h) == 0, w > 0, h > 0 {
            return .video(CGSize(width: Int(w), height: Int(h)))
        }
        // A video output appears within moments of playback starting; a second in with none, it's audio.
        return state == .playing && currentTime > 1 ? .audioOnly : .loading
    }

    var isPlaying: Bool { [.opening, .buffering, .playing].contains(state) }
    var hasEnded: Bool { state == .ended }
    var currentTime: Double { max(0, Double(vlc.getTime(mp)) / 1000) }
    var duration: Double { max(0, Double(vlc.getLength(mp)) / 1000) }

    func load(_ url: URL) {
        vlc.stop(mp)
        guard let media = url.path.withCString({ vlc.mediaNewPath(instance, $0) }) else { return }
        vlc.setMedia(mp, media)
        vlc.mediaRelease(media)
        _ = vlc.play(mp)
    }

    func play() {
        switch state {
        case .paused: vlc.setPause(mp, 0)
        case .ended, .error: vlc.stop(mp); _ = vlc.play(mp)   // a finished player only restarts from stopped
        default: _ = vlc.play(mp)
        }
    }

    func pause() { vlc.setPause(mp, 1) }
    func seek(to seconds: Double) { vlc.setTime(mp, Int64(seconds * 1000)) }

    func setVolume(_ volume: Float, muted: Bool) {
        _ = vlc.setVolume(mp, Int32(volume * 100))
        vlc.setMute(mp, muted ? 1 : 0)
    }

    func stop() { vlc.stop(mp) }
}
