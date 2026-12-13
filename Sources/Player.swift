// Player.swift — PlayerWindow, PlayerView, seek bar, controls overlay.

import AppKit
import AVFoundation
import AVKit
import CoreMedia

// MARK: - Helpers

private func makeButton(_ symbol: String, size: CGFloat = 20) -> NSButton {
    let btn = NSButton()
    btn.isBordered = false
    btn.bezelStyle = .regularSquare
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: .medium)
    btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(cfg)
    btn.contentTintColor = .white
    btn.translatesAutoresizingMaskIntoConstraints = false
    return btn
}

private func makeLabel() -> NSTextField {
    let f = NSTextField()
    f.isEditable = false
    f.isSelectable = false
    f.isBezeled = false
    f.drawsBackground = false
    f.textColor = NSColor(white: 0.85, alpha: 1)
    f.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    f.alignment = .center
    f.translatesAutoresizingMaskIntoConstraints = false
    f.stringValue = "0:00:00"
    return f
}

private func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite && seconds >= 0 else { return "0:00:00" }
    let s = Int(seconds)
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
    return String(format: "%d:%02d", m, sec)
}

// MARK: - SeekBar (custom slider)

final class SeekBar: NSControl {
    var value: Double = 0 { didSet { needsDisplay = true } }   // 0…1
    var buffered: Double = 0 { didSet { needsDisplay = true } }

    private var isDragging = false
    private var isHovered = false
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        tracking = NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited, .mouseMoved], owner: self, userInfo: nil)
        addTrackingArea(tracking!)
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { isHovered = false; needsDisplay = true }

    override func mouseDown(with event: NSEvent) {
        isDragging = true
        seek(event: event)
    }
    override func mouseDragged(with event: NSEvent) { seek(event: event) }
    override func mouseUp(with event: NSEvent) {
        isDragging = false
        seek(event: event)
    }

    private func seek(event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        value = max(0, min(1, Double(pt.x / bounds.width)))
        sendAction(action, to: target)
    }

    override func draw(_ dirtyRect: NSRect) {
        let h: CGFloat = isHovered || isDragging ? 6 : 4
        let y = (bounds.height - h) / 2
        let r = h / 2
        let track = NSRect(x: 0, y: y, width: bounds.width, height: h)

        // Track background
        let bg = NSBezierPath(roundedRect: track, xRadius: r, yRadius: r)
        NSColor(white: 1, alpha: 0.2).setFill(); bg.fill()

        // Buffered
        if buffered > 0 {
            let bufW = track.width * CGFloat(buffered)
            let bufRect = NSRect(x: 0, y: y, width: bufW, height: h)
            let buf = NSBezierPath(roundedRect: bufRect, xRadius: r, yRadius: r)
            NSColor(white: 1, alpha: 0.35).setFill(); buf.fill()
        }

        // Fill
        let fillW = track.width * CGFloat(value)
        if fillW > 0 {
            let fillRect = NSRect(x: 0, y: y, width: fillW, height: h)
            let fill = NSBezierPath(roundedRect: fillRect, xRadius: r, yRadius: r)
            NSColor.white.setFill(); fill.fill()
        }

        // Handle (shown while hovered/dragging)
        if isHovered || isDragging {
            let cx = CGFloat(value) * bounds.width
            let cy = bounds.height / 2
            let hw: CGFloat = 14
            let handle = NSBezierPath(ovalIn: NSRect(x: cx - hw/2, y: cy - hw/2, width: hw, height: hw))
            NSColor.white.setFill(); handle.fill()
        }
    }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 20) }
}

// MARK: - PlayerWindow

final class PlayerWindow: NSWindow, NSWindowDelegate {
    private let pv: PlayerView
    var onOpen: (() -> Void)?

    private var folderVideos: [URL] = []
    private var videoIndex: Int = 0

    init() {
        pv = PlayerView()
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        self.delegate = self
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
        pv.onOpen = { [weak self] in self?.onOpen?() }
        pv.onEnded = { [weak self] in self?.nextVideo() }
    }

    func open(url: URL) {
        folderVideos = videosInFolder(url)
        // Find by standardised URL first, fall back to filename match
        let std = url.standardizedFileURL
        videoIndex = folderVideos.firstIndex(of: std)
            ?? folderVideos.firstIndex(where: { $0.lastPathComponent == url.lastPathComponent })
            ?? 0
        syncNav()
        let name = url.deletingPathExtension().lastPathComponent
        pv.load(url: url)
        pv.setTitle(name)
        title = name
    }

