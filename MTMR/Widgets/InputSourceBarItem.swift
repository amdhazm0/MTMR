//
//  InputSourceBarItem.swift
//  MTMR
//
//  Created by Daniel Apatin on 22.04.2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.
//

import Cocoa

class InputSourceBarItem: CustomButtonTouchBarItem {
    fileprivate var notificationCenter: CFNotificationCenter
    let buttonSize = NSSize(width: 21, height: 21)
    /// Globe + short label instead of the layout's own icon.
    private let labelStyle: Bool
    /// Language code (or layout ID / name fragment) -> label, e.g. ["ar": "عربي"].
    private let labels: [String: String]
    private var shownLabel: String?

    init(identifier: NSTouchBarItem.Identifier, labelStyle: Bool = false, labels: [String: String] = [:]) {
        self.labelStyle = labelStyle
        self.labels = labels
        notificationCenter = CFNotificationCenterGetDistributedCenter()
        super.init(identifier: identifier, title: "⏳")
        showLoadingPlaceholder()

        observeIputSourceChangedNotification()
        textInputSourceDidChange()
        
        actions.append(ItemAction(trigger: .singleTap) { [weak self] in
            self?.switchInputSource()
        })
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(notificationCenter, UnsafeRawPointer(Unmanaged.passUnretained(self).toOpaque()))
    }

    @objc public func textInputSourceDidChange() {
        let currentSource = TISCopyCurrentKeyboardInputSource().takeUnretainedValue()
        if labelStyle {
            let label = Self.label(for: currentSource, labels: labels)
            guard label != shownLabel else { return }
            shownLabel = label
            if image == nil, let globe = NSImage(systemSymbolName: "globe", accessibilityDescription: nil) {
                globe.isTemplate = true
                image = globe.withSymbolConfiguration(.init(pointSize: 15, weight: .regular)) ?? globe
            }
            title = label
            return
        }

        var iconImage: NSImage?

        if let imageURL = currentSource.iconImageURL,
            let image = NSImage(contentsOf: imageURL) {
            iconImage = image
        } else if let iconRef = currentSource.iconRef {
            iconImage = AMR_NSImageFromIconRef(iconRef) // ObjC wrapper, see AMR_ANSIEscapeHelper.h
        }

        if let iconImage = iconImage {
            iconImage.size = buttonSize
            image = iconImage
            title = ""
        } else {
            title = currentSource.name
        }
    }

    /// A user label if one matches the layout's language, ID or name; else the language code, e.g. "EN".
    static func label(for source: TISInputSource, labels: [String: String]) -> String {
        let id = source.id.lowercased()
        let name = source.name.lowercased()
        // Custom layouts can list many unrelated languages, so only the first one counts.
        let language = (source.sourceLanguages.first ?? "").lowercased()
        for (key, label) in labels {
            let key = key.lowercased()
            // Short keys ("ar") match the language code only: as text they would match "keyboard".
            if language == key || language.hasPrefix(key + "-") { return label }
            if key.count > 2, id.contains(key) || name.contains(key) { return label }
        }
        let code = language.split(separator: "-").first.map(String.init) ?? ""
        return code.isEmpty ? source.name : code.uppercased()
    }

    @objc private func switchInputSource() {
        var inputSources: [TISInputSource] = []

        let currentSource = TISCopyCurrentKeyboardInputSource().takeUnretainedValue()
        let inputSourceNSArray = TISCreateInputSourceList(nil, false).takeRetainedValue() as NSArray
        let elements = inputSourceNSArray as! [TISInputSource]

        inputSources = elements.filter({
            $0.category == TISInputSource.Category.keyboardInputSource && $0.isSelectable
        })

        for item in inputSources {
            if item.id != currentSource.id {
                TISSelectInputSource(item)
                break
            }
        }
    }

    @objc public func observeIputSourceChangedNotification() {
        let callback: CFNotificationCallback = { _, observer, _, _, _ in
            let mySelf = Unmanaged<InputSourceBarItem>.fromOpaque(observer!).takeUnretainedValue()
            mySelf.textInputSourceDidChange()
        }

        CFNotificationCenterAddObserver(notificationCenter,
                                        UnsafeRawPointer(Unmanaged.passUnretained(self).toOpaque()),
                                        callback,
                                        kTISNotifySelectedKeyboardInputSourceChanged,
                                        nil,
                                        .deliverImmediately)
    }
}

extension TISInputSource {
    enum Category {
        static var keyboardInputSource: String {
            return kTISCategoryKeyboardInputSource as String
        }
    }

    private func getProperty(_ key: CFString) -> AnyObject? {
        let cfType = TISGetInputSourceProperty(self, key)
        if cfType != nil {
            return Unmanaged<AnyObject>.fromOpaque(cfType!).takeUnretainedValue()
        } else {
            return nil
        }
    }

    var id: String {
        return getProperty(kTISPropertyInputSourceID) as! String
    }

    var name: String {
        return getProperty(kTISPropertyLocalizedName) as! String
    }

    var category: String {
        return getProperty(kTISPropertyInputSourceCategory) as! String
    }

    var isSelectable: Bool {
        return getProperty(kTISPropertyInputSourceIsSelectCapable) as! Bool
    }

    var sourceLanguages: [String] {
        return getProperty(kTISPropertyInputSourceLanguages) as! [String]
    }

    var iconImageURL: URL? {
        return getProperty(kTISPropertyIconImageURL) as! URL?
    }

    var iconRef: IconRef? {
        return OpaquePointer(TISGetInputSourceProperty(self, kTISPropertyIconRef)) as IconRef?
    }
}
