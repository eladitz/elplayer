// Elplayer — a native macOS video player.
// Supports every format AVFoundation understands; navigates sibling videos in a folder.

import AppKit
import AVFoundation
import UniformTypeIdentifiers

let VIDEO_EXTS: Set<String> = [
    "mp4", "mov", "m4v", "mkv", "webm", "avi", "wmv", "flv",
    "mpg", "mpeg", "m2v", "ts", "mts", "m2ts", "3gp", "3g2",
    "ogv", "dv", "vob", "qt", "rm", "rmvb", "asf", "divx",
    "f4v", "m4p", "m4b", "mxf", "hevc", "264", "265", "h264", "h265"
]

// All video files in the same folder as `url`, sorted by name.
func videosInFolder(_ url: URL) -> [URL] {
    let dir = url.deletingLastPathComponent()
    guard let items = try? FileManager.default.contentsOfDirectory(
        at: dir, includingPropertiesForKeys: [.nameKey], options: .skipsHiddenFiles
    ) else { return [url] }
    let videos = items
        .filter { VIDEO_EXTS.contains($0.pathExtension.lowercased()) }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    return videos.isEmpty ? [url] : videos
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    var playerWindow: PlayerWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        buildMenu()
        if playerWindow == nil { openDialog() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let url = urls.first { openVideo(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { openDialog() }
        return true
    }

    @objc func openDialog() {
        let panel = NSOpenPanel()
        panel.message = "Open a video file"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audiovisualContent, .movie, .video, .mpeg4Movie, .quickTimeMovie]
        panel.allowsOtherFileTypes = true
        if panel.runModal() == .OK, let url = panel.url {
            openVideo(url)
        } else if playerWindow == nil {
            NSApp.terminate(nil)
        }
    }

    func openVideo(_ url: URL) {
        // Accept anything AVFoundation might handle — not just known extensions
        if playerWindow == nil {
            playerWindow = PlayerWindow()
            playerWindow?.onOpen = { [weak self] in self?.openDialog() }
        }
        playerWindow!.open(url: url)
        playerWindow!.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func buildMenu() {
        let m = NSMenu()

        let app = NSMenu()
        let ai = NSMenuItem(); ai.submenu = app; m.addItem(ai)
        app.addItem(withTitle: "About Elplayer", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Open…", action: #selector(openDialog), keyEquivalent: "o")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Elplayer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = NSMenu(title: "File")
        let fi = NSMenuItem(title: "File", action: nil, keyEquivalent: ""); fi.submenu = file; m.addItem(fi)
        file.addItem(withTitle: "Open…", action: #selector(openDialog), keyEquivalent: "o")

        let pb = NSMenu(title: "Playback")
        let pi = NSMenuItem(title: "Playback", action: nil, keyEquivalent: ""); pi.submenu = pb; m.addItem(pi)
        let spaceItem = NSMenuItem(title: "Play / Pause", action: #selector(PlayerWindow.togglePlay), keyEquivalent: " ")
        spaceItem.keyEquivalentModifierMask = []
        pb.addItem(spaceItem)
        pb.addItem(.separator())
        pb.addItem(withTitle: "Previous Video", action: #selector(PlayerWindow.prevVideo), keyEquivalent: "[")
        pb.addItem(withTitle: "Next Video", action: #selector(PlayerWindow.nextVideo), keyEquivalent: "]")
        pb.addItem(.separator())
        pb.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")

        NSApp.mainMenu = m
    }
}

// MARK: - Entry point

@main
enum Entry {
    static func main() {
        let app = NSApplication.shared
        let del = AppDelegate()
        app.delegate = del
        app.setActivationPolicy(.regular)
        app.run()
    }
}
