import AppKit
import Carbon.HIToolbox
import SmudgeCore
import os

/// Sits in the keyboard event stream and puts fixes in just ahead of the space that ends a word.
final class KeyTap {
    let session: TypingSession
    let rules: AppRules
    private var isPaused = false
    var paused: Bool { get { sync { isPaused } } set { sync { isPaused = newValue } } }
    /// Called on the main thread with what was typed, what it became, and whether it was actually put in.
    var onFix: (String, String, Bool) -> Void = { _, _, _ in }

    /// Marks the timing probes sent by `Smudge --ping`; they are swallowed here.
    static let probe: Int64 = 0x534D5544
    private let log = Logger(subsystem: "me.turntbloke.smudge", category: "timing")
    private let lock = NSLock()
    private var tap: CFMachPort?
    private let source = CGEventSource(stateID: .privateState)

    init(session: TypingSession, rules: AppRules) {
        self.session = session; self.rules = rules
        session.confirmStart = { [rules] in rules.wordStandsAlone($0) }
    }

    /// Keys are handled on their own thread; anything else that touches the session goes through here.
    func sync<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start() -> Bool {
        if tap != nil { return true }
        let mask = [CGEventType.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: { proxy, type, event, me in
            let this = Unmanaged<KeyTap>.fromOpaque(me!).takeUnretainedValue()
            return this.timed(proxy, type, event) ? Unmanaged.passUnretained(event) : nil
        }, userInfo: me) else { return false }
        tap = port
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            CFRunLoopRun()
        }
        thread.name = "smudge.keys"; thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    /// Notes only how long slow keys took, never which key.
    private func timed(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Bool {
        let arrived = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let isProbe = event.getIntegerValueField(.eventSourceUserData) == Self.probe
        let pass = isProbe ? false : sync { handle(proxy, type, event) }
        let took = Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - arrived) / 1e6
        if isProbe {
            let wait = Double(Int64(arrived) - Int64(event.timestamp)) / 1e6
            log.notice("probe waited \(wait, format: .fixed(precision: 2), privacy: .public) ms")
        } else if took > 10 {
            log.notice("slow key: \(took, format: .fixed(precision: 1), privacy: .public) ms")
        }
        return pass
    }

    private var memory = PromptMemory()
    private var tookBack = false
    private func moved() { session.reset(startIsClean: false); rules.cursorMoved(); memory.cursorMoved() }
    /// The user switched apps. Call inside `sync`.
    func appChanged() { moved() }

    /// Returns false to swallow the event.
    private func handle(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            moved()
            return true
        }
        guard type == .keyDown else { moved(); return true }
        guard !isPaused, rules.mode != .off, !IsSecureEventInputEnabled() else { moved(); return true }

        rules.refresh()
        let flags = event.flags
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        // Command-Z right after a fix takes it back. Any other time it belongs to the app.
        if code == kVK_ANSI_Z, flags.contains(.maskCommand), flags.isDisjoint(with: [.maskShift, .maskControl, .maskAlternate]) {
            if let edit = session.takeBack() {
                log.notice("taken back: delete \(edit.delete), add \(edit.insert.count)")
                tookBack = true; send(edit, proxy)
                return false
            }
            if tookBack, event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return false }      // still holding it
        }
        tookBack = false
        if flags.contains(.maskCommand) || flags.contains(.maskControl) { moved(); return true }

        switch code {
        case kVK_Delete:
            if flags.contains(.maskAlternate) { session.deleteWord(); return true }
            if session.canTakeBack { log.notice("backspace right after a fix") }
            session.backspace()
            return true
        case kVK_Space where flags.contains(.maskShift):     // shift-space: keep this word as typed
            _ = session.boundary(" ", keep: true)
            event.flags = flags.subtracting(.maskShift)
            return true
        case kVK_Space where !flags.contains(.maskAlternate): return finish(" ", proxy)
        case kVK_Return, kVK_ANSI_KeypadEnter: 
            defer { memory.newLine(staysInBox: flags.contains(.maskShift) || flags.contains(.maskAlternate), seen: rules.claudePrompt) }
            return finish("\n", proxy)
        case kVK_Tab, kVK_Escape, kVK_ForwardDelete, kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown,
             kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow:
            moved(); return true
        default: break
        }
        var length = 0
        var units = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &units)
        let text = String(utf16CodeUnits: units, count: length)
        if text.isEmpty || text.unicodeScalars.contains(where: { $0.value < 32 || (0xF700...0xF8FF).contains($0.value) }) {
            moved()
        } else {
            let now = Double(event.timestamp) / 1e9
            for c in text { session.key(c, at: now) }
        }
        return true
    }

    private func finish(_ space: Character, _ proxy: CGEventTapProxy) -> Bool {
        let inClaude = rules.mode == .claudeOnly
        session.commandPrefixes = AppRules.terminals.contains(rules.bundle) ? ["/", "!"] : []
        // The browser's own completion moves the cursor in the address bar, so a fix there lands in the wrong place too.
        // Where nothing is fixed, nothing is learned either: what is typed in a shell can be a password.
        let edit = session.boundary(space, keep: rules.maybeAddressBar, learns: !inClaude || memory.allows(seen: rules.claudePrompt))
        if space.isNewline, rules.isBrowser { rules.cursorMoved() }      // return may have opened a page
        if let note = session.note { log.notice("\(note, privacy: .public)") }
        guard let edit else { return true }
        if inClaude {
            guard memory.allows(seen: rules.claudePrompt) else {
                log.notice("held back, screen: \(self.rules.shape, privacy: .public)")
                report(landed: false)
                session.reset(startIsClean: space.isNewline)
                return true
            }
        }
        send(edit, proxy)
        report(landed: true)
        return true
    }

    private func report(landed: Bool) {
        guard let fix = session.lastFix else { return }
        DispatchQueue.main.async { [onFix] in onFix(fix.typed, fix.fixed, landed) }
    }

    /// Posting through the proxy places these ahead of the current key and behind everything already typed.
    private func send(_ edit: Edit, _ proxy: CGEventTapProxy) {
        for _ in 0..<edit.delete { press(kVK_Delete, nil, proxy) }
        // A fast typist is often still on the last letter when space goes down. macOS can take a second press of a key that is down
        // for the accent menu and drop it, so let go of it first.
        var held = Set(edit.insert.compactMap { Self.keyCode[Character($0.lowercased())] }.filter { CGEventSource.keyState(.hidSystemState, key: CGKeyCode($0)) })
        if !held.isEmpty { log.notice("fix needs a key that is still down: \(held.count)") }
        for c in edit.insert {
            let code = Self.keyCode[Character(c.lowercased())] ?? 0
            if held.remove(code) != nil { press(code, String(c), proxy, [false]) }
            press(code, String(c), proxy)
        }
    }

    private func press(_ code: Int, _ text: String?, _ proxy: CGEventTapProxy, _ steps: [Bool] = [true, false]) {
        for down in steps {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down) else { continue }
            e.flags = text.map { $0 != $0.lowercased() } == true ? .maskShift : []
            if let text { let u = Array(text.utf16); e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
            e.tapPostEvent(proxy)
        }
    }

    private static let keyCode: [Character: Int] = ["a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D,
        "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K,
        "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R,
        "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y,
        "z": kVK_ANSI_Z, "'": kVK_ANSI_Quote, " ": kVK_Space, ".": kVK_ANSI_Period, ",": kVK_ANSI_Comma]
}
