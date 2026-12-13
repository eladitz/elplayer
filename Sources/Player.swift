// Player.swift — PlayerWindow, PlayerView, seek bar, controls overlay.

import AppKit

// MARK: - Helpers

private func symbol(_ name: String, _ size: CGFloat) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
}

private func makeButton(_ name: String, size: CGFloat) -> NSButton {
    let btn = NSButton()
    btn.isBordered = false
    btn.bezelStyle = .regularSquare
    btn.image = symbol(name, size)
    btn.contentTintColor = .white
    btn.translatesAutoresizingMaskIntoConstraints = false
    return btn
}

private func makeLabel(_ text: String = "", color: NSColor = NSColor(white: 0.85, alpha: 1),
                       font: NSFont = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)) -> NSTextField {
    let f = NSTextField(labelWithString: text)
    f.textColor = color
    f.font = font
    f.alignment = .center
    f.translatesAutoresizingMaskIntoConstraints = false
    return f
}

private func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite && seconds >= 0 else { return "0:00" }
    let s = Int(seconds)
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
}

// MARK: - SeekBar

final class SeekBar: NSControl {
    var value: Double = 0 { didSet { needsDisplay = true } }   // 0…1

    private(set) var isDragging = false
    private var isHovered = false
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let t = NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited], owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { isHovered = false; needsDisplay = true }
    override func mouseDown(with event: NSEvent) { isDragging = true; seek(event) }
    override func mouseDragged(with event: NSEvent) { seek(event) }
    override func mouseUp(with event: NSEvent) { isDragging = false; seek(event) }

    private func seek(_ event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        value = max(0, min(1, Double(pt.x / bounds.width)))
        sendAction(action, to: target)
    }

    override func draw(_ dirtyRect: NSRect) {
        let active = isHovered || isDragging
        let h: CGFloat = active ? 6 : 4
        let y = (bounds.height - h) / 2
        let track = NSRect(x: 0, y: y, width: bounds.width, height: h)

        NSColor(white: 1, alpha: 0.2).setFill()
        NSBezierPath(roundedRect: track, xRadius: h / 2, yRadius: h / 2).fill()

        let fillW = track.width * CGFloat(value)
        NSColor.white.setFill()
        if fillW > 0 {
            NSBezierPath(roundedRect: NSRect(x: 0, y: y, width: fillW, height: h), xRadius: h / 2, yRadius: h / 2).fill()
        }
        if active {
            let d: CGFloat = 14
            NSBezierPath(ovalIn: NSRect(x: fillW - d / 2, y: bounds.midY - d / 2, width: d, height: d)).fill()
        }
    }
}

// MARK: - PlayerWindow

final class PlayerWindow: NSWindow, NSWindowDelegate {
    private let pv = PlayerView()
    private var folderVideos: [URL] = []
    private var videoIndex = 0

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        delegate = self
        contentView = pv
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        backgroundColor = .black
        appearance = NSAppearance(named: .darkAqua)
        isMovableByWindowBackground = true
        center()
        setFrameAutosaveName("ElplayerMain")
        minSize = NSSize(width: 480, height: 310)
        collectionBehavior = [.fullScreenPrimary, .managed]

