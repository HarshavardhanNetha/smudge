import AppKit
import ServiceManagement
import SmudgeCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let wordsFile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Smudge/my-words.txt")
    /// How often you use each word and word pair. Optional, made outside the app, never leaves this Mac.
    private var profileFile: URL { wordsFile.deletingLastPathComponent().appendingPathComponent("my-typing.tsv") }
    private var countsFile: URL { wordsFile.deletingLastPathComponent().appendingPathComponent("my-counts.tsv") }
    private var counts: WordCounts!
    private var missesFile: URL { wordsFile.deletingLastPathComponent().appendingPathComponent("my-misses.tsv") }
    private var rulesFile: URL { wordsFile.deletingLastPathComponent().appendingPathComponent("my-rules.txt") }
    private var testing: Bool { CommandLine.arguments.contains("--self-test") }
    private var heldBack: String?
    private var awake: NSObjectProtocol?
    private let rules = AppRules()
    private var personal: PersonalWords!
    private var session: TypingSession!
    private var tap: KeyTap!
    private var item: NSStatusItem!
    private var recent: [(typed: String, fixed: String)] = []
    private var selfTest: SelfTest?

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = NSMenu(); item.menu!.delegate = self
        do {
            personal = PersonalWords(file: testing ? nil : wordsFile)
            let decoder = Decoder(lexicon: try Lexicon.bundled())
            decoder.telugu = try Telugu.bundled()
            if !testing, let mine = try? Data(contentsOf: profileFile) { decoder.personalise(mine) }
            counts = WordCounts(file: testing ? nil : countsFile)
            session = TypingSession(decoder: decoder, personal: personal, counts: counts, misses: Misses(file: testing ? nil : missesFile))
            if testing { session.rules = Rules(text: "") } else {
                loadRules()
                let file = rulesFile
                session.onLearnedFix = { typed, meant in DispatchQueue.global().async { Self.addRule("\(typed) = \(meant)", to: file) } }
            }
        } catch {
            NSAlert(error: error).runModal(); NSApp.terminate(nil); return
        }
        tap = KeyTap(session: session, rules: rules)
        tap.onFix = { [weak self] typed, fixed, landed in
            guard let self else { return }
            if !landed { heldBack = "\(typed)  →  \(fixed)"; return }
            recent.insert((typed, fixed), at: 0)
            if recent.count > 8 { recent.removeLast() }
        }
        // Without this macOS may slow a background app down between keys.
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "fixing typing")
        rules.appChanged(to: NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            tap.sync {
                self.rules.appChanged(to: app)
                self.tap.appChanged()
                self.rules.refresh()
                if !self.testing { self.personal.reload(); self.loadRules(); self.session.adoptWords(); self.counts.save() }
            }
            showState()
        }
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        waitForPermission()
    }

    func applicationWillTerminate(_ note: Notification) { tap?.sync { counts.save(now: true) }; Misses.finishWriting() }

    private static func addRule(_ line: String, to file: URL) {
        guard var text = try? String(contentsOf: file, encoding: .utf8) else { return }
        let heading = "# Learned from words you fixed by hand twice. Delete a line to forget it."
        if !text.hasSuffix("\n") { text += "\n" }
        if !text.contains(heading) { text += "\n" + heading + "\n" }
        try? (text + line + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    private func loadRules() {
        if !FileManager.default.fileExists(atPath: rulesFile.path) {
            try? FileManager.default.createDirectory(at: rulesFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Rules.standardText.write(to: rulesFile, atomically: true, encoding: .utf8)
        }
        if let text = try? String(contentsOf: rulesFile, encoding: .utf8) { session.rules = Rules(text: text) }
    }

    private func waitForPermission() {
        let ready = AXIsProcessTrusted() && tap.start()
        showState()
        if ready {
            if CommandLine.arguments.contains("--self-test") { selfTest = SelfTest(); selfTest!.run() }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.waitForPermission() }
        }
    }

    private func showState() {
        let working = tap.isRunning && !tap.paused && rules.mode != .off
        let image = NSImage(systemSymbolName: tap.isRunning ? "scribble.variable" : "exclamationmark.triangle", accessibilityDescription: "Smudge")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.appearsDisabled = !working
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, on: Bool = false) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
            i.target = self; i.state = on ? .on : .off
            menu.addItem(i); return i
        }
        if !tap.isRunning {
            _ = add("Allow Smudge in Accessibility settings…", #selector(openSettings))
            menu.addItem(.separator())
        }
        _ = add("Fix my typing", #selector(togglePause), on: !tap.paused)
        if rules.mode == .claudeOnly {
            _ = add("In \(rules.name): only in Claude Code", nil)
            _ = add("Fix everywhere in \(rules.name)", #selector(turnOnHere))
        } else {
            _ = add("Fix in \(rules.name)", #selector(toggleHere), on: rules.mode == .on)
        }
        menu.addItem(.separator())
        if !recent.isEmpty {
            _ = add("Recent fixes: click one to never change that word", nil)
            for (i, f) in recent.enumerated() { add("\(f.typed)  →  \(f.fixed)", #selector(keepWord(_:))).tag = i }
            menu.addItem(.separator())
        }
        if let heldBack {
            _ = add("Held back, couldn't see Claude's prompt:  \(heldBack)", nil)
            menu.addItem(.separator())
        }
        _ = add("My rules…", #selector(openRules))
        _ = add("My words…", #selector(openWords))
        _ = add("Open at login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Smudge", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func togglePause() { tap.paused.toggle(); tap.sync { session.reset(startIsClean: false) }; showState() }
    @objc private func toggleHere() { rules.set(rules.mode != .on); showState() }
    @objc private func turnOnHere() { rules.set(true); showState() }
    @objc private func keepWord(_ i: NSMenuItem) { tap.sync { personal.learn(recent[i.tag].typed) }; recent.remove(at: i.tag) }
    @objc private func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc private func openRules() { tap.sync { loadRules() }; NSWorkspace.shared.open(rulesFile) }
    @objc private func openWords() {
        if !FileManager.default.fileExists(atPath: wordsFile.path) {
            try? FileManager.default.createDirectory(at: wordsFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? "".write(to: wordsFile, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(wordsFile)
    }
    @objc private func toggleLogin() {
        do { SMAppService.mainApp.status == .enabled ? try SMAppService.mainApp.unregister() : try SMAppService.mainApp.register() }
        catch { NSAlert(error: error).runModal() }
    }
}
