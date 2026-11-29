import AppKit

final class MainWindowController: NSWindowController, NSWindowDelegate, PanelHost, NSMenuItemValidation {
    let left: PanelViewController
    let right: PanelViewController
    private let split = NSSplitView()
    private var barButtons: [(NSButton, LocalizedText)] = []
    private(set) weak var active: PanelViewController?

    private var other: PanelViewController { active === right ? left : right }
    private var current: PanelViewController { active ?? left }

    private var showHidden: Bool {
        get { UserDefaults.standard.bool(forKey: "showHidden") }
        set { UserDefaults.standard.set(newValue, forKey: "showHidden") }
    }

    init() {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        func saved(_ key: String, _ fallback: URL) -> URL {
            if let p = UserDefaults.standard.string(forKey: key), pathExists(URL(fileURLWithPath: p)) {
                return URL(fileURLWithPath: p)
            }
            return fallback
        }
        left = PanelViewController(side: .left, url: saved("path.left", home))
        right = PanelViewController(side: .right, url: saved("path.right", home.appendingPathComponent("Downloads")))

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "macXplorer"
        window.minSize = NSSize(width: 700, height: 400)
        super.init(window: window)
        window.delegate = self

        left.host = self
        right.host = self
        left.showHidden = showHidden
        right.showHidden = showHidden
        buildContent(in: window)

        window.center()
        window.setFrameAutosaveName("MainWindow")
        window.layoutIfNeeded()
        split.setPosition(split.bounds.width / 2, ofDividerAt: 0)
        window.makeFirstResponder(left.tableView)
        panelDidBecomeActive(left)
        NotificationCenter.default.addObserver(self, selector: #selector(languageDidChange),
                                               name: .languageDidChange, object: nil)
    }

