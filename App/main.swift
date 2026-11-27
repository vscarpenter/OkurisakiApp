import AppKit

// The host is a background agent with no storyboard, so it creates its own delegate.
// NSApplication holds its delegate weakly, so this global keeps it alive.
let appDelegate = AppDelegate()
NSApplication.shared.delegate = appDelegate
NSApplication.shared.run()
