import AppKit

/// Disk usage dashboard (⌘D). Runs the checks from the `file-size-investigate` scripts
/// (report.sh, app_support.sh, bigger_than_5G.sh, android_images.sh), but scoped to a single folder
/// instead of the whole home directory.
final class DashboardWindowController: NSWindowController, NSWindowDelegate {
    struct Entry {
        let url: URL
        let bytes: Int64
        let label: String
    }

    enum Section: Int, CaseIterable {
        case folders, bigFiles, appSupport, android

        var title: String {
            switch self {
            case .folders: return L("Largest Items", "En Büyük Öğeler")
            case .bigFiles: return L("Files Over 5 GB", "5 GB'tan Büyük Dosyalar")
            case .appSupport: return "Application Support"
            case .android: return L("Android Images", "Android İmajları")
            }
        }
    }

    /// Called on double-click: the host shows the entry in the active panel.
    var onReveal: ((URL) -> Void)?

    private(set) var root: URL
    private var generation = 0
    private var running: [Process] = []
    private let lock = NSLock()
    private var pending = 0

    private let headerLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let spinner = NSProgressIndicator()
    private let tabView = NSTabView()
    private var tables: [Section: DashboardTable] = [:]
    private var counts: [Section: Int] = [:]
    private var refreshButton: NSButton?
    private var status: LocalizedText = { "" }