        pv.onPrev = { [weak self] in self?.prevVideo() }
        pv.onNext = { [weak self] in self?.nextVideo() }
        pv.onEnded = { [weak self] in self?.nextVideo() }
    }

    func open(url: URL) {
        folderVideos = videosInFolder(url)
        videoIndex = folderVideos.firstIndex(of: url.standardizedFileURL)
            ?? folderVideos.firstIndex { $0.lastPathComponent == url.lastPathComponent }
            ?? 0
        pv.hasPrev = videoIndex > 0
        pv.hasNext = videoIndex < folderVideos.count - 1
        let name = url.deletingPathExtension().lastPathComponent
        title = name
        pv.load(url: url, title: name)
    }

    @objc func togglePlay() { pv.togglePlay() }

    @objc func prevVideo() {
        guard videoIndex > 0 else { return }
        open(url: folderVideos[videoIndex - 1])
    }

    @objc func nextVideo() {
        guard videoIndex < folderVideos.count - 1 else { return }
        open(url: folderVideos[videoIndex + 1])
    }

    override func keyDown(with event: NSEvent) {
        let big = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 49:  pv.togglePlay()                    // Space
        case 123: pv.seek(by: big ? -30 : -5)        // ←
        case 124: pv.seek(by: big ? 30 : 5)          // →
        case 126: pv.changeVolume(by: 0.1)           // ↑
        case 125: pv.changeVolume(by: -0.1)          // ↓
        case 3:   toggleFullScreen(nil)              // F
        case 53:  if styleMask.contains(.fullScreen) { toggleFullScreen(nil) }   // Esc
        default:  super.keyDown(with: event)
        }
    }

    func fitToVideo(size: CGSize) {
        guard !styleMask.contains(.fullScreen),
              let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let scale = min(1, visible.width * 0.9 / size.width, visible.height * 0.9 / size.height)
        let w = max(size.width * scale, minSize.width)
        let h = max(size.height * scale, minSize.height)
        let target = NSRect(x: frame.midX - w / 2, y: frame.midY - h / 2, width: w, height: h)
        setFrame(constrainFrameRect(target, to: screen), display: true)
    }

    func windowDidEnterFullScreen(_ n: Notification) { pv.updateFullscreenButton(isFS: true) }
    func windowDidExitFullScreen(_ n: Notification) { pv.updateFullscreenButton(isFS: false) }
}

// MARK: - PlayerView

final class PlayerView: NSView {
    var onPrev: (() -> Void)?
    var onNext: (() -> Void)?
    var onEnded: (() -> Void)?
    var hasPrev = false { didSet { updateNavButtons() } }
    var hasNext = false { didSet { updateNavButtons() } }

    // Engines live as long as the window; volume and mute are kept here so they carry across videos.
    private let videoHost = NSView()
    private let avEngine = AVEngine()
    private lazy var vlcEngine: VLCEngine? = VLCEngine()
    private lazy var engine: PlaybackEngine = avEngine
    private var url: URL?
    private var volume: Float = 1
    private var muted = false
    private var ticker: Timer?
    private var wasPlaying = false
    private var endHandled = false
    private var settled = false   // this file's size is fitted or its message is shown
    private var isPlaying: Bool { engine.isPlaying }

    private let controls = NSView()
    private let gradient = CAGradientLayer()
    private var controlsVisible = true
    private var hideTimer: Timer?
    private var tracking: NSTrackingArea?

