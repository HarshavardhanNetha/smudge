import AppKit
import ApplicationServices
import SmudgeCore

/// Which apps to work in, and the few questions we ask the focused app.
final class AppRules {
    enum Mode: Equatable { case on, off, claudeOnly }

    static let terminals: Set<String> = ["com.googlecode.iterm2", "com.apple.Terminal", "com.mitchellh.ghostty",
        "dev.warp.Warp-Stable", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm"]
    private static let offByDefault = ["com.apple.dt.Xcode", "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92",
        "dev.zed.Zed", "com.jetbrains.", "com.sublimetext.", "com.google.android.studio", "com.1password.",
        "com.bitwarden.", "com.apple.Passwords", "com.apple.keychainaccess", "com.apple.ScreenSharing"]

    private let defaults = UserDefaults.standard
    private(set) var bundle = "", name = "", pid: pid_t = 0

    func appChanged(to app: NSRunningApplication?) {
        lock.withLock { shown = nil; place = nil; gate.cursorMoved(at: now); placeGate.cursorMoved(at: now) }
        bundle = app?.bundleIdentifier ?? ""; isBrowser = Self.opensWebLinks(bundle); name = app?.localizedName ?? "this app"; pid = app?.processIdentifier ?? 0
    }

    /// Whether the app in front is a web browser. iTerm says it opens links too, so terminals don't count.
    private(set) var isBrowser = false
    private static var known: [String: Bool] = [:]
    private static func opensWebLinks(_ bundle: String) -> Bool {
        if let answer = known[bundle] { return answer }
        let browsers = NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!)
            .compactMap { Bundle(url: $0)?.bundleIdentifier }
        let answer = !terminals.contains(bundle) && browsers.contains(bundle)
        known[bundle] = answer
        return answer
    }

    var mode: Mode {
        if let chosen = (defaults.dictionary(forKey: "apps") as? [String: Bool])?[bundle] { return chosen ? .on : .off }
        if Self.terminals.contains(bundle) { return .claudeOnly }
        return Self.offByDefault.contains(where: bundle.hasPrefix) ? .off : .on
    }

    func set(_ on: Bool) {
        var apps = defaults.dictionary(forKey: "apps") as? [String: Bool] ?? [:]
        apps[bundle] = on
        defaults.set(apps, forKey: "apps")
    }

    // What the focused app shows left of the cursor, read in the background so typing never waits for it.
    private let reader = DispatchQueue(label: "smudge.reader", qos: .userInteractive)
    private let lock = NSLock()
    private var shown: (text: String, at: Double)?
    private var gate = ReadGate()
    private var place: (inPage: Bool, at: Double)?
    private var placeGate = ReadGate()
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    /// The cursor jumped, so what we read before says nothing about the word that comes next.
    func cursorMoved() { lock.withLock { gate.cursorMoved(at: now); placeGate.cursorMoved(at: now) } }

    /// In a browser but not known to be in a page, so perhaps typing an address. Those are never changed.
    var maybeAddressBar: Bool {
        isBrowser && !lock.withLock { place.map { $0.inPage && placeGate.isCurrent(readAt: $0.at) } ?? false }
    }

    /// Call on every key. Reads at most a few times a second.
    func refresh() {
        let (pid, terminal) = (self.pid, Self.terminals.contains(bundle))
        if isBrowser, lock.withLock({ placeGate.shouldRead(at: now, every: 0.1) }) {
            reader.async { [self] in
                let asked = now
                guard let roles = focusedRoles(pid: pid) else { return }
                lock.withLock { if pid == self.pid { place = (ScreenText.isInPage(roles), asked) } }
            }
        }
        let due = lock.withLock {
            gate.shouldRead(at: now, every: terminal || !gate.isCurrent(readAt: shown?.at ?? -.infinity) ? 0.25 : 5)
        }
        guard due else { return }
        reader.async { [self] in
            let asked = now
            // Unreadable (a busy app) keeps the last answer instead of throwing it away.
            guard let text = textBeforeCursor(pid: pid, limit: terminal ? 12000 : 80) else { return }
            lock.withLock { if pid == self.pid { shown = (text, asked) } }
        }
    }

    /// What is typed so far in Claude Code's prompt box, or nil if the cursor isn't in one.
    var claudePrompt: String? { lock.withLock { shown?.text }.flatMap(ScreenText.claudePrompt) }

    var shape: String { ScreenText.shape(lock.withLock { shown?.text } ?? "nothing read") }

    /// True if nothing was attached in front of `word` when it was started.
    func wordStandsAlone(_ word: String) -> Bool {
        guard let seen = lock.withLock({ shown }), lock.withLock({ gate.isCurrent(readAt: seen.at) }) else { return false }
        let before = Self.terminals.contains(bundle) ? ScreenText.claudePrompt(seen.text) : seen.text
        return before.map { ScreenText.standsAlone(word, in: $0) } ?? false
    }

    func readNow() -> String? { textBeforeCursor(pid: pid, limit: 12000).flatMap(ScreenText.claudePrompt) }

    /// The focused element's role, then its parents' up to the window or web page.
    private func focusedRoles(pid: pid_t) -> [String]? {
        guard var at = copy(element(pid), kAXFocusedUIElementAttribute), CFGetTypeID(at) == AXUIElementGetTypeID() else { return nil }
        var roles: [String] = []
        while roles.count < 200, let role = copy(at as! AXUIElement, kAXRoleAttribute) as? String {
            roles.append(role)
            if role == "AXWebArea" || role == kAXWindowRole { return roles }
            guard let up = copy(at as! AXUIElement, kAXParentAttribute), CFGetTypeID(up) == AXUIElementGetTypeID() else { return roles }
            at = up
        }
        return nil
    }

    private func textBeforeCursor(pid: pid_t, limit: Int) -> String? {
        guard let raw = copy(element(pid), kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let field = raw as! AXUIElement
        guard let r = copy(field, kAXSelectedTextRangeAttribute), CFGetTypeID(r) == AXValueGetTypeID() else { return nil }
        var caret = CFRange()
        guard AXValueGetValue(r as! AXValue, .cfRange, &caret), caret.length == 0, caret.location >= 0 else { return nil }
        var want = CFRange(location: max(0, caret.location - limit), length: min(caret.location, limit))
        var out: CFTypeRef?
        if let ask = AXValueCreate(.cfRange, &want),
           AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString, ask, &out) == .success,
           let text = out as? String { return text }
        guard let all = copy(field, kAXValueAttribute) as? NSString, caret.location <= all.length else { return nil }
        return all.substring(with: NSRange(location: want.location, length: want.length))
    }

    private func element(_ pid: pid_t) -> AXUIElement {
        let e = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(e, 0.5)
        return e
    }

    private func copy(_ e: AXUIElement, _ attribute: String) -> CFTypeRef? {
        AXUIElementSetMessagingTimeout(e, 0.5)
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, attribute as CFString, &v) == .success ? v : nil
    }
}