    @objc func togglePlay() { pv.togglePlay() }

    @objc func prevVideo() {
        guard videoIndex > 0 else { return }
        videoIndex -= 1
        open(url: folderVideos[videoIndex])
    }

    @objc func nextVideo() {
        guard videoIndex < folderVideos.count - 1 else { return }
        videoIndex += 1
        open(url: folderVideos[videoIndex])
    }

    private func syncNav() {
        pv.hasPrev = videoIndex > 0
        pv.hasNext = videoIndex < folderVideos.count - 1
        pv.updateNavButtons()
    }

    override func keyDown(with event: NSEvent) {
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 49:  // Space
            pv.togglePlay()
        case 123: // Left arrow
            pv.seek(by: shift ? -30 : -5)
        case 124: // Right arrow
            pv.seek(by: shift ? 30 : 5)
        case 126: // Up arrow
            pv.changeVolume(by: 0.1)
        case 125: // Down arrow
            pv.changeVolume(by: -0.1)
        case 3:   // F key — fullscreen toggle
            toggleFullScreen(nil)
        case 53:  // Escape — handled by window system in full screen
            if styleMask.contains(.fullScreen) { toggleFullScreen(nil) }
        default:
            super.keyDown(with: event)
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // Fit window to video when video first loads (called by PlayerView)
    func fitToVideo(size: CGSize) {
        guard !styleMask.contains(.fullScreen) else { return }
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let maxW = screen.width * 0.9
        let maxH = screen.height * 0.9
        var w = size.width, h = size.height
        if w > maxW { h = h * maxW / w; w = maxW }
        if h > maxH { w = w * maxH / h; h = maxH }
        // Keep at least 480×310
        w = max(w, 480); h = max(h, 310)
        let frame = NSRect(x: frame.midX - w/2, y: frame.midY - h/2, width: w, height: h)
        setFrame(frame, display: true, animate: false)
    }

    func windowDidEnterFullScreen(_ n: Notification) {
        pv.updateFullscreenButton(isFS: true)
    }
    func windowDidExitFullScreen(_ n: Notification) {
        pv.updateFullscreenButton(isFS: false)
    }
}

// MARK: - PlayerView

final class PlayerView: NSView {
    var onPrev: (() -> Void)?
    var onNext: (() -> Void)?
    var onOpen: (() -> Void)?
    var onEnded: (() -> Void)?
    var hasPrev = false
    var hasNext = false

    // Player
    private var player: AVPlayer?
    private let avView: AVPlayerView = {
        let v = AVPlayerView()
        v.controlsStyle = .none
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()
    private var timeObserver: Any?
    private var endObserver: Any?
    private var statusKVO: NSKeyValueObservation?
    private var playingKVO: NSKeyValueObservation?
    private var duration: Double = 0
    private var isSeeking = false
    private var isPlaying = false

    // Controls container
    private let controls = NSView()
    private var controlsVisible = true
    private var hideTimer: Timer?
    private var tracking: NSTrackingArea?

    // Widgets
    private let seekBar = SeekBar()
    private let prevBtn = makeButton("backward.fill", size: 18)
    private let playBtn = makeButton("play.fill", size: 24)
    private let nextBtn = makeButton("forward.fill", size: 18)
    private let timeLabel = makeLabel()
    private let durLabel = makeLabel()
    private let volBtn = makeButton("speaker.wave.2.fill", size: 16)
    private let volSlider: NSSlider = {
        let s = NSSlider(value: 1.0, minValue: 0, maxValue: 1.0, target: nil, action: nil)
        s.translatesAutoresizingMaskIntoConstraints = false
        s.controlSize = .small
        return s
    }()
    private let fsBtn = makeButton("arrow.up.left.and.arrow.down.right", size: 15)

    // Title overlay (top-center, fades with controls)
    private let titleLabel: NSTextField = {
        let f = NSTextField()
        f.isEditable = false; f.isSelectable = false
        f.isBezeled = false; f.drawsBackground = false
        f.textColor = .white
        f.font = .systemFont(ofSize: 13, weight: .semibold)
        f.alignment = .center
        f.lineBreakMode = .byTruncatingMiddle
        f.translatesAutoresizingMaskIntoConstraints = false
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 0, alpha: 0.9)
        sh.shadowBlurRadius = 4
        sh.shadowOffset = NSSize(width: 0, height: -1)
        f.shadow = sh
        return f
    }()

