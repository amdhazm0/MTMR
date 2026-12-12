//
//  KeyPress.swift
//  MTMR
//
//  Created by Anton Palgunov on 17/03/2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.
//

import Foundation

protocol KeyPress {
    var keyCode: CGKeyCode { get }
    func send()
}

struct GenericKeyPress: KeyPress {
    var keyCode: CGKeyCode
}

struct GenericKeyCombo {
    var keyCode: CGKeyCode
    var modifiers: [String]

    func send() {
        let source = CGEventSource(stateID: .hidSystemState)
        let flags = modifiers.reduce(CGEventFlags()) { result, modifier in
            switch modifier.lowercased() {
            case "command": return result.union(.maskCommand)
            case "option", "alternate": return result.union(.maskAlternate)
            case "control": return result.union(.maskControl)
            case "shift": return result.union(.maskShift)
            default: return result
            }
        }
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        keyDown?.flags = flags
        keyUp?.flags = flags
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }
}

extension KeyPress {
    func send() {
        let src = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true)
        let keyUp = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false)

        let loc: CGEventTapLocation = .cghidEventTap
        keyDown?.post(tap: loc)
        keyUp?.post(tap: loc)
    }
}

func HIDPostAuxKey(_ key: Int32) {
    let key = UInt8(key)
    MediaKeys.hidPostAuxKey(key)
}

/// Types text into the focused app as keyboard events carrying the characters themselves, so the
/// result does not depend on the active keyboard layout (an Arabic layout still types "git status").
struct TextTyper {
    let text: String
    let pressReturn: Bool

    func send() {
        let source = CGEventSource(stateID: .hidSystemState)
        let units = Array(text.utf16)
        // Apps read at most 20 UTF-16 units from one event.
        var start = 0
        while start < units.count {
            var end = min(start + 20, units.count)
            // Do not split a surrogate pair.
            if end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }
            var chunk = Array(units[start ..< end])
            for keyDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: keyDown)
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: &chunk)
                event?.post(tap: .cghidEventTap)
            }
            start = end
        }
        if pressReturn {
            GenericKeyPress(keyCode: 36).send()
        }
    }
}
