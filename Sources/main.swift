// Elplayer — a native macOS video player that steps through the other videos in a folder.

import AppKit
import UniformTypeIdentifiers

let VIDEO_EXTS: Set<String> = [
    "mp4", "mov", "m4v", "mkv", "webm", "avi", "wmv", "flv",
    "mpg", "mpeg", "m2v", "ts", "mts", "m2ts", "3gp", "3g2",
    "ogv", "dv", "vob", "qt", "rm", "rmvb", "asf", "divx", "f4v", "mxf",
]

// Every video in the same folder as `url`, in Finder order.
func videosInFolder(_ url: URL) -> [URL] {
    let items = (try? FileManager.default.contentsOfDirectory(
        at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil, options: .skipsHiddenFiles
    )) ?? []
    let videos = items
        .filter { VIDEO_EXTS.contains($0.pathExtension.lowercased()) }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    return videos.isEmpty ? [url] : videos
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var playerWindow: PlayerWindow?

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
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audiovisualContent]
        panel.allowsOtherFileTypes = true
        if panel.runModal() == .OK, let url = panel.url {
            openVideo(url)
        } else if playerWindow == nil {
            NSApp.terminate(nil)
        }
    }

    private func openVideo(_ url: URL) {
        let window = playerWindow ?? PlayerWindow()
        playerWindow = window
        window.open(url: url)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func buildMenu() {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
            return menu
        }

        let app = submenu("Elplayer")
        app.addItem(withTitle: "About Elplayer", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Elplayer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = submenu("File")
        file.addItem(withTitle: "Open…", action: #selector(openDialog), keyEquivalent: "o")
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let playback = submenu("Playback")
        let play = NSMenuItem(title: "Play / Pause", action: #selector(PlayerWindow.togglePlay), keyEquivalent: " ")
        play.keyEquivalentModifierMask = []
        playback.addItem(play)
        playback.addItem(.separator())
        playback.addItem(withTitle: "Previous Video", action: #selector(PlayerWindow.prevVideo), keyEquivalent: "[")
        playback.addItem(withTitle: "Next Video", action: #selector(PlayerWindow.nextVideo), keyEquivalent: "]")
        playback.addItem(.separator())
        let fs = NSMenuItem(title: "Toggle Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        playback.addItem(fs)

        NSApp.mainMenu = main
    }
}

// MARK: - Entry point

@main
enum Entry {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
