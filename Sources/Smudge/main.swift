import AppKit

if CommandLine.arguments.contains("--check-terminal") {     // is a Claude Code prompt visible in the open terminal?
    for t in NSWorkspace.shared.runningApplications where AppRules.terminals.contains(t.bundleIdentifier ?? "") {
        let rules = AppRules(); rules.appChanged(to: t)
        let start = Date(), prompt = rules.readNow()
        print(t.localizedName ?? "?", prompt == nil ? "no Claude prompt at the cursor" : "Claude prompt found, \(prompt!.count) characters typed",
              String(format: "%.1f ms", Date().timeIntervalSince(start) * 1000))
    }
    exit(0)
}

if CommandLine.arguments.contains("--check-browser") {      // where does each open browser say the cursor is?
    for b in NSWorkspace.shared.runningApplications where b.activationPolicy == .regular {
        let rules = AppRules(); rules.appChanged(to: b)
        guard rules.isBrowser else { continue }
        rules.refresh(); Thread.sleep(forTimeInterval: 0.3)
        print(b.localizedName ?? "?", rules.maybeAddressBar ? "address bar or unknown: left alone" : "in a page: fixes on")
    }
    exit(0)
}

if CommandLine.arguments.contains("--ping") {     // time how long keys wait for the running Smudge
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: "me.turntbloke.smudge")
        .filter { $0.processIdentifier != getpid() }
    guard !others.isEmpty else { print("Smudge isn't running"); exit(1) }
    for i in 0..<30 {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: 0x5A, keyDown: true)!      // F20, swallowed by Smudge
        e.setIntegerValueField(.eventSourceUserData, value: KeyTap.probe)
        e.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        e.post(tap: .cghidEventTap)
        usleep(i % 10 == 9 ? 3_000_000 : 60_000)
    }
    print("sent 30 probes; see: log show --last 1m --predicate 'subsystem == \"me.turntbloke.smudge\"'")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