    init(root: URL) {
        self.root = root
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 520, height: 320)
        super.init(window: window)
        window.delegate = self
        window.isReleasedWhenClosed = false
        buildContent(in: window)
        window.center()
        window.setFrameAutosaveName("DashboardWindow")
        applyLanguage()
        NotificationCenter.default.addObserver(self, selector: #selector(applyLanguage),
                                               name: .languageDidChange, object: nil)
    }

    /// Re-applies every text in the current language.
    @objc private func applyLanguage() {
        let name = root.lastPathComponent.isEmpty ? "/" : root.lastPathComponent
        window?.title = L("Size Dashboard", "Boyut Panosu") + " — " + name
        refreshButton?.title = L("Refresh", "Yenile")
        for section in Section.allCases {
            updateTabLabel(section)
            tables[section]?.applyLanguage()
        }
        statusLabel.stringValue = status()
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    // MARK: - UI

    private func buildContent(in window: NSWindow) {
        let content = NSView()

        headerLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        headerLabel.lineBreakMode = .byTruncatingMiddle
        headerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        let refresh = NSButton(title: L("Refresh", "Yenile"), target: self, action: #selector(refresh(_:)))
        refresh.bezelStyle = .rounded
        refresh.keyEquivalent = "r"
        refresh.keyEquivalentModifierMask = .command
        refreshButton = refresh

        let top = NSStackView(views: [headerLabel, spinner, refresh])
        top.orientation = .horizontal
        top.spacing = 8
        top.translatesAutoresizingMaskIntoConstraints = false

        for section in Section.allCases {
            let table = DashboardTable()
            table.onDoubleClick = { [weak self] url in self?.onReveal?(url) }
            tables[section] = table
            let item = NSTabViewItem(identifier: section.rawValue)
            item.label = section.title
            item.view = table
            tabView.addTabViewItem(item)
        }
        tabView.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        content.addSubview(top)
        content.addSubview(tabView)
        content.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
            top.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            top.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            tabView.topAnchor.constraint(equalTo: top.bottomAnchor, constant: 6),
            tabView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 8),
            tabView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -8),
            statusLabel.topAnchor.constraint(equalTo: tabView.bottomAnchor, constant: 4),
            statusLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            statusLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            statusLabel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
        ])
        window.contentView = content
    }

    // MARK: - Scanning

    func show(root: URL, over parent: NSWindow?) {
        self.root = root.standardizedFileURL
        if let window, !window.isVisible, let parent { place(window, over: parent) }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        scan()
    }

    /// Centers the dashboard over the main window, on whichever screen that window is on
    /// (the autosaved frame would otherwise always reopen it on the screen it was last on).
    private func place(_ window: NSWindow, over parent: NSWindow) {
        guard let visible = (parent.screen ?? NSScreen.main)?.visibleFrame else { return }
        var frame = window.frame
        frame.size.width = min(frame.width, visible.width)
        frame.size.height = min(frame.height, visible.height)
        frame.origin.x = parent.frame.midX - frame.width / 2
        frame.origin.y = parent.frame.midY - frame.height / 2
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        window.setFrame(frame, display: false)
    }

    @objc func refresh(_ sender: Any?) { scan() }

    func windowWillClose(_ notification: Notification) { cancel() }

    /// Esc closes the dashboard.
    override func cancelOperation(_ sender: Any?) { window?.performClose(sender) }

    private func cancel() {
        generation += 1
        lock.lock()
        let procs = running
        running.removeAll()
        lock.unlock()
        procs.forEach { if $0.isRunning { $0.terminate() } }
        spinner.stopAnimation(nil)
    }

    private func scan() {
        cancel()
        let gen = generation
        let root = self.root
        headerLabel.stringValue = root.path
        counts.removeAll()
        status = { L("Scanning…", "Taranıyor…") }
        applyLanguage()
        spinner.startAnimation(nil)
        pending = Section.allCases.count

        for section in Section.allCases {
            tables[section]?.show(entries: [], message: { L("Scanning…", "Taranıyor…") })
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self else { return }
                let result = self.compute(section, root: root)
                DispatchQueue.main.async {
                    guard gen == self.generation else { return }
                    self.tables[section]?.show(entries: result.entries, message: result.message)
                    if result.message == nil { self.counts[section] = result.entries.count }
                    self.updateTabLabel(section)
                    self.pending -= 1
                    if self.pending == 0 { self.finish() }
                }
            }
        }
    }

    private func finish() {
        spinner.stopAnimation(nil)
        let total = tables[.folders]?.entries.filter { $0.url.deletingLastPathComponent().path == root.path }
            .reduce(Int64(0)) { $0 + $1.bytes } ?? 0
        let df = DateFormatter()
        df.timeStyle = .medium
        let time = df.string(from: Date())
        status = {
            L("Total: \(formatBytes(total)) · Last scan: \(time) · Double-click: show in pane",
              "Toplam: \(formatBytes(total)) · Son tarama: \(time) · Çift tık: panelde göster")
        }
        statusLabel.stringValue = status()
    }

    private func updateTabLabel(_ section: Section) {
        guard let item = tabView.tabViewItems.first(where: { ($0.identifier as? Int) == section.rawValue }) else { return }
        item.label = counts[section].map { "\(section.title) (\($0))" } ?? section.title
    }

    private func compute(_ section: Section, root: URL) -> (entries: [Entry], message: LocalizedText?) {
        switch section {
        case .folders:
            // report.sh: du -sh ~/* ~/Library/* | sort -hr | head -30
            var paths = children(of: root)
            let library = root.appendingPathComponent("Library")
            if isDirectory(library) { paths += children(of: library) }
            let entries = Array(du(paths, root: root).prefix(30))
            return (entries, entries.isEmpty ? { L("This folder is empty.", "Bu klasör boş.") } : nil)

        case .bigFiles:
            // bigger_than_5G.sh: find ~ -type f -size +5G | sort -hr | head -30
            let entries = Array(bigFiles(in: root, root: root).prefix(30))
            return (entries, entries.isEmpty ? { L("No files over 5 GB in this folder.", "Bu klasörde 5 GB'tan büyük dosya yok.") } : nil)

        case .appSupport:
            // app_support.sh: du -sh ~/Library/Application\ Support/* | sort -hr | head -40
            guard let dir = locate(in: root, candidates: ["Library/Application Support", "Application Support"],
                                   selfName: "Application Support") else {
                return ([], { L("No Application Support folder in this folder.", "Bu klasörde Application Support klasörü yok.") })
            }
            let entries = Array(du(children(of: dir), root: root).prefix(40))
            return (entries, entries.isEmpty ? { L("Application Support is empty.", "Application Support boş.") } : nil)

        case .android:
            // android_images.sh: du -sh ~/Library/Android/sdk/system-images/*/*/* | sort -hr
            guard let dir = locate(in: root,
                                   candidates: ["Library/Android/sdk/system-images", "Android/sdk/system-images",
                                                "sdk/system-images", "system-images"],
                                   selfName: "system-images") else {
                return ([], { L("No Android system-images in this folder.", "Bu klasörde Android system-images yok.") })
            }
            var level = [dir]
            for _ in 0..<3 { level = level.flatMap { children(of: $0).filter(isDirectory) } }
            let entries = du(level, root: root)
            return (entries, entries.isEmpty ? { L("No Android images found.", "Android imajı bulunamadı.") } : nil)
        }
    }

    // MARK: - Shell helpers

    private func locate(in root: URL, candidates: [String], selfName: String) -> URL? {
        if root.lastPathComponent == selfName { return root }
        return candidates.map { root.appendingPathComponent($0) }.first(where: isDirectory)
    }

    private func children(of dir: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
    }

    private func isDirectory(_ url: URL) -> Bool {
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &dir) && dir.boolValue
    }

    private func run(_ tool: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        lock.lock(); running.append(p); lock.unlock()
        defer { lock.lock(); running.removeAll { $0 === p }; lock.unlock() }
        do { try p.run() } catch { return "" }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    /// `du -sk` for each path, sorted largest first.
    private func du(_ paths: [URL], root: URL) -> [Entry] {
        guard !paths.isEmpty else { return [] }
        let output = run("/usr/bin/du", ["-sk"] + paths.map(\.path))
        return output.split(separator: "\n").compactMap { line -> Entry? in
            guard let tab = line.firstIndex(of: "\t"), let kb = Int64(line[..<tab]) else { return nil }
            let url = URL(fileURLWithPath: String(line[line.index(after: tab)...]))
            return Entry(url: url, bytes: kb * 1024, label: relative(url, to: root))
        }.sorted { $0.bytes > $1.bytes }
    }

    private func bigFiles(in dir: URL, root: URL) -> [Entry] {
        let output = run("/usr/bin/find", [dir.path, "-type", "f", "-size", "+5G", "-print0"])
        return output.split(separator: "\0").map { sub -> Entry in
            let url = URL(fileURLWithPath: String(sub))
            let size = (try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]))
                .flatMap { $0.totalFileAllocatedSize ?? $0.fileSize } ?? 0
            return Entry(url: url, bytes: Int64(size), label: relative(url, to: root))
        }.sorted { $0.bytes > $1.bytes }
    }

    private func relative(_ url: URL, to root: URL) -> String {
        let base = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return url.path.hasPrefix(base) ? String(url.path.dropFirst(base.count)) : url.path
    }
}

