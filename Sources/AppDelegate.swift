import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let host = NSHostingController(rootView: PopoverView(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.delegate = self
        // The system's popover animation takes ~0.5 s to open and as long to close here, and
        // `isShown` stays true throughout the close, so a second click is swallowed. The popover
        // is this app's only UI: appearing and dismissing at once reads as responsive.
        popover.animates = false

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let icon = NSImage(systemSymbolName: "key.fill", accessibilityDescription: "mfabar")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)

        model.dismissPopover = { [weak self] in self?.popover.performClose(nil) }
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    /// The row clock ticks only while the popover is on screen. Set on will, not did, so the
    /// rows are live from the first frame and a close stops the clock immediately.
    func popoverWillShow(_ notification: Notification) {
        model.setPopoverOpen(true)
    }

    func popoverWillClose(_ notification: Notification) {
        model.setPopoverOpen(false)
    }
}