    @objc private func languageDidChange() {
        barButtons.forEach { $0.0.title = $0.1() }
        left.applyLanguage()
        right.applyLanguage()
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    private func buildContent(in window: NSWindow) {
        let content = NSView()
        split.isVertical = true
        split.dividerStyle = .thin
        split.translatesAutoresizingMaskIntoConstraints = false
        split.addArrangedSubview(left.view)
        split.addArrangedSubview(right.view)
        content.addSubview(split)

        let buttons: [(LocalizedText, Selector)] = [
            ({ L("F2 Rename", "F2 Ad Değiştir") }, #selector(renameSelected(_:))),
            ({ "⌘T Terminal" }, #selector(openTerminal(_:))),
            ({ L("F5 Copy", "F5 Kopyala") }, #selector(copyToOther(_:))),
            ({ L("F6 Move", "F6 Taşı") }, #selector(moveToOther(_:))),
            ({ L("F7 New Folder", "F7 Yeni Klasör") }, #selector(newFolder(_:))),
            ({ L("F8 Delete", "F8 Sil") }, #selector(trashSelected(_:))),
        ]
        barButtons = buttons.map { title, sel in
            let b = NSButton(title: title(), target: self, action: sel)
            b.bezelStyle = .rounded
            b.refusesFirstResponder = true
            b.font = .systemFont(ofSize: 12)
            return (b, title)
        }
        let bar = NSStackView(views: barButtons.map(\.0))
        bar.orientation = .horizontal
        bar.distribution = .fillEqually
        bar.spacing = 6
        bar.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(bar)

        NSLayoutConstraint.activate([
            split.topAnchor.constraint(equalTo: content.topAnchor),
            split.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            split.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bar.topAnchor.constraint(equalTo: split.bottomAnchor, constant: 6),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 8),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -8),
            bar.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -8),
        ])
        window.contentView = content
    }

    // MARK: - PanelHost

    func panelDidBecomeActive(_ panel: PanelViewController) {
        active = panel
        left.isActive = panel === left
        right.isActive = panel === right
    }

    func panelRequestsSwitch(_ panel: PanelViewController) {
        window?.makeFirstResponder((panel === left ? right : left).tableView)
    }

    func panel(_ panel: PanelViewController, receivedFiles urls: [URL]) {
        transfer(urls, to: panel.currentURL, move: false)
    }

    // MARK: - Copy / move

    @objc func copyLeftToRight(_ sender: Any?) { transfer(left.selectedURLs, to: right.currentURL, move: false) }
    @objc func copyRightToLeft(_ sender: Any?) { transfer(right.selectedURLs, to: left.currentURL, move: false) }
    @objc func copyToOther(_ sender: Any?) { transfer(current.selectedURLs, to: other.currentURL, move: false) }
    @objc func moveToOther(_ sender: Any?) { transfer(current.selectedURLs, to: other.currentURL, move: true) }

    private func transfer(_ sources: [URL], to dest: URL, move: Bool) {
        guard let window else { return }
        guard !sources.isEmpty else { NSSound.beep(); return }

        let destPath = dest.resolvingSymlinksInPath().standardizedFileURL.path
        for src in sources {
            let parent = src.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
            if parent == destPath {
                alert(L("Source and destination are the same folder.", "Kaynak ve hedef klasör aynı."),
                      L("“\(src.lastPathComponent)” is already in \(dest.path).", "“\(src.lastPathComponent)” zaten \(dest.path) içinde."))
                return
            }
            let srcPath = (parent as NSString).appendingPathComponent(src.lastPathComponent)
            if destPath == srcPath || destPath.hasPrefix(srcPath + "/") {
                alert(L("A folder can't be \(move ? "moved" : "copied") into itself.",
                        "Bir klasör kendi içine \(move ? "taşınamaz" : "kopyalanamaz")."), srcPath)
                return
            }
        }

        var policy = ConflictPolicy.overwrite
        let conflicts = sources.filter { pathExists(dest.appendingPathComponent($0.lastPathComponent)) }
        if !conflicts.isEmpty {
            let a = NSAlert()
            a.messageText = conflicts.count == 1
                ? L("“\(conflicts[0].lastPathComponent)” already exists at the destination.", "“\(conflicts[0].lastPathComponent)” hedefte zaten var.")
                : L("\(conflicts.count) items already exist at the destination.", "\(conflicts.count) öğe hedefte zaten var.")
            a.informativeText = L("Folders will be merged. What should happen to files with the same name?",
                                "Klasörler birleştirilir; aynı isimli dosyalar için ne yapılsın?")
            a.addButton(withTitle: L("Replace", "Üzerine Yaz"))
            a.addButton(withTitle: L("Skip", "Atla"))
            a.addButton(withTitle: L("Cancel", "İptal"))
            switch a.runModal() {
            case .alertFirstButtonReturn: policy = .overwrite
            case .alertSecondButtonReturn: policy = .skip
            default: return
            }
        }

        let token = CancelToken()
        let sheet = ProgressSheet(title: L("\(move ? "Moving" : "Copying") \(sources.count) items → \(dest.path)",
                                            "\(sources.count) öğe \(move ? "taşınıyor" : "kopyalanıyor") → \(dest.path)")) {
            token.cancel()
        }
        var finished = false
        var sheetShown = false
        // Only show the sheet for operations that take noticeable time.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            guard !finished else { return }
            sheetShown = true
            window.beginSheet(sheet.window)
        }

        let engine = TransferEngine(token: token, policy: policy) { fraction, name in
            DispatchQueue.main.async { sheet.update(fraction: fraction, name: name) }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            engine.run(sources: sources, destination: dest, move: move)
            let errors = engine.errors
            DispatchQueue.main.async { [weak self] in
                finished = true
                if sheetShown { window.endSheet(sheet.window) }
                self?.left.reload()
                self?.right.reload()
                if !errors.isEmpty {
                    let shown = errors.prefix(8).joined(separator: "\n")
                    let more = errors.count > 8 ? L("\n… and \(errors.count - 8) more errors", "\n… ve \(errors.count - 8) hata daha") : ""
                    self?.alert(L("\(errors.count) errors occurred during the operation.", "İşlem sırasında \(errors.count) hata oluştu."), shown + more)
                }
            }
        }
    }

    // MARK: - Other file actions

    @objc func trashSelected(_ sender: Any?) {
        let urls = current.selectedURLs
        guard !urls.isEmpty, let window else { NSSound.beep(); return }
        let a = NSAlert()
        a.messageText = urls.count == 1
            ? L("Move “\(urls[0].lastPathComponent)” to the Trash?", "“\(urls[0].lastPathComponent)” Çöp Sepeti'ne taşınsın mı?")
            : L("Move \(urls.count) items to the Trash?", "\(urls.count) öğe Çöp Sepeti'ne taşınsın mı?")
        a.addButton(withTitle: L("Move to Trash", "Çöpe Taşı"))
        a.addButton(withTitle: L("Cancel", "İptal"))
        let panel = current
        a.beginSheetModal(for: window) { resp in
            guard resp == .alertFirstButtonReturn else { return }
            NSWorkspace.shared.recycle(urls) { _, error in
                DispatchQueue.main.async {
                    panel.reload()
                    if let error { NSAlert(error: error).beginSheetModal(for: window) }
                }
            }
        }
    }

    @objc func newFolder(_ sender: Any?) {
        let panel = current
        guard let name = prompt(L("New Folder", "Yeni Klasör"), L("Folder name:", "Klasör adı:"), L("New Folder", "Yeni Klasör")), !name.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: panel.currentURL.appendingPathComponent(name),
                                                    withIntermediateDirectories: true)
            panel.reload(selecting: (name as NSString).pathComponents.first ?? name)
        } catch { presentError(error) }
    }

    @objc func renameSelected(_ sender: Any?) {
        let panel = current
        guard let item = panel.focusedItem, !item.isParent else { NSSound.beep(); return }
        let base = (item.name as NSString).deletingPathExtension
        guard let newName = prompt(L("Rename", "Yeniden Adlandır"), L("New name:", "Yeni ad:"), item.name, selectLength: base.utf16.count),
              !newName.isEmpty, newName != item.name else { return }
        do {
            try FileManager.default.moveItem(at: item.url,
                                             to: item.url.deletingLastPathComponent().appendingPathComponent(newName))
            panel.reload(selecting: newName)
        } catch { presentError(error) }
    }

    /// Opens Terminal (or the app set via `defaults write app.macxplorer terminalBundleID ...`) in the active folder.
    @objc func openTerminal(_ sender: Any?) {
        let id = UserDefaults.standard.string(forKey: "terminalBundleID") ?? "com.apple.Terminal"
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else {
            alert(L("Terminal app not found.", "Terminal uygulaması bulunamadı."), id)
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([current.currentURL], withApplicationAt: app, configuration: config) { _, error in
            if let error { DispatchQueue.main.async { self.presentError(error) } }
        }
    }

    @objc func revealInFinder(_ sender: Any?) {
        let urls = current.selectedURLs
        if urls.isEmpty { NSWorkspace.shared.open(current.currentURL) }
        else { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }

    @objc func openSelection(_ sender: Any?) { current.openSelection() }

    // MARK: - Dashboard

    private var dashboard: DashboardWindowController?

    /// ⌘D: disk usage dashboard for the active panel's folder only.
    @objc func showDashboard(_ sender: Any?) {
        let d = dashboard ?? DashboardWindowController(root: current.currentURL)
        dashboard = d
        d.onReveal = { [weak self] url in self?.reveal(url) }
        d.show(root: current.currentURL, over: window)
    }

    /// Shows `url` in the active panel: folders are entered, files are selected in their parent.
    private func reveal(_ url: URL) {
        let panel = current
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            panel.navigate(to: url)
        } else {
            panel.navigate(to: url.deletingLastPathComponent(), selecting: url.lastPathComponent)
        }
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(panel.tableView)
    }

    // MARK: - View / navigation

    @objc func toggleHidden(_ sender: Any?) {
        showHidden.toggle()
        left.showHidden = showHidden
        right.showHidden = showHidden
    }

    @objc func refresh(_ sender: Any?) { left.reload(); right.reload() }

    @objc func swapPanels(_ sender: Any?) {
        let l = left.currentURL, r = right.currentURL
        left.navigate(to: r)
        right.navigate(to: l)
    }

    @objc func equalizePanels(_ sender: Any?) { other.navigate(to: current.currentURL) }
    @objc func goUp(_ sender: Any?) { current.goUp() }
    @objc func goHome(_ sender: Any?) { current.navigate(to: FileManager.default.homeDirectoryForCurrentUser) }
    @objc func focusLeft(_ sender: Any?) { window?.makeFirstResponder(left.tableView) }
    @objc func focusRight(_ sender: Any?) { window?.makeFirstResponder(right.tableView) }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleHidden(_:)) { menuItem.state = showHidden ? .on : .off }
        return true
    }

    // MARK: - Helpers

    private func alert(_ title: String, _ info: String = "") {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = info
        if let window { a.beginSheetModal(for: window) } else { a.runModal() }
    }

    private func prompt(_ title: String, _ message: String, _ value: String, selectLength: Int? = nil) -> String? {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.addButton(withTitle: L("OK", "Tamam"))
        a.addButton(withTitle: L("Cancel", "İptal"))
        let field = NSTextField(string: value)
        field.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
        a.accessoryView = field
        a.layout()
        a.window.initialFirstResponder = field
        a.window.makeFirstResponder(field)
        if let len = selectLength { field.currentEditor()?.selectedRange = NSRange(location: 0, length: len) }
        guard a.runModal() == .alertFirstButtonReturn else { return nil }
        return field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