func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

// MARK: - Table

private final class DashboardTable: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private(set) var entries: [DashboardWindowController.Entry] = []
    var onDoubleClick: ((URL) -> Void)?

    private let tableView = NSTableView()
    private let messageLabel = NSTextField(labelWithString: "")
    private var message: LocalizedText?
    private var maxBytes: Int64 = 1

    override init(frame: NSRect) {
        super.init(frame: frame)
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.documentView = tableView
        scroll.translatesAutoresizingMaskIntoConstraints = false

        for (id, width) in [("size", 90.0), ("bar", 160.0), ("path", 420.0)] {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            col.width = width
            if id != "path" { col.resizingMask = [] }
            tableView.addTableColumn(col)
        }
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.rowHeight = 20
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(doubleClicked(_:))

        messageLabel.textColor = .secondaryLabelColor
        messageLabel.alignment = .center
        messageLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(scroll)
        addSubview(messageLabel)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            messageLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    func show(entries: [DashboardWindowController.Entry], message: LocalizedText?) {
        self.entries = entries
        self.message = message
        maxBytes = max(entries.map(\.bytes).max() ?? 1, 1)
        messageLabel.isHidden = message == nil
        applyLanguage()
        tableView.reloadData()
    }

    func applyLanguage() {
        tableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("size"))?.title = L("Size", "Boyut")
        tableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("path"))?.title = L("Path", "Yol")
        tableView.headerView?.needsDisplay = true
        messageLabel.stringValue = message?() ?? ""
    }

    @objc private func doubleClicked(_ sender: Any?) {
        let row = tableView.clickedRow
        guard row >= 0, row < entries.count else { return }
        onDoubleClick?(entries[row].url)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { entries.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let entry = entries[row]
        switch tableColumn?.identifier.rawValue {
        case "bar":
            let bar = BarView()
            bar.fraction = CGFloat(Double(entry.bytes) / Double(maxBytes))
            return bar
        case "size":
            return label(formatBytes(entry.bytes), alignment: .right, mono: true)
        default:
            let l = label(entry.label, alignment: .left, mono: false)
            l.toolTip = entry.url.path
            return l
        }
    }

    private func label(_ text: String, alignment: NSTextAlignment, mono: Bool) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.alignment = alignment
        l.lineBreakMode = .byTruncatingMiddle
        l.font = mono ? .monospacedDigitSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 12)
        return l
    }
}

private final class BarView: NSView {
    var fraction: CGFloat = 0

    override func draw(_ dirtyRect: NSRect) {
        let track = bounds.insetBy(dx: 4, dy: 5)
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3).fill()
        var fill = track
        fill.size.width = max(2, track.width * min(max(fraction, 0), 1))
        let color: NSColor = fraction > 0.66 ? .systemRed : fraction > 0.33 ? .systemOrange : .controlAccentColor
        color.setFill()
        NSBezierPath(roundedRect: fill, xRadius: 3, yRadius: 3).fill()
    }
}
