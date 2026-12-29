import SwiftUI

@main enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ note: Notification) {
        #if DEBUG
            if let i = CommandLine.arguments.firstIndex(of: "--snapshots"),
                i + 1 < CommandLine.arguments.count
            {
                Snapshots.run(to: CommandLine.arguments[i + 1])
                return
            }
        #endif
        // Two copies would fight over the notch and the media keys.
        let id = Bundle.main.bundleIdentifier ?? ""
        if !isTestRun, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        // Writing to a helper that has died must be an error, not the end of the app.
        signal(SIGPIPE, SIG_IGN)
        buildMenus()
        MediaService.shared.start()
        StatusService.shared.start()
        HUDService.shared.start()
        ClipboardService.shared.refresh()
        NotchManager.shared.start()
        if !Prefs.shared.d.welcomed && !isTestRun { WelcomeWindow.show() }
        #if DEBUG
            if CommandLine.arguments.contains("--self-test") { SelfTest.run() }
        #endif
    }

    func applicationWillTerminate(_ note: Notification) {
        NotesService.shared.flush()
        MediaService.shared.stop()
    }

    @objc private func openSettings() { SettingsWindow.show() }

    private func buildMenus() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "FreeDot")
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target =
            self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit FreeDot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item

        // Never visible in a menu bar app, but Cmd-V and friends in Settings depend on it.
        let main = NSMenu(), editItem = NSMenuItem(), edit = NSMenu(title: "Edit")
        for (title, action, key) in [
            ("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
            ("Select All", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: title, action: Selector((action)), keyEquivalent: key)
        }
        edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        editItem.submenu = edit
        main.addItem(NSMenuItem())
        main.addItem(editItem)
        NSApp.mainMenu = main
    }
}
