import AppKit
import SwiftUI

/// Unbuffered diagnostic log (stdout is fully buffered when redirected).
func dlog(_ message: String) {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {

    private var statusItem: NSStatusItem?
    private let usageView = MenuBarUsageView(
        frame: NSRect(x: 0, y: 0, width: 64, height: NSStatusBar.system.thickness)
    )
    private let popover = NSPopover()
    private let store = RamStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: 64)
        usageView.onClick = { [weak self] in self?.togglePopover() }
        usageView.contextMenuProvider = { [weak self] in
            self?.makeStatusMenu() ?? NSMenu()
        }
        item.view = usageView
        statusItem = item

        popover.contentViewController = NSHostingController(rootView: PopoverView(store: store))
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        store.onSample = { [weak self] snapshot in
            guard let self else { return }
            self.usageView.fraction = snapshot.usedFraction
            self.usageView.pressureLevel = snapshot.pressureLevel
            self.usageView.percentLabel = String(format: "%.0f%%", snapshot.usedFraction * 100)
        }
        store.start()

        // Hidden dev/verification flag: `open RamBar.app --args --show-popover`
        // opens the detail popover automatically so it can be screenshotted.
        if CommandLine.arguments.contains("--show-popover") {
            dlog("rambar: --show-popover flag detected, scheduling auto-open")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self else { return }
                // Test mode: keep the popover open regardless of focus changes.
                self.popover.behavior = .applicationDefined
                NSApp.activate(ignoringOtherApps: true)
                dlog("rambar: calling togglePopover, isShown=\(self.popover.isShown)")
                self.togglePopover()
                dlog("rambar: after toggle, isShown=\(self.popover.isShown)")
            }
        }
    }

    // MARK: - NSPopoverDelegate (diagnostics)

    func popoverDidShow(_ notification: Notification) {
        dlog("rambar: popoverDidShow")
    }

    func popoverWillClose(_ notification: Notification) {
        dlog("rambar: popoverWillClose")
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private func togglePopover() {
        guard let view = statusItem?.view else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }
    }

    /// Right-click context menu — the standard macOS escape hatch for menu-bar apps.
    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        let quitItem = NSMenuItem(
            title: "Quit RamBar",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: ""
        )
        quitItem.target = NSApp
        menu.addItem(quitItem)
        return menu
    }
}
