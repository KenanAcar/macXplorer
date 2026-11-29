import AppKit

enum ConflictPolicy { case overwrite, skip }

final class CancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
}

private struct Cancelled: Error {}

/// Copies or moves files on a background thread. Folders are merged into existing ones on copy.
final class TransferEngine: @unchecked Sendable {
    typealias Progress = (_ fraction: Double, _ currentName: String) -> Void

    private let token: CancelToken
    private let policy: ConflictPolicy
    private let progress: Progress
    private let fm = FileManager()
    private var totalBytes: Int64 = 0
    private var doneBytes: Int64 = 0
    private var lastReport = Date.distantPast
    private(set) var errors: [String] = []

    init(token: CancelToken, policy: ConflictPolicy, progress: @escaping Progress) {
        self.token = token
        self.policy = policy
        self.progress = progress
    }

    func run(sources: [URL], destination: URL, move: Bool) {
        if move {
            for (i, src) in sources.enumerated() {
                if token.isCancelled { return }
                report(Double(i) / Double(sources.count), src.lastPathComponent, force: true)
                moveItem(src, to: destination.appendingPathComponent(src.lastPathComponent))
            }
        } else {
            totalBytes = sources.reduce(0) { $0 + sizeOf($1) }
            for src in sources {
                do { try copyTree(src, destination.appendingPathComponent(src.lastPathComponent)) }
                catch is Cancelled { return }
                catch { errors.append("\(src.lastPathComponent): \(error.localizedDescription)") }
            }
        }
        report(1, "", force: true)
    }

    private func moveItem(_ src: URL, to dst: URL) {
        do {
            if pathExists(dst) {
                if policy == .skip { return }
                if isRealDirectory(src) && isRealDirectory(dst) {
                    // Merge folders instead of wiping the destination.
                    let before = errors.count
                    try copyTree(src, dst)
                    if errors.count == before { try fm.removeItem(at: src) }
                    return
                }
                try fm.removeItem(at: dst)
            }
            try fm.moveItem(at: src, to: dst)
        } catch is Cancelled {
        } catch {
            errors.append("\(src.lastPathComponent): \(error.localizedDescription)")
        }
    }

    private func copyTree(_ src: URL, _ dst: URL) throws {
        if token.isCancelled { throw Cancelled() }
        if isRealDirectory(src) {
            var isDir: ObjCBool = false
            let exists = fm.fileExists(atPath: dst.path, isDirectory: &isDir)
            if exists && !isDir.boolValue {
                if policy == .skip { doneBytes += sizeOf(src); return }
                try fm.removeItem(at: dst)
            }
            if !exists || !isDir.boolValue {
                try fm.createDirectory(at: dst, withIntermediateDirectories: false)
            }
            let children = try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil, options: [])
            for child in children {
                do { try copyTree(child, dst.appendingPathComponent(child.lastPathComponent)) }
                catch is Cancelled { throw Cancelled() }
                catch { errors.append("\(child.path): \(error.localizedDescription)") }
            }
        } else {
            let size = fileSize(src)
            report(totalBytes > 0 ? Double(doneBytes) / Double(totalBytes) : 0, src.lastPathComponent)
            if pathExists(dst) {
                if policy == .skip { doneBytes += size; return }
                try fm.removeItem(at: dst)
            }
            try fm.copyItem(at: src, to: dst)
            doneBytes += size
        }
    }

    private func isRealDirectory(_ url: URL) -> Bool {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        return v?.isDirectory == true && v?.isSymbolicLink != true
    }

    private func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    private func sizeOf(_ url: URL) -> Int64 {
        guard isRealDirectory(url) else { return fileSize(url) }
        var total: Int64 = 0
        let e = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [])
        while let u = e?.nextObject() as? URL {
            if token.isCancelled { break }
            total += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }

    private func report(_ fraction: Double, _ name: String, force: Bool = false) {
        let now = Date()
        guard force || now.timeIntervalSince(lastReport) > 0.08 else { return }
        lastReport = now
        progress(min(max(fraction, 0), 1), name)
    }
}

/// Sheet with a progress bar and a cancel button.
final class ProgressSheet: NSObject {
    let window: NSWindow
    private let label = NSTextField(labelWithString: "")
    private let bar = NSProgressIndicator()
    private let onCancel: () -> Void

    init(title: String, onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 120),
                          styleMask: [.titled], backing: .buffered, defer: false)
        super.init()

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .boldSystemFont(ofSize: 13)
        label.lineBreakMode = .byTruncatingMiddle
        label.textColor = .secondaryLabelColor
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 1
        let cancel = NSButton(title: L("Cancel", "İptal"), target: self, action: #selector(cancelPressed))
        cancel.keyEquivalent = "\u{1b}"

        let stack = NSStackView(views: [titleLabel, label, bar, cancel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = stack
        bar.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40).isActive = true
        label.widthAnchor.constraint(equalTo: bar.widthAnchor).isActive = true
        stack.setCustomSpacing(12, after: bar)
        cancel.translatesAutoresizingMaskIntoConstraints = false
        cancel.trailingAnchor.constraint(equalTo: bar.trailingAnchor).isActive = true
    }

    func update(fraction: Double, name: String) {
        bar.doubleValue = fraction
        if !name.isEmpty { label.stringValue = name }
    }

    @objc private func cancelPressed() {
        label.stringValue = L("Cancelling…", "İptal ediliyor…")
        onCancel()
    }
}
