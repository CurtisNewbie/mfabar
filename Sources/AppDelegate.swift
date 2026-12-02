import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    /// How long the pointer must stay off the popover before it folds away.
    private static let hoverCloseDelay: TimeInterval = 0.5
    /// The pointer poll. A timer rather than hover callbacks: menus and sheets are separate
    /// windows, and one poll sees the pointer against every surface the app owns.
    private static let hoverTickInterval: TimeInterval = 0.1

    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let model = AppModel()
    private var hoverTimer: Timer?
    private var outsideSince: Date?
    private var menuTracking = false
    private var menuObservers: [NSObjectProtocol] = []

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

        observeMenus()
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
        startHoverWatch()
    }

    func popoverWillClose(_ notification: Notification) {
        model.setPopoverOpen(false)
        stopHoverWatch()
    }

    /// A menu — the row's context menu, or the gear's — takes the pointer out of the popover
    /// while the user is still working in it. Menu tracking is a nested loop; these
    /// notifications are posted synchronously, so they still arrive while it runs.
    private func observeMenus() {
        let center = NotificationCenter.default
        menuObservers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { [weak self] _ in
                self?.menuTracking = true
                self?.outsideSince = nil
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { [weak self] _ in
                self?.menuTracking = false
                self?.outsideSince = nil
            },
        ]
    }

    private func startHoverWatch() {
        stopHoverWatch()
        let timer = Timer(timeInterval: Self.hoverTickInterval, repeats: true) { [weak self] _ in
            self?.hoverTick()
        }
        // Common modes, so the poll keeps running while a menu or a drag is tracking.
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    private func stopHoverWatch() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        outsideSince = nil
    }

    /// Closes the popover once the pointer has been off it for a moment, but not while it is on
    /// another of the app's own surfaces: a menu, a sheet or alert, or the status item the user
    /// is on their way to click — closing for that click would only make it reopen the popover.
    private func hoverTick() {
        guard popover.isShown,
              let window = popover.contentViewController?.view.window else { return }
        let point = NSEvent.mouseLocation
        if window.frame.contains(point) {
            outsideSince = nil
            return
        }
        if statusItem.button?.window?.frame.contains(point) == true {
            outsideSince = nil
            return
        }
        guard !menuTracking, !model.isDialogPresented else {
            outsideSince = nil
            return
        }
        if let since = outsideSince {
            if Date().timeIntervalSince(since) >= Self.hoverCloseDelay {
                outsideSince = nil
                popover.performClose(nil)
            }
        } else {
            outsideSince = Date()
        }
    }
}