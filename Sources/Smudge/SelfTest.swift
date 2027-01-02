import AppKit
import Carbon.HIToolbox

/// `Smudge --self-test`: types messy text as real key events into its own window and checks what lands there.
final class SelfTest {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
    private let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 520, height: 120))
    private let cases: [(keys: String, want: String)] = [
        ("i wll type on teh keybord ", "i will type on the keyboard "),
        ("so becausr waht yiu ", "so because what you "),
        ("becaus ⌫", "because"),
        ("becaus ⌫e ", "because "),
        ("miniaml ⌫⌫⌫⌫mal ", "minimal "),
        ("seggregated ⌫", "segregated"),
        ("see teh ⌘and teh ", "see teh and the "),
        ("send it form the ", "send it from the "),
        ("send it form teh ⌘", "send it form teh "),
        ("good mornibg, ", "good morning, ")]

    func run() {
        window.title = "Smudge self-test"; window.contentView = field; window.center(); window.level = .floating
        window.makeKeyAndOrderFront(nil); window.makeFirstResponder(field)
        NSApp.activate(ignoringOtherApps: true)
        Thread.detachNewThread { [self] in
            Thread.sleep(forTimeInterval: 1)
            var failures = 0
            for c in cases {
                let mine = DispatchQueue.main.sync { () -> Bool in
                    field.string = ""; press(kVK_Escape, "\u{1b}")
                    return NSApp.isActive && window.isKeyWindow
                }
                guard mine else { print("STOPPED: another window took focus"); exit(3) }
                Thread.sleep(forTimeInterval: 0.1)
                for k in c.keys {
                    guard DispatchQueue.main.sync(execute: { NSApp.isActive && window.isKeyWindow }) else { print("STOPPED: lost focus"); exit(3) }
                    switch k {
                    case "⌫": press(kVK_Delete, "\u{8}")
                    case "⌘": press(kVK_ANSI_Z, "z", .maskCommand)
                    case " ": press(kVK_Space, " ")
                    default: press(kVK_ANSI_A, String(k))
                    }
                    Thread.sleep(forTimeInterval: 0.02)
                }
                Thread.sleep(forTimeInterval: 0.3)
                let got = DispatchQueue.main.sync { field.string }
                if got != c.want { failures += 1 }
                print(got == c.want ? "PASS" : "FAIL", "typed [\(c.keys)] got [\(got)]")
            }
            exit(failures == 0 ? 0 : 1)
        }
    }

    private func press(_ code: Int, _ text: String, _ flags: CGEventFlags = []) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)!
            let u = Array(text.utf16); e.flags = flags
            e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
            e.post(tap: .cghidEventTap)
        }
    }
}
