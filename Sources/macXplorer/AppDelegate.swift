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

    // MARK: - Language

    @objc func chooseLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let lang = Language(rawValue: raw),
              lang != Language.current else { return }
        Language.current = lang
        NSApp.mainMenu = buildMenu()
    }

    private func languageMenu() -> NSMenuItem {
        let items = Language.allCases.map { lang -> NSMenuItem in
            let i = item(lang.displayName, #selector(chooseLanguage(_:)))
            i.target = self
            i.representedObject = lang.rawValue
            i.state = lang == Language.current ? .on : .off
            return i
        }
        return menu(L("Language", "Dil"), items)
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
            item(L("About macXplorer", "macXplorer Hakkında"), #selector(showAbout(_:))),
            .separator(),
            languageMenu(),
            .separator(),
            item(L("Hide macXplorer", "macXplorer'ı Gizle"), #selector(NSApplication.hide(_:)), "h", [.command, .shift]),
            item(L("Hide Others", "Diğerlerini Gizle"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            .separator(),
            item(L("Quit macXplorer", "macXplorer'dan Çık"), #selector(NSApplication.terminate(_:)), "q"),
        ]))

        main.addItem(menu(L("File", "Dosya"), [
            item(L("Copy Left to Right", "Soldan Sağa Kopyala"), #selector(MainWindowController.copyLeftToRight(_:)), "r"),
            item(L("Copy Right to Left", "Sağdan Sola Kopyala"), #selector(MainWindowController.copyRightToLeft(_:)), "l"),
            .separator(),
            item(L("Copy to Other Pane", "Karşı Panele Kopyala"), #selector(MainWindowController.copyToOther(_:)), fkey(NSF5FunctionKey), []),
            item(L("Move to Other Pane", "Karşı Panele Taşı"), #selector(MainWindowController.moveToOther(_:)), fkey(NSF6FunctionKey), []),
            item(L("New Folder", "Yeni Klasör"), #selector(MainWindowController.newFolder(_:)), fkey(NSF7FunctionKey), []),
            item(L("Rename", "Yeniden Adlandır"), #selector(MainWindowController.renameSelected(_:)), fkey(NSF2FunctionKey), []),
            item(L("Move to Trash", "Çöp Sepetine Taşı"), #selector(MainWindowController.trashSelected(_:)), fkey(NSF8FunctionKey), []),
            item(L("Move to Trash ", "Çöp Sepetine Taşı "), #selector(MainWindowController.trashSelected(_:)), "\u{8}"),
            .separator(),
            item(L("Open", "Aç"), #selector(MainWindowController.openSelection(_:)), "o"),
            item(L("Open Terminal Here", "Burada Terminal Aç"), #selector(MainWindowController.openTerminal(_:)), "t"),
            item(L("Reveal in Finder", "Finder'da Göster"), #selector(MainWindowController.revealInFinder(_:)), "r", [.command, .shift]),
            .separator(),
            item(L("Close Window", "Pencereyi Kapat"), #selector(NSWindow.performClose(_:)), "w"),
        ]))

        main.addItem(menu(L("Edit", "Düzen"), [
            item(L("Undo", "Geri Al"), Selector(("undo:")), "z"),
            item(L("Redo", "Yinele"), Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item(L("Cut", "Kes"), #selector(NSText.cut(_:)), "x"),
            item(L("Copy", "Kopyala"), #selector(NSText.copy(_:)), "c"),
            item(L("Paste", "Yapıştır"), #selector(NSText.paste(_:)), "v"),
            item(L("Select All", "Tümünü Seç"), #selector(NSText.selectAll(_:)), "a"),
        ]))

        main.addItem(menu(L("View", "Görünüm"), [
            item(L("Show Hidden Files", "Gizli Dosyaları Göster"), #selector(MainWindowController.toggleHidden(_:)), ".", [.command, .shift]),
            item(L("Refresh", "Yenile"), #selector(MainWindowController.refresh(_:)), "r", [.control]),
            .separator(),
            item(L("Size Dashboard", "Boyut Panosu"), #selector(MainWindowController.showDashboard(_:)), "d"),
            .separator(),
            item(L("Swap Panes", "Panelleri Değiştir"), #selector(MainWindowController.swapPanels(_:)), "u"),
            item(L("Sync Other Pane", "Karşı Paneli Eşitle"), #selector(MainWindowController.equalizePanels(_:)), "e"),
            item(L("Left Pane", "Sol Panel"), #selector(MainWindowController.focusLeft(_:)), "1"),
            item(L("Right Pane", "Sağ Panel"), #selector(MainWindowController.focusRight(_:)), "2"),
        ]))

        main.addItem(menu(L("Go", "Git"), [
            item(L("Enclosing Folder", "Üst Klasör"), #selector(MainWindowController.goUp(_:)), fkey(NSUpArrowFunctionKey)),
            item(L("Home", "Ana Klasör"), #selector(MainWindowController.goHome(_:)), "h"),
        ]))

        let windowMenu = menu(L("Window", "Pencere"), [
            item(L("Minimize", "Küçült"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            item(L("Zoom", "Büyüt"), #selector(NSWindow.performZoom(_:))),
        ])
        main.addItem(windowMenu)
        NSApp.windowsMenu = windowMenu.submenu
        return main
    }
}