    private let seekBar = SeekBar()
    private let prevBtn = makeButton("backward.fill", size: 18)
    private let playBtn = makeButton("pause.fill", size: 24)
    private let nextBtn = makeButton("forward.fill", size: 18)
    private let timeLabel = makeLabel("0:00")
    private let durLabel = makeLabel("0:00")
    private let volBtn = makeButton("speaker.wave.2.fill", size: 16)
    private let volSlider: NSSlider = {
        let s = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)
        s.translatesAutoresizingMaskIntoConstraints = false
        s.controlSize = .small
        return s
    }()
    private let fsBtn = makeButton("arrow.up.left.and.arrow.down.right", size: 15)

    private let titleLabel: NSTextField = {
        let f = makeLabel(color: .white, font: .systemFont(ofSize: 13, weight: .semibold))
        f.lineBreakMode = .byTruncatingMiddle
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 0, alpha: 0.9)
        sh.shadowBlurRadius = 4
        sh.shadowOffset = NSSize(width: 0, height: -1)
        f.shadow = sh
        return f
    }()

    // Centre message for files with nothing to show (unsupported format, audio only).
    private let messageLabel: NSTextField = {
        let f = makeLabel(color: NSColor(white: 1, alpha: 0.6), font: .systemFont(ofSize: 16, weight: .medium))
        f.isHidden = true
        return f
    }()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = CGColor.black

        videoHost.translatesAutoresizingMaskIntoConstraints = false
        addSubview(videoHost)
        addSubview(messageLabel)
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            videoHost.topAnchor.constraint(equalTo: topAnchor),
            videoHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            videoHost.trailingAnchor.constraint(equalTo: trailingAnchor),
            videoHost.bottomAnchor.constraint(equalTo: bottomAnchor),

            messageLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            // Clear of the traffic-light buttons on the left.
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 80),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -80),
        ])
        setupControls()
        show(avEngine)

        // One tick drives the UI for both engines: time, play state, end of file, size, failures.
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupControls() {
        controls.wantsLayer = true
        gradient.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0.72)]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        controls.layer?.addSublayer(gradient)
        controls.translatesAutoresizingMaskIntoConstraints = false
        addSubview(controls)

        let slash = makeLabel("/", color: NSColor(white: 0.5, alpha: 1))
        for v in [seekBar, prevBtn, playBtn, nextBtn, timeLabel, slash, durLabel, volBtn, volSlider, fsBtn] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            controls.addSubview(v)
        }

        seekBar.target = self;   seekBar.action = #selector(seekBarChanged)
        prevBtn.target = self;   prevBtn.action = #selector(doPrev)
        playBtn.target = self;   playBtn.action = #selector(doPlayPause)
        nextBtn.target = self;   nextBtn.action = #selector(doNext)
        volBtn.target = self;    volBtn.action = #selector(toggleMute)
        volSlider.target = self; volSlider.action = #selector(volChanged)
        fsBtn.target = self;     fsBtn.action = #selector(toggleFullscreen)

        let seekH: CGFloat = 24, rowH: CGFloat = 60
        let rowY = prevBtn.centerYAnchor
        NSLayoutConstraint.activate([
            controls.leadingAnchor.constraint(equalTo: leadingAnchor),
            controls.trailingAnchor.constraint(equalTo: trailingAnchor),
            controls.bottomAnchor.constraint(equalTo: bottomAnchor),
            controls.heightAnchor.constraint(equalToConstant: seekH + rowH),

            seekBar.topAnchor.constraint(equalTo: controls.topAnchor, constant: 4),
            seekBar.leadingAnchor.constraint(equalTo: controls.leadingAnchor, constant: 16),
            seekBar.trailingAnchor.constraint(equalTo: controls.trailingAnchor, constant: -16),
            seekBar.heightAnchor.constraint(equalToConstant: seekH),

            prevBtn.leadingAnchor.constraint(equalTo: controls.leadingAnchor, constant: 12),
            prevBtn.centerYAnchor.constraint(equalTo: controls.bottomAnchor, constant: -rowH / 2),
            prevBtn.widthAnchor.constraint(equalToConstant: 36),
            prevBtn.heightAnchor.constraint(equalToConstant: 36),

            playBtn.leadingAnchor.constraint(equalTo: prevBtn.trailingAnchor, constant: 4),
            playBtn.centerYAnchor.constraint(equalTo: rowY),
            playBtn.widthAnchor.constraint(equalToConstant: 44),
            playBtn.heightAnchor.constraint(equalToConstant: 44),

            nextBtn.leadingAnchor.constraint(equalTo: playBtn.trailingAnchor, constant: 4),
            nextBtn.centerYAnchor.constraint(equalTo: rowY),
            nextBtn.widthAnchor.constraint(equalToConstant: 36),
            nextBtn.heightAnchor.constraint(equalToConstant: 36),

            timeLabel.leadingAnchor.constraint(equalTo: nextBtn.trailingAnchor, constant: 12),
            timeLabel.centerYAnchor.constraint(equalTo: rowY),
            timeLabel.widthAnchor.constraint(equalToConstant: 56),

            slash.leadingAnchor.constraint(equalTo: timeLabel.trailingAnchor, constant: 2),
            slash.centerYAnchor.constraint(equalTo: rowY),
            slash.widthAnchor.constraint(equalToConstant: 10),

            durLabel.leadingAnchor.constraint(equalTo: slash.trailingAnchor, constant: 2),
            durLabel.centerYAnchor.constraint(equalTo: rowY),
            durLabel.widthAnchor.constraint(equalToConstant: 56),

            fsBtn.trailingAnchor.constraint(equalTo: controls.trailingAnchor, constant: -14),
            fsBtn.centerYAnchor.constraint(equalTo: rowY),
            fsBtn.widthAnchor.constraint(equalToConstant: 30),
            fsBtn.heightAnchor.constraint(equalToConstant: 30),

            volSlider.trailingAnchor.constraint(equalTo: fsBtn.leadingAnchor, constant: -10),
            volSlider.centerYAnchor.constraint(equalTo: rowY),
            volSlider.widthAnchor.constraint(equalToConstant: 80),

            volBtn.trailingAnchor.constraint(equalTo: volSlider.leadingAnchor, constant: -4),
            volBtn.centerYAnchor.constraint(equalTo: rowY),
            volBtn.widthAnchor.constraint(equalToConstant: 28),
            volBtn.heightAnchor.constraint(equalToConstant: 28),
        ])
        updateNavButtons()
    }

    // Engine views swallow mouse events; route them here so clicks and drag-to-move work.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let v = super.hitTest(point)
        return v?.isDescendant(of: videoHost) == true ? self : v
    }

    override func layout() {
        super.layout()
        gradient.frame = controls.bounds
    }

    // MARK: - Load

    func load(url: URL, title: String) {
        self.url = url
        titleLabel.stringValue = title
        showMessage(nil)
        settled = false
        endHandled = false
        seekBar.value = 0
        timeLabel.stringValue = formatTime(0)
        durLabel.stringValue = formatTime(0)
        start(url, on: avEngine)
        showControls(autoHide: true)
    }

    private func start(_ url: URL, on next: PlaybackEngine) {
        if next !== engine { engine.stop() }
        show(next)
        next.load(url)
        next.setVolume(volume, muted: muted)
    }

    private func show(_ next: PlaybackEngine) {
        engine.view.isHidden = true
        engine = next
        if next.view.superview == nil {
            next.view.frame = videoHost.bounds
            next.view.autoresizingMask = [.width, .height]
            videoHost.addSubview(next.view)
        }
        next.view.isHidden = false
    }

    private func tick() {
        guard let url else { return }
        if !settled {
            switch engine.status {
            case .loading:
                break
            case .video(let size):
                settled = true
                (window as? PlayerWindow)?.fitToVideo(size: size)
            case .audioOnly:
                settled = true
                showMessage("No video in this file — audio only.")
            case .failed:
                if engine === avEngine, let vlc = vlcEngine {
                    start(url, on: vlc)
                } else {
                    settled = true
                    showMessage("Can't play this file — its format isn't supported.")
                }
            }
        }

        if isPlaying != wasPlaying {
            wasPlaying = isPlaying
            playbackStateChanged()
        }

        let d = engine.duration
        durLabel.stringValue = formatTime(d)
        if !seekBar.isDragging {
            let t = engine.currentTime
            timeLabel.stringValue = formatTime(t)
            seekBar.value = d > 0 ? t / d : 0
        }

        if !engine.hasEnded {
            endHandled = false
        } else if !endHandled {
            endHandled = true
            onEnded?()
        }
    }

    // MARK: - Playback

    func togglePlay() {
        guard url != nil else { return }
        if isPlaying {
            engine.pause()
        } else {
            if engine.hasEnded { engine.seek(to: 0) }
            engine.play()
        }
        tick()
    }

    func seek(by seconds: Double) {
        let d = engine.duration
        guard d > 0 else { return }
        engine.seek(to: max(0, min(d, engine.currentTime + seconds)))
        showControls(autoHide: true)
    }

    func changeVolume(by delta: Double) {
        setVolume(Double(volume) + delta)
        showControls(autoHide: true)
    }

    func updateFullscreenButton(isFS: Bool) {
        fsBtn.image = symbol(isFS ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", 15)
    }

    private func updateNavButtons() {
        prevBtn.isEnabled = hasPrev
        nextBtn.isEnabled = hasNext
        prevBtn.contentTintColor = hasPrev ? .white : NSColor(white: 1, alpha: 0.3)
        nextBtn.contentTintColor = hasNext ? .white : NSColor(white: 1, alpha: 0.3)
    }

    private func playbackStateChanged() {
        playBtn.image = symbol(isPlaying ? "pause.fill" : "play.fill", 24)
        if isPlaying { scheduleHide() } else { showControls(autoHide: false) }
    }

    private func setVolume(_ v: Double) {
        volume = Float(max(0, min(1, v)))
        muted = false
        engine.setVolume(volume, muted: muted)
        syncVolume()
    }

    private func syncVolume() {
        volSlider.doubleValue = Double(volume)
        let name = muted || volume == 0 ? "speaker.slash.fill" : volume < 0.4 ? "speaker.fill" : "speaker.wave.2.fill"
        volBtn.image = symbol(name, 16)
    }

    // A message replaces the picture: AVPlayerView would otherwise draw its own audio artwork under it.
    private func showMessage(_ text: String?) {
        messageLabel.stringValue = text ?? ""
        messageLabel.isHidden = text == nil
        videoHost.isHidden = text != nil
    }

    // MARK: - Control actions

    @objc private func doPlayPause() { togglePlay() }
    @objc private func doPrev() { onPrev?() }
    @objc private func doNext() { onNext?() }
    @objc private func volChanged() { setVolume(volSlider.doubleValue) }
    @objc private func toggleFullscreen() { window?.toggleFullScreen(nil) }

    @objc private func toggleMute() {
        muted.toggle()
        engine.setVolume(volume, muted: muted)
        syncVolume()
    }

    @objc private func seekBarChanged() {
        let d = engine.duration
        guard d > 0 else { return }
        engine.seek(to: seekBar.value * d)
    }

    // MARK: - Controls visibility (title fades with them)

    private func showControls(autoHide: Bool) {
        hideTimer?.invalidate()
        if !controlsVisible {
            controlsVisible = true
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                controls.animator().alphaValue = 1
                titleLabel.animator().alphaValue = 1
            }
        }
        if autoHide && isPlaying { scheduleHide() }
    }

    private func hideControls() {
        guard controlsVisible && isPlaying else { return }
        controlsVisible = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.4
            controls.animator().alphaValue = 0
            titleLabel.animator().alphaValue = 0
        }
    }

    private func scheduleHide() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            self?.hideControls()
        }
    }

    // MARK: - Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let t = NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited, .mouseMoved], owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseMoved(with event: NSEvent) { showControls(autoHide: true) }
    override func mouseEntered(with event: NSEvent) { showControls(autoHide: true) }
    override func mouseExited(with event: NSEvent) { hideControls() }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { window?.toggleFullScreen(nil) } else { showControls(autoHide: true) }
    }

    // MARK: - Drag and drop

    private func droppedVideo(_ info: NSDraggingInfo) -> URL? {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        return urls.first { url in
            VIDEO_EXTS.contains(url.pathExtension.lowercased())
                || ((try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType?.conforms(to: .audiovisualContent) ?? false)
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        droppedVideo(sender) == nil ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = droppedVideo(sender) else { return false }
        (window as? PlayerWindow)?.open(url: url)
        return true
    }
}
