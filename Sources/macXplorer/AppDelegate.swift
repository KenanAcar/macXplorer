import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var mainController: MainWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.applicationIconImage = AppIcon.image(size: 512)
        NSApp.mainMenu = buildMenu()
        let c = MainWindowController()
        c.showWindow(nil)
        mainController = c
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // MARK: - About

    @objc func showAbout(_ sender: Any?) {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let credits = NSMutableAttributedString(
            string: "Kenan Acar\n",
            attributes: [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: para])
        credits.append(NSAttributedString(
            string: "github.com/KenanAcar",
            attributes: [.font: font, .paragraphStyle: para,
                         .link: URL(string: "https://github.com/KenanAcar")!]))
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "© 2026 Kenan Acar",
        ])
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Menu

    private func fkey(_ code: Int) -> String { String(Character(UnicodeScalar(code)!)) }

    private func item(_ title: String, _ action: Selector?, _ key: String = "",
                      _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = key.isEmpty ? [] : mods
        return i
    }

    private func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let m = NSMenu(title: title)
        items.forEach(m.addItem)
        top.submenu = m
        return top
    }

    private func buildMenu() -> NSMenu {
        let main = NSMenu()

        main.addItem(menu("macXplorer", [
            item("macXplorer Hakkında", #selector(showAbout(_:))),
            .separator(),
            item("macXplorer'ı Gizle", #selector(NSApplication.hide(_:)), "h", [.command, .shift]),
            item("Diğerlerini Gizle", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            .separator(),
            item("macXplorer'dan Çık", #selector(NSApplication.terminate(_:)), "q"),
        ]))

        main.addItem(menu("Dosya", [
            item("Soldan Sağa Kopyala", #selector(MainWindowController.copyLeftToRight(_:)), "r"),
            item("Sağdan Sola Kopyala", #selector(MainWindowController.copyRightToLeft(_:)), "l"),
            .separator(),
            item("Karşı Panele Kopyala", #selector(MainWindowController.copyToOther(_:)), fkey(NSF5FunctionKey), []),
            item("Karşı Panele Taşı", #selector(MainWindowController.moveToOther(_:)), fkey(NSF6FunctionKey), []),
            item("Yeni Klasör", #selector(MainWindowController.newFolder(_:)), fkey(NSF7FunctionKey), []),
            item("Yeniden Adlandır", #selector(MainWindowController.renameSelected(_:)), fkey(NSF2FunctionKey), []),
            item("Çöp Sepetine Taşı", #selector(MainWindowController.trashSelected(_:)), fkey(NSF8FunctionKey), []),
            item("Çöp Sepetine Taşı ", #selector(MainWindowController.trashSelected(_:)), "\u{8}"),
            .separator(),
            item("Aç", #selector(MainWindowController.openSelection(_:)), "o"),
            item("Burada Terminal Aç", #selector(MainWindowController.openTerminal(_:)), "t"),
            item("Finder'da Göster", #selector(MainWindowController.revealInFinder(_:)), "r", [.command, .shift]),
            .separator(),
            item("Pencereyi Kapat", #selector(NSWindow.performClose(_:)), "w"),
        ]))

        main.addItem(menu("Düzen", [
            item("Geri Al", Selector(("undo:")), "z"),
            item("Yinele", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Kes", #selector(NSText.cut(_:)), "x"),
            item("Kopyala", #selector(NSText.copy(_:)), "c"),
            item("Yapıştır", #selector(NSText.paste(_:)), "v"),
            item("Tümünü Seç", #selector(NSText.selectAll(_:)), "a"),
        ]))

        main.addItem(menu("Görünüm", [
            item("Gizli Dosyaları Göster", #selector(MainWindowController.toggleHidden(_:)), ".", [.command, .shift]),
            item("Yenile", #selector(MainWindowController.refresh(_:)), "r", [.control]),
            .separator(),
            item("Boyut Panosu", #selector(MainWindowController.showDashboard(_:)), "d"),
            .separator(),
            item("Panelleri Değiştir", #selector(MainWindowController.swapPanels(_:)), "u"),
            item("Karşı Paneli Eşitle", #selector(MainWindowController.equalizePanels(_:)), "e"),
            item("Sol Panel", #selector(MainWindowController.focusLeft(_:)), "1"),
            item("Sağ Panel", #selector(MainWindowController.focusRight(_:)), "2"),
        ]))

        main.addItem(menu("Git", [
            item("Üst Klasör", #selector(MainWindowController.goUp(_:)), fkey(NSUpArrowFunctionKey)),
            item("Ana Klasör", #selector(MainWindowController.goHome(_:)), "h"),
        ]))

        let windowMenu = menu("Pencere", [
            item("Küçült", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Büyüt", #selector(NSWindow.performZoom(_:))),
        ])
        main.addItem(windowMenu)
        NSApp.windowsMenu = windowMenu.submenu
        return main
    }
}
