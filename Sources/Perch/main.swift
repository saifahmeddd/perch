import AppKit

let app = NSApplication.shared
let perch = Perch()
app.delegate = perch
app.setActivationPolicy(.accessory)
app.run()
