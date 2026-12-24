import AppKit

if CommandLine.arguments.contains("--selftest") { exit(runSelfTest()) }
if CommandLine.arguments.contains("--logintest") { exit(runLoginTest()) }
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
