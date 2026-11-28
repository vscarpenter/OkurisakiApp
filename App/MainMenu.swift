import AppKit

/// The menu bar shown while a window is open. The Edit menu matters more than it looks:
/// text fields only get Cut, Copy, Paste, and Undo through its key equivalents.
enum MainMenu {
  static func make() -> NSMenu {
    let main = NSMenu()
    main.addItem(submenu("Okurisaki", appItems()))
    main.addItem(submenu("Edit", editItems()))
    main.addItem(
      submenu(
        "Window",
        [
          item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
          item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ]))
    return main
  }

  private static func appItems() -> [NSMenuItem] {
    [
      item("About Okurisaki", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
      item("Check for Updates…", #selector(AppDelegate.checkForUpdates(_:))),
      .separator(),
      item("Settings…", #selector(AppDelegate.showSettings(_:)), ","),
      .separator(),
      item("Hide Okurisaki", #selector(NSApplication.hide(_:)), "h"),
      item("Quit Okurisaki", #selector(NSApplication.terminate(_:)), "q"),
    ]
  }

  private static func editItems() -> [NSMenuItem] {
    [
      item("Undo", Selector(("undo:")), "z"),
      item("Redo", Selector(("redo:")), "Z"),
      .separator(),
      item("Cut", #selector(NSText.cut(_:)), "x"),
      item("Copy", #selector(NSText.copy(_:)), "c"),
      item("Paste", #selector(NSText.paste(_:)), "v"),
      // SwiftUI's onDeleteCommand answers this item as well as the Delete key.
      item("Delete", #selector(NSText.delete(_:))),
      item("Select All", #selector(NSText.selectAll(_:)), "a"),
    ]
  }

  private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
    let menu = NSMenu(title: title)
    items.forEach(menu.addItem)
    let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    holder.submenu = menu
    return holder
  }

  private static func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
    NSMenuItem(title: title, action: action, keyEquivalent: key)
  }
}
