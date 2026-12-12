//
//  TypingFocusWatcher.swift
//  MTMR
//
//  "Native Touch Bar while typing": while the focused element of the front app is a text input
//  (text field, text view, search field, editable web content), MTMR steps aside so the app's own
//  Touch Bar shows (typing suggestions, emoji, formatting). MTMR comes back when focus leaves it.
//
//  Uses one Accessibility observer on the front app (kAXFocusedUIElementChangedNotification);
//  nothing is polled. Apps listed in `AppSettings.typingKeepAppIds` (editors, terminals, where you
//  type all the time and want MTMR's bar) are skipped.
//

import Cocoa
import ApplicationServices
import os

final class TypingFocusWatcher {
    static let shared = TypingFocusWatcher()
    /// `log stream --debug --predicate 'subsystem == "Toxblh.MTMR"'`
    private let log = Logger(subsystem: "Toxblh.MTMR", category: "typing")

    /// True while MTMR should stay out of the way.
    private(set) var isTyping = false

    private var observer: AXObserver?
    private var appElement: AXUIElement?
    /// A Chromium browser we asked to expose its web content; asked to stop again when it leaves the front.
    private var enhancedBrowser: AXUIElement?

    /// Chromium browsers expose page content (WhatsApp Web, Gmail…) only to assistive apps that set
    /// AXEnhancedUserInterface; Electron apps take AXManualAccessibility instead.
    private static let chromiumBrowsers: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary", "org.chromium.Chromium",
        "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser", "com.operasoftware.Opera",
        "com.vivaldi.Vivaldi",
    ]
    private var restoreWork: DispatchWorkItem?

    private init() {
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(frontAppChanged),
                                                          name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    /// Call after the setting or the keep-list changes.
    func refresh() {
        attach(to: NSWorkspace.shared.frontmostApplication)
    }

    @objc private func frontAppChanged(_: Notification) {
        attach(to: NSWorkspace.shared.frontmostApplication)
    }

    private func detach() {
        if let observer = observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        appElement = nil
        if let browser = enhancedBrowser {
            // Keeping it on would make Chrome maintain its accessibility tree all the time.
            AXUIElementSetAttributeValue(browser, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse)
            enhancedBrowser = nil
        }
    }

    private func attach(to app: NSRunningApplication?) {
        detach()
        log.debug("attach \(app?.bundleIdentifier ?? "-", privacy: .public) enabled=\(AppSettings.nativeBarWhileTyping) trusted=\(AXIsProcessTrusted())")
        guard AppSettings.nativeBarWhileTyping, AXIsProcessTrusted(),
              let app = app, app.processIdentifier != getpid(),
              !AppSettings.typingKeepAppIds.contains(app.bundleIdentifier ?? "")
        else {
            setTyping(false, immediately: true)
            return
        }
        let pid = app.processIdentifier
        let element = AXUIElementCreateApplication(pid)
        // Chromium and Electron apps (Slack, Chrome) build their accessibility tree only when asked.
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        if Self.chromiumBrowsers.contains(app.bundleIdentifier ?? "") {
            AXUIElementSetAttributeValue(element, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            enhancedBrowser = element
        }

        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon = refcon else { return }
            Unmanaged<TypingFocusWatcher>.fromOpaque(refcon).takeUnretainedValue().evaluate()
        }
        let status = AXObserverCreate(pid, callback, &created)
        guard status == .success, let newObserver = created else {
            log.debug("AXObserverCreate failed: \(status.rawValue)")
            setTyping(false, immediately: true)
            return
        }
        let added = AXObserverAddNotification(newObserver, element, kAXFocusedUIElementChangedNotification as CFString,
                                              Unmanaged.passUnretained(self).toOpaque())
        log.debug("observe focus: \(added.rawValue)")
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(newObserver), .defaultMode)
        observer = newObserver
        appElement = element
        evaluate(immediately: true)
    }

    private func evaluate(immediately: Bool = false) {
        guard let appElement = appElement else { return }
        var focused: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focused)
        let typing = result == .success && focused.map { Self.isTextInput($0 as! AXUIElement) } == true
        log.debug("focus changed: result=\(result.rawValue) role=\(focused.flatMap { Self.role(of: $0 as! AXUIElement) } ?? "-", privacy: .public) typing=\(typing)")
        setTyping(typing, immediately: immediately)
    }

    /// Going into typing mode is immediate; leaving waits a moment, so moving between two fields
    /// (or a focus that bounces through the window) does not flash MTMR's bar.
    private func setTyping(_ typing: Bool, immediately: Bool) {
        restoreWork?.cancel()
        restoreWork = nil
        if typing || immediately {
            apply(typing)
        } else {
            let work = DispatchWorkItem { [weak self] in self?.apply(false) }
            restoreWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
        }
    }

    private func apply(_ typing: Bool) {
        guard typing != isTyping else { return }
        isTyping = typing
        TouchBarController.shared.updateActiveApp()
    }

    private static let textRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"]

    private static func role(of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .success ? value as? String : nil
    }

    static func isTextInput(_ element: AXUIElement) -> Bool {
        // Web and Electron content: an editable element or something inside one.
        var editableAncestor: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXEditableAncestor" as CFString, &editableAncestor) == .success,
           editableAncestor != nil {
            return true
        }
        var roleValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleValue) == .success,
              let role = roleValue as? String, textRoles.contains(role) else { return false }
        // Read-only text (a log view, a message being read) is not typing.
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success && settable.boolValue
    }
}
