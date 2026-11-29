import AppKit
import Quartz

enum PanelSide: String { case left, right }

protocol PanelHost: AnyObject {
    func panelDidBecomeActive(_ panel: PanelViewController)
    func panelRequestsSwitch(_ panel: PanelViewController)
    func panel(_ panel: PanelViewController, receivedFiles urls: [URL])
}

/// Table view with Total Commander style keys: Enter opens, Backspace goes up, Tab switches panels,
/// Space toggles Quick Look.
final class FileTableView: NSTableView, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    var onFocus: (() -> Void)?
    var onEnter: (() -> Void)?
    var onBackspace: (() -> Void)?
    var onTab: (() -> Void)?
    /// Files to show in Quick Look (selection, or the focused row).
    var previewURLs: (() -> [URL])?
    private var previewItems: [URL] = []

    // MARK: Quick Look

    func togglePreview() {
        guard let panel = QLPreviewPanel.shared() else { return }
        if QLPreviewPanel.sharedPreviewPanelExists() && panel.isVisible {
            panel.orderOut(nil)
        } else {
            guard !(previewURLs?() ?? []).isEmpty else { NSSound.beep(); return }
            panel.makeKeyAndOrderFront(nil)
        }
    }

    /// Call when the selection changes so an open preview follows the cursor.
    func refreshPreview() {
        guard QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared(),
              panel.isVisible, panel.dataSource === self else { return }
        previewItems = previewURLs?() ?? []
        panel.reloadData()
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        previewItems = previewURLs?() ?? []
        panel.dataSource = self
        panel.delegate = self
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewItems.count }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        previewItems[index] as NSURL
    }

    /// Arrow keys / Space pressed while the preview is focused go to the file list.
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown else { return false }
        keyDown(with: event)
        return true
    }

    /// Zoom animation from the row's icon.
    func previewPanel(_ panel: QLPreviewPanel!, sourceFrameOnScreenFor item: QLPreviewItem!) -> NSRect {
        guard let url = item as? URL ?? (item as? NSURL) as URL?,
              let ds = dataSource as? PanelViewController,
              let row = ds.items.firstIndex(where: { $0.url == url }),
              let window else { return .zero }
        var r = rect(ofRow: row)
        r.size.width = 20
        guard visibleRect.intersects(r) else { return .zero }
        return window.convertToScreen(convert(r, to: nil))
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { onFocus?() }
        return ok
    }

    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.numericPad, .function, .capsLock])
        switch event.keyCode {
        case 36 where mods.isEmpty, 76 where mods.isEmpty: onEnter?(); return
        case 51 where mods.isEmpty: onBackspace?(); return
        case 48 where mods.isEmpty || mods == .shift: onTab?(); return
        case 49 where mods.isEmpty: togglePreview(); return
        default: break
        }
        super.keyDown(with: event)
    }
}

final class ColorView: NSView {
    var color: NSColor = .clear { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) { color.setFill(); dirtyRect.fill() }
}

private extension NSUserInterfaceItemIdentifier {
    static let name = NSUserInterfaceItemIdentifier("name")
    static let size = NSUserInterfaceItemIdentifier("size")
    static let date = NSUserInterfaceItemIdentifier("date")
}