    // Drop overlay (shown when no video is loaded)
    private let dropLabel: NSTextField = {
        let f = NSTextField()
        f.isEditable = false; f.isSelectable = false
        f.isBezeled = false; f.drawsBackground = false
        f.textColor = NSColor(white: 1, alpha: 0.35)
        f.font = .systemFont(ofSize: 18, weight: .medium)
        f.alignment = .center
        f.stringValue = "Drop a video here or click to open"
        f.translatesAutoresizingMaskIntoConstraints = false
        return f
    }()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = CGColor.black

        addSubview(avView)
        NSLayoutConstraint.activate([
            avView.topAnchor.constraint(equalTo: topAnchor),
            avView.leadingAnchor.constraint(equalTo: leadingAnchor),
            avView.trailingAnchor.constraint(equalTo: trailingAnchor),
            avView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        setupControls()
        setupDrop()
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Setup

    private func setupControls() {
        // Gradient background for controls
        controls.wantsLayer = true
        let gradient = CAGradientLayer()
        gradient.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0.72)]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        controls.layer?.addSublayer(gradient)
        controls.layer?.masksToBounds = false

        addSubview(controls)

        // Seek bar
        seekBar.translatesAutoresizingMaskIntoConstraints = false
        seekBar.target = self; seekBar.action = #selector(seekBarChanged)
        controls.addSubview(seekBar)

        // Transport buttons
        [prevBtn, playBtn, nextBtn].forEach { controls.addSubview($0) }

        // Time labels
        let slashLabel = makeLabel()
        slashLabel.stringValue = "/"; slashLabel.textColor = NSColor(white: 0.5, alpha: 1)
        controls.addSubview(timeLabel)
        controls.addSubview(slashLabel)
        controls.addSubview(durLabel)

        // Volume
        volBtn.target = self; volBtn.action = #selector(toggleMute)
        volSlider.target = self; volSlider.action = #selector(volChanged)
        controls.addSubview(volBtn)
        controls.addSubview(volSlider)

        // Fullscreen
        fsBtn.target = self; fsBtn.action = #selector(toggleFullscreen)
        controls.addSubview(fsBtn)

        // Nav button callbacks
        prevBtn.target = self; prevBtn.action = #selector(doPrev)
        nextBtn.target = self; nextBtn.action = #selector(doNext)
        playBtn.target = self; playBtn.action = #selector(doPlayPause)

        // Layout constraints inside controls
        let seekH: CGFloat = 24
        let rowH: CGFloat = 60
        controls.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            // Controls pinned to bottom
            controls.leadingAnchor.constraint(equalTo: leadingAnchor),
            controls.trailingAnchor.constraint(equalTo: trailingAnchor),
            controls.bottomAnchor.constraint(equalTo: bottomAnchor),
            controls.heightAnchor.constraint(equalToConstant: seekH + rowH),

            // Seek bar: top of controls, full width with padding
            seekBar.topAnchor.constraint(equalTo: controls.topAnchor, constant: 4),
            seekBar.leadingAnchor.constraint(equalTo: controls.leadingAnchor, constant: 16),
            seekBar.trailingAnchor.constraint(equalTo: controls.trailingAnchor, constant: -16),
            seekBar.heightAnchor.constraint(equalToConstant: seekH),

            // Prev / Play / Next — left cluster
            prevBtn.leadingAnchor.constraint(equalTo: controls.leadingAnchor, constant: 12),
            prevBtn.centerYAnchor.constraint(equalTo: controls.bottomAnchor, constant: -(rowH / 2)),
            prevBtn.widthAnchor.constraint(equalToConstant: 36),
            prevBtn.heightAnchor.constraint(equalToConstant: 36),

            playBtn.leadingAnchor.constraint(equalTo: prevBtn.trailingAnchor, constant: 4),
            playBtn.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            playBtn.widthAnchor.constraint(equalToConstant: 44),
            playBtn.heightAnchor.constraint(equalToConstant: 44),

            nextBtn.leadingAnchor.constraint(equalTo: playBtn.trailingAnchor, constant: 4),
            nextBtn.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            nextBtn.widthAnchor.constraint(equalToConstant: 36),
            nextBtn.heightAnchor.constraint(equalToConstant: 36),

            // Time labels (after nav buttons)
            timeLabel.leadingAnchor.constraint(equalTo: nextBtn.trailingAnchor, constant: 12),
            timeLabel.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            timeLabel.widthAnchor.constraint(equalToConstant: 56),

            slashLabel.leadingAnchor.constraint(equalTo: timeLabel.trailingAnchor, constant: 2),
            slashLabel.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            slashLabel.widthAnchor.constraint(equalToConstant: 10),

            durLabel.leadingAnchor.constraint(equalTo: slashLabel.trailingAnchor, constant: 2),
            durLabel.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            durLabel.widthAnchor.constraint(equalToConstant: 56),

            // Fullscreen — far right
            fsBtn.trailingAnchor.constraint(equalTo: controls.trailingAnchor, constant: -14),
            fsBtn.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            fsBtn.widthAnchor.constraint(equalToConstant: 30),
            fsBtn.heightAnchor.constraint(equalToConstant: 30),

            // Volume — left of fullscreen
            volBtn.trailingAnchor.constraint(equalTo: volSlider.leadingAnchor, constant: -4),
            volBtn.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            volBtn.widthAnchor.constraint(equalToConstant: 28),
            volBtn.heightAnchor.constraint(equalToConstant: 28),

            volSlider.trailingAnchor.constraint(equalTo: fsBtn.leadingAnchor, constant: -10),
            volSlider.centerYAnchor.constraint(equalTo: prevBtn.centerYAnchor),
            volSlider.widthAnchor.constraint(equalToConstant: 80),
        ])

