import AppKit
import Sparkle
import SwiftUI

/// Opens the settings window and the first-launch guide. While either one is open, the
/// app runs as a regular app with a Dock icon and a menu bar. When the last one closes,
/// it goes back to being a background agent.
final class WindowCoordinator: NSObject, NSWindowDelegate {
  /// Set when the person clicks "Done" in the guide.
  static let guideFinishedKey = "FirstLaunchGuideFinished"

  private let destinations: DestinationsModel
  private let updater: SPUUpdater
  private let setup = SetupStatus()
  private var settingsWindow: NSWindow?
  private var guideWindow: NSWindow?
  private var activationObserver: (any NSObjectProtocol)?

  init(destinations: DestinationsModel, updater: SPUUpdater) {
    self.destinations = destinations
    self.updater = updater
    super.init()
    // Coming back from System Settings, or from Finder after a folder moved, refreshes
    // what the windows show.
    activationObserver = NotificationCenter.default.addObserver(
      forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.setup.refresh()
        self?.destinations.refreshLocations()
      }
    }
  }

  /// The window for opening the app by hand: the guide until it's finished, then settings.
  func showLaunchWindow() {
    if UserDefaults.standard.bool(forKey: Self.guideFinishedKey) {
      showSettings()
    } else {
      showGuide()
    }
  }

  func showSettings() {
    destinations.refreshLocations()
    setup.refresh()
    let window =
      settingsWindow
      ?? makeWindow(
        title: "Okurisaki Settings",
        content: SettingsView(model: destinations, setup: setup, updater: updater),
        autosaveName: "Settings")
    settingsWindow = window
    present(window)
  }

  func showGuide() {
    setup.refresh()
    let guide = FirstLaunchGuide(status: setup, destinations: destinations) { [weak self] in
      self?.finishGuide()
    }
    let window = guideWindow ?? makeWindow(title: "Welcome to Okurisaki", content: guide)
    guideWindow = window
    present(window)
  }

  func windowWillClose(_ notification: Notification) {
    let closing = notification.object as? NSWindow
    // Ends a rename in progress, so the field shows the saved name when settings reopen.
    closing?.makeFirstResponder(nil)
    let anotherIsOpen = [settingsWindow, guideWindow].contains { window in
      guard let window, window !== closing else { return false }
      return window.isVisible
    }
    if !anotherIsOpen {
      NSApp.setActivationPolicy(.accessory)
    }
  }

  private func finishGuide() {
    UserDefaults.standard.set(true, forKey: Self.guideFinishedKey)
    guideWindow?.close()
  }

  private func makeWindow(title: String, content: some View, autosaveName: String? = nil)
    -> NSWindow
  {
    let window = NSWindow(contentViewController: NSHostingController(rootView: content))
    window.title = title
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.center()
    if let autosaveName {
      window.setFrameAutosaveName(autosaveName)
    }
    return window
  }

  private func present(_ window: NSWindow) {
    NSApp.setActivationPolicy(.regular)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }
}