final class PanelViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
    let side: PanelSide
    weak var host: PanelHost?
    private(set) var currentURL: URL
    private(set) var items: [FileItem] = []

    var showHidden = false { didSet { if oldValue != showHidden { reload() } } }
    var isActive = false { didSet { updateActiveAppearance() } }

    let tableView = FileTableView()
    private let scrollView = NSScrollView()
    private let header = ColorView()
    private let pathField = NSTextField()
    private let placesButton = NSPopUpButton(frame: .zero, pullsDown: true)
    private let statusLabel = NSTextField(labelWithString: "")
    private var sortKey = "name"
    private var ascending = true
    private var watcher: DispatchSourceFileSystemObject?
    private var reloadScheduled = false
    private var freeSpace: Int64?

    init(side: PanelSide, url: URL) {
        self.side = side
        self.currentURL = url
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    deinit { watcher?.cancel() }

    // MARK: - View

    override func loadView() {
        let root = NSView()

        header.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(header)

        placesButton.translatesAutoresizingMaskIntoConstraints = false
        placesButton.bezelStyle = .rounded
        placesButton.refusesFirstResponder = true
        placesButton.menu?.delegate = self
        placesButton.addItem(withTitle: "")
        placesButton.item(at: 0)?.image = NSImage(systemSymbolName: "externaldrive", accessibilityDescription: "Konumlar")
        header.addSubview(placesButton)

        pathField.translatesAutoresizingMaskIntoConstraints = false
        pathField.font = .systemFont(ofSize: 12, weight: .medium)
        pathField.lineBreakMode = .byTruncatingHead
        pathField.cell?.usesSingleLineMode = true
        pathField.target = self
        pathField.action = #selector(pathEntered(_:))
        pathField.bezelStyle = .roundedBezel
        header.addSubview(pathField)

        // Table
        let cols: [(NSUserInterfaceItemIdentifier, CGFloat)] = [(.name, 320), (.size, 90), (.date, 130)]
        for (id, width) in cols {
            let c = NSTableColumn(identifier: id)
            c.width = width
            c.minWidth = 50
            // Size sorts largest-first on the first click, like Finder.
            c.sortDescriptorPrototype = NSSortDescriptor(key: id.rawValue, ascending: id != .size)
            if id == .size { c.headerCell.alignment = .right }
            tableView.addTableColumn(c)
        }
        tableView.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]
        tableView.allowsMultipleSelection = true
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.style = .fullWidth
        tableView.rowHeight = 20
        tableView.intercellSpacing = NSSize(width: 6, height: 0)
        tableView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        tableView.autosaveName = "Panel-\(side.rawValue)"
        tableView.autosaveTableColumns = true
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(doubleClicked(_:))
        tableView.registerForDraggedTypes([.fileURL])
        tableView.setDraggingSourceOperationMask(.copy, forLocal: false)
        tableView.setDraggingSourceOperationMask(.copy, forLocal: true)
        tableView.onFocus = { [weak self] in self.map { $0.host?.panelDidBecomeActive($0) } }
        tableView.onEnter = { [weak self] in self?.openSelection() }
        tableView.onBackspace = { [weak self] in self?.goUp() }
        tableView.onTab = { [weak self] in self.map { $0.host?.panelRequestsSwitch($0) } }
        tableView.previewURLs = { [weak self] in
            guard let self else { return [] }
            let sel = self.selectedURLs
            if !sel.isEmpty { return sel }
            return self.focusedItem.flatMap { $0.isParent ? nil : [$0.url] } ?? []
        }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        root.addSubview(scrollView)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        root.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 34),

            placesButton.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 6),
            placesButton.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            placesButton.widthAnchor.constraint(equalToConstant: 52),

            pathField.leadingAnchor.constraint(equalTo: placesButton.trailingAnchor, constant: 6),
            pathField.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -6),
            pathField.centerYAnchor.constraint(equalTo: header.centerYAnchor),

            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            statusLabel.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 3),
            statusLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
            statusLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            statusLabel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -4),

            root.widthAnchor.constraint(greaterThanOrEqualToConstant: 300),
        ])
        view = root
        updateActiveAppearance()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        applyLanguage()
        if !navigate(to: currentURL) {
            navigate(to: FileManager.default.homeDirectoryForCurrentUser)
        }
    }

    private func updateActiveAppearance() {
        header.color = isActive ? NSColor.controlAccentColor.withAlphaComponent(0.28) : NSColor.windowBackgroundColor
        pathField.textColor = isActive ? .labelColor : .secondaryLabelColor
    }

    // MARK: - Navigation

    @discardableResult
    func navigate(to url: URL, selecting name: String? = nil) -> Bool {
        let url = url.standardizedFileURL
        let loaded: [FileItem]
        do {
            loaded = try FileItem.load(directory: url, showHidden: showHidden)
        } catch {
            if isViewLoaded, view.window != nil { presentErrorAlert(error) }
            return false
        }
        currentURL = url
        items = buildList(loaded)
        pathField.stringValue = url.path
        view.window?.title = "macXplorer"
        tableView.reloadData()
        let row = name.flatMap { n in items.firstIndex { $0.name == n } } ?? 0
        selectRow(row)
        freeSpace = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
        updateStatus()
        startWatching()
        UserDefaults.standard.set(url.path, forKey: "path.\(side.rawValue)")
        return true
    }

    func reload(selecting name: String? = nil) {
        let previous = Set(tableView.selectedRowIndexes.compactMap { $0 < items.count ? items[$0].name : nil })
        let previousRow = tableView.selectedRow
        guard let loaded = try? FileItem.load(directory: currentURL, showHidden: showHidden) else {
            // Folder vanished: walk up to the nearest existing parent.
            var u = currentURL
            while !pathExists(u) && u.path != "/" { u = u.deletingLastPathComponent() }
            navigate(to: u)
            return
        }
        items = buildList(loaded)
        tableView.reloadData()
        if let name, let i = items.firstIndex(where: { $0.name == name }) {
            selectRow(i)
        } else {
            let idx = IndexSet(items.indices.filter { previous.contains(items[$0].name) })
            if idx.isEmpty {
                selectRow(max(0, min(previousRow, items.count - 1)))
            } else {
                tableView.selectRowIndexes(idx, byExtendingSelection: false)
            }
        }
        freeSpace = (try? currentURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
        updateStatus()
    }

    func goUp() {
        guard currentURL.path != "/" else { return }
        navigate(to: currentURL.deletingLastPathComponent(), selecting: currentURL.lastPathComponent)
    }

    private func selectRow(_ row: Int) {
        guard row >= 0, row < items.count else { return }
        tableView.selectRowIndexes([row], byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
    }

    private func buildList(_ loaded: [FileItem]) -> [FileItem] {
        let sorted = sort(loaded)
        return currentURL.path == "/" ? sorted : [FileItem.parent(of: currentURL)] + sorted
    }

    private func sort(_ list: [FileItem]) -> [FileItem] {
        let key = sortKey, asc = ascending
        if key == "size" {
            // Like Finder: items without a size ("--", i.e. folders/packages) count as the smallest,
            // so descending puts files largest-first with folders below; folders stay A→Z either way.
            return list.sorted { a, b in
                switch (a.size, b.size) {
                case let (x?, y?) where x != y: return asc ? x < y : x > y
                case (nil, _?): return asc
                case (_?, nil): return !asc
                default: return a.name.localizedStandardCompare(b.name) == .orderedAscending
                }
            }
        }
        return list.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            var r: ComparisonResult
            switch key {
            case "date": r = cmp(a.modified ?? .distantPast, b.modified ?? .distantPast)
            default: r = .orderedSame
            }
            if r == .orderedSame { r = a.name.localizedStandardCompare(b.name) }
            return asc ? r == .orderedAscending : r == .orderedDescending
        }
    }

    private func cmp<T: Comparable>(_ a: T, _ b: T) -> ComparisonResult {
        a < b ? .orderedAscending : (a > b ? .orderedDescending : .orderedSame)
    }

    // MARK: - Watching

    private func startWatching() {
        watcher?.cancel()
        watcher = nil
        let fd = Darwin.open(currentURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .delete, .rename, .link], queue: .main)
        src.setEventHandler { [weak self] in self?.scheduleReload() }
        src.setCancelHandler { close(fd) }
        src.resume()
        watcher = src
    }

    private func scheduleReload() {
        guard !reloadScheduled else { return }
        reloadScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.reloadScheduled = false
            self?.reload()
        }
    }

    // MARK: - Selection helpers

    var selectedItems: [FileItem] {
        tableView.selectedRowIndexes.compactMap { $0 < items.count ? items[$0] : nil }.filter { !$0.isParent }
    }

    var selectedURLs: [URL] { selectedItems.map(\.url) }

    var focusedItem: FileItem? {
        let r = tableView.selectedRow
        return r >= 0 && r < items.count ? items[r] : nil
    }

    /// Re-applies every visible text in the current language (called on load and on language change).
    func applyLanguage() {
        placesButton.toolTip = L("Places and disks", "Konumlar ve diskler")
        let titles: [NSUserInterfaceItemIdentifier: String] = [
            .name: L("Name", "Ad"), .size: L("Size", "Boyut"), .date: L("Date", "Tarih"),
        ]
        for (id, title) in titles { tableView.tableColumn(withIdentifier: id)?.title = title }
        tableView.headerView?.needsDisplay = true
        guard isViewLoaded, !items.isEmpty else { return }
        tableView.reloadData()   // keeps the selection; refreshes "<DIR>" cells
        updateStatus()
    }

    private func updateStatus() {
        let dirs = items.filter { $0.isDirectory && !$0.isParent }.count
        let files = items.filter { !$0.isDirectory }.count
        var s = L("\(dirs) folders, \(files) files", "\(dirs) klasör, \(files) dosya")
        let sel = selectedItems
        if !sel.isEmpty {
            let total = sel.compactMap(\.size).reduce(0, +)
            s += L("  ·  Selected: ", "  ·  Seçili: ") + "\(sel.count) (\(Fmt.size(total)))"
        }
        if let freeSpace { s += L("  ·  Free: ", "  ·  Boş: ") + Fmt.size(freeSpace) }
        statusLabel.stringValue = s
    }

    // MARK: - Actions

    @objc private func pathEntered(_ sender: NSTextField) {
        let raw = (sender.stringValue as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: raw, isDirectory: &isDir), isDir.boolValue {
            navigate(to: URL(fileURLWithPath: raw))
        } else {
            NSSound.beep()
            sender.stringValue = currentURL.path
        }
        view.window?.makeFirstResponder(tableView)
    }

    @objc private func doubleClicked(_ sender: Any?) {
        let r = tableView.clickedRow
        guard r >= 0, r < items.count else { return }
        open(items[r])
    }

    func openSelection() {
        guard let item = focusedItem else { return }
        open(item)
    }

    private func open(_ item: FileItem) {
        if item.isParent { goUp(); return }
        if item.isDirectory { navigate(to: item.url); return }
        NSWorkspace.shared.open(item.url)
    }

    @objc private func placeChosen(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        navigate(to: url)
        view.window?.makeFirstResponder(tableView)
    }

    /// Cmd+C on the file list: put file URLs on the pasteboard (pasteable in Finder too).
    @objc(copy:) func copyFiles(_ sender: Any?) {
        let urls = selectedURLs
        guard !urls.isEmpty else { NSSound.beep(); return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
    }

    /// Cmd+V on the file list: copy pasteboard files into this folder.
    @objc(paste:) func pasteFiles(_ sender: Any?) {
        let urls = NSPasteboard.general.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else { NSSound.beep(); return }
        host?.panel(self, receivedFiles: urls)
    }

    private func presentErrorAlert(_ error: Error) {
        let a = NSAlert(error: error)
        if let w = view.window { a.beginSheetModal(for: w) } else { a.runModal() }
    }

    // MARK: - Places menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let title = NSMenuItem()
        title.image = NSImage(systemSymbolName: "externaldrive", accessibilityDescription: "Konumlar")
        menu.addItem(title)

        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var places: [(String, URL)] = [
            (L("Home", "Ana Klasör"), home),
            (L("Desktop", "Masaüstü"), home.appendingPathComponent("Desktop")),
            (L("Documents", "Belgeler"), home.appendingPathComponent("Documents")),
            (L("Downloads", "İndirilenler"), home.appendingPathComponent("Downloads")),
            (L("Applications", "Uygulamalar"), URL(fileURLWithPath: "/Applications")),
        ]
        let icloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        if pathExists(icloud) { places.append(("iCloud Drive", icloud)) }
        for (name, url) in places { menu.addItem(placeItem(name, url)) }

        menu.addItem(.separator())
        menu.addItem(placeItem(L("/ (Root)", "/ (Kök)"), URL(fileURLWithPath: "/")))
        let vols = fm.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeLocalizedNameKey],
                                        options: [.skipHiddenVolumes]) ?? []
        for v in vols where v.path != "/" {
            let name = (try? v.resourceValues(forKeys: [.volumeLocalizedNameKey]))?.volumeLocalizedName ?? v.lastPathComponent
            menu.addItem(placeItem(name, v))
        }
    }

    private func placeItem(_ title: String, _ url: URL) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(placeChosen(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = url
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        item.image = icon
        return item
    }

    // MARK: - Table data source / delegate

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let id = tableColumn?.identifier, row < items.count else { return nil }
        let cell = (tableView.makeView(withIdentifier: id, owner: self) as? NSTableCellView) ?? makeCell(id)
        let item = items[row]
        switch id {
        case .name:
            cell.textField?.stringValue = item.name
            cell.imageView?.image = item.icon
            cell.textField?.textColor = item.isHidden ? .secondaryLabelColor : .labelColor
        case .size:
            cell.textField?.stringValue = item.size.map(Fmt.size) ?? "--"
            cell.textField?.textColor = item.isDirectory ? .tertiaryLabelColor : .secondaryLabelColor
        case .date:
            cell.textField?.stringValue = item.modified.map { Fmt.date.string(from: $0) } ?? ""
        default: break
        }
        return cell
    }

    private func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = id
        let tf = NSTextField(labelWithString: "")
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.lineBreakMode = .byTruncatingMiddle
        tf.font = id == .name ? .systemFont(ofSize: 13) : .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        if id == .size { tf.alignment = .right }
        if id == .date { tf.textColor = .secondaryLabelColor }
        cell.addSubview(tf)
        cell.textField = tf
        if id == .name {
            let iv = NSImageView()
            iv.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(iv)
            cell.imageView = iv
            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: 16),
                iv.heightAnchor.constraint(equalToConstant: 16),
                tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 5),
            ])
        } else {
            tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2).isActive = true
        }
        NSLayoutConstraint.activate([
            tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateStatus()
        tableView.refreshPreview()
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let d = tableView.sortDescriptors.first, let key = d.key else { return }
        sortKey = key
        ascending = d.ascending
        reload()
    }

    func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int) -> String? {
        tableColumn?.identifier == .name ? items[row].name : nil
    }

    // Drag out (to the other panel or Finder)
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        let item = items[row]
        return item.isParent ? nil : item.url as NSURL
    }

    // Drop in → copy into this folder
    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        if (info.draggingSource as? NSTableView) === tableView { return [] }
        tableView.setDropRow(-1, dropOperation: .on)
        return .copy
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                   dropOperation: NSTableView.DropOperation) -> Bool {
        let urls = info.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else { return false }
        DispatchQueue.main.async { self.host?.panel(self, receivedFiles: urls) }
        return true
    }
}