        updateNavButtons()
    }

    private func setupDrop() {
        addSubview(dropLabel)
        NSLayoutConstraint.activate([
            dropLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            dropLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        // Title label — top-center, respects traffic-light buttons on left
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 80),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -80),
        ])
    }

    func setTitle(_ name: String) {
        titleLabel.stringValue = name
    }

    // AVPlayerView eats mouse events; route them to PlayerView so clicks/drag-to-move/controls work.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let v = super.hitTest(point)
        if let v, v === avView || v.isDescendant(of: avView) { return self }
        return v
    }

    // MARK: - Layout

    override func layout() {
        super.layout()
        if let gradient = controls.layer?.sublayers?.first as? CAGradientLayer {
            gradient.frame = controls.bounds
        }
    }

    // MARK: - Load

    func load(url: URL) {
        dropLabel.isHidden = true

        // Tear down previous player
        if let old = timeObserver, let p = player { p.removeTimeObserver(old) }
        if let obs = endObserver { NotificationCenter.default.removeObserver(obs) }
        statusKVO?.invalidate()
        playingKVO?.invalidate()
        player?.pause()

        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        player = p
        avView.player = p
        volSlider.doubleValue = Double(p.volume)

        // Observe playing state
        playingKVO = p.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            DispatchQueue.main.async { self?.syncPlayButton(player.timeControlStatus == .playing) }
        }

        // Periodic time update
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = p.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            self?.updateTime(time)
        }

        // End of video
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in self?.onEnded?() }

        // Get duration and video size once asset loads
        Task {
            let asset = item.asset
            if let tracks = try? await asset.loadTracks(withMediaType: .video),
               let track = tracks.first,
               let size = try? await track.load(.naturalSize) {
                let transform = try? await track.load(.preferredTransform)
                let transformed = transform.map { size.applying($0) } ?? size
                let w = abs(transformed.width), h = abs(transformed.height)
                await MainActor.run {
                    if w > 0 && h > 0 {
                        (self.window as? PlayerWindow)?.fitToVideo(size: CGSize(width: w, height: h))
                    }
                }
            }
            if let d = try? await asset.load(.duration) {
                let secs = CMTimeGetSeconds(d)
                await MainActor.run {
                    self.duration = secs.isFinite ? secs : 0
                    self.durLabel.stringValue = formatTime(self.duration)
                }
            }
        }

        p.play()
        isPlaying = true
        showControls(autoHide: true)
    }

    // MARK: - Playback controls

    func togglePlay() {
        guard let p = player else { onOpen?(); return }
        if isPlaying { p.pause() } else { p.play() }
        isPlaying = !isPlaying
        syncPlayButton(isPlaying)
        if isPlaying { scheduleHide() } else { showControls(autoHide: false) }
    }

    func seek(by seconds: Double) {
        guard let p = player else { return }
        let current = CMTimeGetSeconds(p.currentTime())
        let target = max(0, min(duration, current + seconds))
        p.seek(to: CMTime(seconds: target, preferredTimescale: 600),
               toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func changeVolume(by delta: Double) {
        guard let p = player else { return }
        let v = max(0, min(1, Double(p.volume) + delta))
        p.volume = Float(v)
        volSlider.doubleValue = v
        updateVolumeIcon(v)
    }

    func updateNavButtons() {
        prevBtn.isEnabled = hasPrev
        nextBtn.isEnabled = hasNext
        prevBtn.contentTintColor = hasPrev ? .white : NSColor(white: 1, alpha: 0.3)
        nextBtn.contentTintColor = hasNext ? .white : NSColor(white: 1, alpha: 0.3)
    }

    func updateFullscreenButton(isFS: Bool) {
        let sym = isFS ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        fsBtn.image = NSImage(systemSymbolName: sym, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
    }

    // MARK: - Private helpers

    private func syncPlayButton(_ playing: Bool) {
        isPlaying = playing
        let sym = playing ? "pause.fill" : "play.fill"
        let cfg = NSImage.SymbolConfiguration(pointSize: 24, weight: .medium)
        playBtn.image = NSImage(systemSymbolName: sym, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
    }

    private func updateTime(_ time: CMTime) {
        guard !isSeeking else { return }
        let secs = CMTimeGetSeconds(time)
        guard secs.isFinite else { return }
        timeLabel.stringValue = formatTime(secs)
        if duration > 0 { seekBar.value = secs / duration }
    }

    private func updateVolumeIcon(_ vol: Double) {
        let sym = vol == 0 ? "speaker.slash.fill" : vol < 0.4 ? "speaker.fill" : "speaker.wave.2.fill"
        let cfg = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        volBtn.image = NSImage(systemSymbolName: sym, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
    }

    // MARK: - Control actions

    @objc private func doPlayPause() { togglePlay() }
    @objc private func doPrev() { onPrev?() }
    @objc private func doNext() { onNext?() }

    @objc private func seekBarChanged() {
        guard let p = player, duration > 0 else { return }
        let target = seekBar.value * duration
        isSeeking = true
        p.seek(to: CMTime(seconds: target, preferredTimescale: 600),
               toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            self?.isSeeking = false
        }
    }

    @objc private func volChanged() {
        guard let p = player else { return }
        p.volume = Float(volSlider.doubleValue)
        updateVolumeIcon(volSlider.doubleValue)
    }

    @objc private func toggleMute() {
        guard let p = player else { return }
        p.isMuted = !p.isMuted
        let sym = p.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"
        let cfg = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        volBtn.image = NSImage(systemSymbolName: sym, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
    }

    @objc private func toggleFullscreen() {
        window?.toggleFullScreen(nil)
    }

    // MARK: - Controls visibility

    func showControls(autoHide: Bool) {
        hideTimer?.invalidate()
        guard !controlsVisible else {
            if autoHide && isPlaying { scheduleHide() }
            return
        }
        controlsVisible = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            controls.animator().alphaValue = 1
            titleLabel.animator().alphaValue = 1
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
        hideTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
            self?.hideControls()
        }
    }

    // MARK: - Mouse tracking

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        tracking = NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited, .mouseMoved], owner: self, userInfo: nil)
        addTrackingArea(tracking!)
    }

    override func mouseMoved(with event: NSEvent) {
        showControls(autoHide: true)
        // Show the cursor
        NSCursor.arrow.set()
    }

    override func mouseEntered(with event: NSEvent) {
        showControls(autoHide: true)
    }

    override func mouseExited(with event: NSEvent) {
        if isPlaying { hideControls() }
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            // Double-click = fullscreen toggle
            window?.toggleFullScreen(nil)
        } else {
            // Single click after showing controls
            showControls(autoHide: true)
        }
    }

    // MARK: - Drag and drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        let hasVideo = urls.contains { VIDEO_EXTS.contains($0.pathExtension.lowercased()) || isAudiovisual($0) }
        return hasVideo ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        if let url = urls.first {
            (window as? PlayerWindow)?.open(url: url)
            return true
        }
        return false
    }

    private func isAudiovisual(_ url: URL) -> Bool {
        let vals = try? url.resourceValues(forKeys: [.contentTypeKey])
        return vals?.contentType?.conforms(to: .audiovisualContent) ?? false
    }
}
