import AppKit
import UniformTypeIdentifiers

struct FileItem {
    let url: URL
    let name: String
    /// Navigable folder (packages such as .app are treated as files).
    let isDirectory: Bool
    let isPackage: Bool
    let isParent: Bool
    let isHidden: Bool
    let size: Int64?
    let modified: Date?

    static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isHiddenKey,
        .fileSizeKey, .contentModificationDateKey,
    ]

    static func parent(of dir: URL) -> FileItem {
        FileItem(url: dir.deletingLastPathComponent(), name: "..", isDirectory: true,
                 isPackage: false, isParent: true, isHidden: false, size: nil, modified: nil)
    }

    static func load(directory: URL, showHidden: Bool) throws -> [FileItem] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: resourceKeys,
            options: showHidden ? [] : [.skipsHiddenFiles])
        return urls.map(make)
    }

    static func make(_ url: URL) -> FileItem {
        let v = try? url.resourceValues(forKeys: Set(resourceKeys))
        var isDir = v?.isDirectory ?? false
        if v?.isSymbolicLink == true {
            var d: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &d) { isDir = d.boolValue }
        }
        let isPkg = v?.isPackage ?? false
        return FileItem(url: url, name: url.lastPathComponent,
                        isDirectory: isDir && !isPkg, isPackage: isPkg, isParent: false,
                        isHidden: v?.isHidden ?? url.lastPathComponent.hasPrefix("."),
                        size: isDir ? nil : Int64(v?.fileSize ?? 0),
                        modified: v?.contentModificationDate)
    }

    // MARK: Icons

    private static var extIconCache: [String: NSImage] = [:]
    private static let folderIcon: NSImage = {
        let i = NSWorkspace.shared.icon(for: .folder); i.size = NSSize(width: 16, height: 16); return i
    }()
    private static let upIcon: NSImage = {
        NSImage(systemSymbolName: "arrow.turn.left.up", accessibilityDescription: L("Enclosing folder", "Üst klasör")) ?? folderIcon
    }()

    var icon: NSImage {
        if isParent { return Self.upIcon }
        if isDirectory { return Self.folderIcon }
        if isPackage {
            let i = NSWorkspace.shared.icon(forFile: url.path); i.size = NSSize(width: 16, height: 16); return i
        }
        let ext = url.pathExtension.lowercased()
        if let c = Self.extIconCache[ext] { return c }
        let type = UTType(filenameExtension: ext) ?? .data
        let i = NSWorkspace.shared.icon(for: type)
        i.size = NSSize(width: 16, height: 16)
        Self.extIconCache[ext] = i
        return i
    }
}

enum Fmt {
    static let bytes: ByteCountFormatter = {
        let f = ByteCountFormatter(); f.countStyle = .file; return f
    }()
    static let date: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy HH:mm"; return f
    }()
    static func size(_ n: Int64) -> String { bytes.string(fromByteCount: n) }
}

func pathExists(_ url: URL) -> Bool {
    // Does not follow symlinks, so broken links count as existing.
    (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
}
