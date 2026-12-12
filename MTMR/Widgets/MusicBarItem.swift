//
//  MusicBarItem.swift
//  MTMR
//
//  Created by Daniel Apatin on 05.05.2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.
//

import Cocoa
import ScriptingBridge

class MusicBarItem: CustomButtonTouchBarItem {
    private enum Player: String {
        case Music = "com.apple.Music"
        case iTunes = "com.apple.iTunes"
        case Spotify = "com.spotify.client"
        case VOX = "com.coppertino.Vox"
        case Chrome = "com.google.Chrome"
        case Safari = "com.apple.Safari"
    }
    
    private let playerBundleIdentifiers = [
        Player.Music,
        Player.iTunes,
        Player.Spotify,
        Player.VOX,
        Player.Chrome,
        Player.Safari,
    ]
    
    private let interval: TimeInterval
    private let disableMarquee: Bool
    private var songTitle: String?
    private var timer: Timer?
    private let iconSize = NSSize(width: 21, height: 21)
    /// Shown in place of the title while nothing plays (`"pet": "cat"`).
    private let petView: (NSView & TouchBarPetScene)?
    private lazy var petMinWidth: NSLayoutConstraint = {
        let constraint = view.widthAnchor.constraint(greaterThanOrEqualToConstant: 120)
        constraint.priority = .defaultHigh
        return constraint
    }()

    init(identifier: NSTouchBarItem.Identifier, interval: TimeInterval, disableMarquee: Bool, pet: PetKind? = nil, petHouse: Bool = false) {
        self.interval = interval
        self.disableMarquee = disableMarquee
        petView = pet.map { kind -> NSView & TouchBarPetScene in petHouse ? TouchBarPetHouseView(kind: kind) : TouchBarPetView(kind: kind) }

        super.init(identifier: identifier, title: "⏳")
        showLoadingPlaceholder()
        isBordered = false
        
        actions = [
            ItemAction(trigger: .singleTap) { [weak self] in
                guard let self = self else { return }
                if self.isPetShown { self.petView?.react() } else { self.playPause() }
            },
            ItemAction(trigger: .doubleTap) { [weak self] in
                guard let self = self else { return }
                if self.isPetShown { self.petView?.react() } else { self.previousTrack() }
            },
            ItemAction(trigger: .longTap) { [weak self] in
                guard let self = self else { return }
                if self.isPetShown { self.petView?.react() } else { self.nextTrack() }
            }
        ]
        if petView != nil {
            petView?.isHidden = true
            installPetView()
            finishViewConfiguration = { [weak self] in self?.installPetView() }
        }

        observePlayerNotifications()
        refreshAndSchedule()
    }

    @objc func marquee() {
        let str = title
        if str.count > 10 {
            let indexFirst = str.index(str.startIndex, offsetBy: 0)
            let indexSecond = str.index(str.startIndex, offsetBy: 1)
            title = String(str.suffix(from: indexSecond)) + String(str[indexFirst])
        }
    }

    deinit {
        timer?.invalidate()
        DistributedNotificationCenter.default().removeObserver(self)
    }

    private var isPetShown: Bool { petView.map { !$0.isHidden } ?? false }

    private func installPetView() {
        guard let petView = petView, petView.superview !== view else { return }
        petView.removeFromSuperview()
        petView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(petView)
        NSLayoutConstraint.activate([
            petView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            petView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            petView.topAnchor.constraint(equalTo: view.topAnchor),
            petView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func setPetShown(_ shown: Bool) {
        guard let petView = petView, petView.isHidden == shown else { return }
        petMinWidth.isActive = shown
        petView.isHidden = !shown
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc func playPause() {
        for ident in playerBundleIdentifiers {
            if let musicPlayer = SBApplication(bundleIdentifier: ident.rawValue) {
                if musicPlayer.isRunning {
                    if ident == .Spotify {
                        let mp = (musicPlayer as SpotifyApplication)
                        mp.playpause!()
                        return
                    } else if ident == .iTunes {
                        let mp = (musicPlayer as iTunesApplication)
                        mp.playpause!()
                        return
                    } else if ident == .Music {
                        let mp = (musicPlayer as MusicApplication)
                        mp.playpause!()
                        return
                    } else if ident == .VOX {
                        let mp = (musicPlayer as VoxApplication)
                        mp.playpause!()
                        return
                    } else if ident == .Safari {
                        // You must enable the 'Allow JavaScript from Apple Events' option in Safari's Develop menu to use 'do JavaScript'.
                        let safariApplication = musicPlayer as SafariApplication
                        let safariWindows = safariApplication.windows?().compactMap({ $0 as? SafariWindow })
                        for window in safariWindows! {
                            for tab in window.tabs!() {
                                let tab = tab as! SafariTab
                                if (tab.URL?.starts(with: "https://music.yandex.ru"))! {
                                    _ = safariApplication.doJavaScript!("document.getElementsByClassName('player-controls__btn_play')[0].click()", in: tab)
                                    return
                                } else if (tab.URL?.starts(with: "https://vk.com/audios"))! || (tab.URL?.starts(with: "https://vk.com/music"))! {
                                    _ = safariApplication.doJavaScript!("document.getElementsByClassName('audio_page_player_play')[0].click()", in: tab)
                                    return
                                } else if (tab.URL?.starts(with: "https://www.youtube.com/watch"))! {
                                    _ = safariApplication.doJavaScript!("document.getElementById('movie_player').click()", in: tab)
                                    return
                                }
                            }
                        }
                    }
                    //                    else if (ident == .Chrome) {
                    //                        let chromeApplication = musicPlayer as GoogleChromeApplication
                    //                        let chromeWindows = chromeApplication.windows?().compactMap({ $0 as? GoogleChromeWindow })
                    //                        for window in chromeWindows! {
                    //                            for tab in window.tabs!() {
                    //                                let tab = tab as! GoogleChromeTab
                    //                                if (tab.URL?.starts(with: "https://music.yandex.ru"))! {
                    //                                    chromeApplication.executeJavaScript!(javascript: "document.getElementsByClassName('player-controls__btn_play')[0].click()")
                    //                                    break
                    //                                } else if ((tab.URL?.starts(with: "https://vk.com/audios"))! || (tab.URL?.starts(with: "https://vk.com/music"))!) {
                    //                                    chromeApplication.executeJavaScript!(javascript: "document.getElementsByClassName('audio_page_player_ctrl')[0].click()")
                    //                                    break
                    //                                } else if (tab.URL?.starts(with: "https://www.youtube.com/watch"))! {
                    //                                    chromeApplication.executeJavaScript!(javascript: "alert(document.title)") // , id: tab
                    //                                    break // document.getElementById('movie_player').click()
                    //                                }
                    //                            }
                    //                        }
                    //                    }
                    break
                }
            }
        }
    }

    @objc func nextTrack() {
        for ident in playerBundleIdentifiers {
            if let musicPlayer = SBApplication(bundleIdentifier: ident.rawValue) {
                if musicPlayer.isRunning {
                    if ident == .Spotify {
                        let mp = (musicPlayer as SpotifyApplication)
                        mp.nextTrack!()
                        updatePlayer()
                        return
                    } else if ident == .iTunes {
                        let mp = (musicPlayer as iTunesApplication)
                        mp.nextTrack!()
                        updatePlayer()
                        return
                    } else if ident == .Music {
                        let mp = (musicPlayer as MusicApplication)
                        mp.nextTrack!()
                        updatePlayer()
                        return
                    } else if ident == .VOX {
                        let mp = (musicPlayer as VoxApplication)
                        mp.next!()
                        updatePlayer()
                        return
                    } else if ident == .Safari {
                        // You must enable the 'Allow JavaScript from Apple Events' option in Safari's Develop menu to use 'do JavaScript'.
                        let safariApplication = musicPlayer as SafariApplication
                        let safariWindows = safariApplication.windows?().compactMap({ $0 as? SafariWindow })
                        for window in safariWindows! {
                            for tab in window.tabs!() {
                                let tab = tab as! SafariTab
                                if (tab.URL?.starts(with: "https://music.yandex.ru"))! {
                                    _ = safariApplication.doJavaScript!("document.getElementsByClassName('player-controls__btn_next')[0].click()", in: tab)
                                    updatePlayer()
                                    return
                                } else if (tab.URL?.starts(with: "https://vk.com/audios"))! || (tab.URL?.starts(with: "https://vk.com/music"))! {
                                    _ = safariApplication.doJavaScript!("document.getElementsByClassName('audio_page_player_next')[0].click()", in: tab)
                                    updatePlayer()
                                    return
                                } else if (tab.URL?.starts(with: "https://www.youtube.com/watch"))! {
                                    _ = safariApplication.doJavaScript!("document.getElementsByClassName('ytp-next-button')[0].click()", in: tab)
                                    updatePlayer()
                                    return
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    @objc func previousTrack() {
        for ident in playerBundleIdentifiers {
            if let musicPlayer = SBApplication(bundleIdentifier: ident.rawValue) {
                if musicPlayer.isRunning {
                    if ident == .Spotify {
                        let mp = (musicPlayer as SpotifyApplication)
                        mp.previousTrack!()
                        updatePlayer()
                        return
                    } else if ident == .iTunes {
                        let mp = (musicPlayer as iTunesApplication)
                        mp.previousTrack!()
                        updatePlayer()
                        return
                    } else if ident == .Music {
                        let mp = (musicPlayer as MusicApplication)
                        mp.previousTrack!()
                        updatePlayer()
                        return
                    }
                }
            }
        }
    }

    /// AppleEvents to the players block until the player answers, so they run here, not on the main thread.
    private static let pollQueue = DispatchQueue(label: "mtmr.music.poll", qos: .utility)
    private var isPolling = false

    func refreshAndSchedule() {
        updatePlayer()
        DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
            self?.refreshAndSchedule()
        }
    }

    /// Music and Spotify announce track changes; refresh right away instead of waiting for the next poll.
    private func observePlayerNotifications() {
        for name in ["com.apple.Music.playerInfo", "com.apple.iTunes.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(playerNotification),
                                                                name: NSNotification.Name(name), object: nil)
        }
    }

    @objc private func playerNotification(_: Notification) {
        updatePlayer()
    }

    func updatePlayer() {
        guard !isPolling else { return }
        isPolling = true
        let players = playerBundleIdentifiers
        Self.pollQueue.async { [weak self] in
            let found = Self.nowPlaying(players)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isPolling = false
                self.apply(title: found?.title, player: found?.player)
            }
        }
    }

    /// The first running player with something to show. Only running apps get an AppleEvent, and each
    /// browser window costs two events (all tab URLs, all tab titles) however many tabs it has.
    private static func nowPlaying(_ players: [Player]) -> (title: String, player: Player)? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        for ident in players where running.contains(ident.rawValue) {
            guard let app = SBApplication(bundleIdentifier: ident.rawValue) else { continue }
            var title = ""
            switch ident {
            case .Spotify: title = (app as SpotifyApplication).title
            case .iTunes: title = (app as iTunesApplication).title
            case .Music: title = (app as MusicApplication).title
            case .VOX: title = (app as VoxApplication).title
            case .Safari:
                let windows = (app as SafariApplication).windows?().compactMap { $0 as? SafariWindow } ?? []
                title = browserTitle(windows.compactMap { $0.tabs?() }, titleKey: "name")
            case .Chrome:
                let windows = (app as GoogleChromeApplication).windows?().compactMap { $0 as? GoogleChromeWindow } ?? []
                title = browserTitle(windows.compactMap { $0.tabs?() }, titleKey: "title")
            }
            if !title.isEmpty { return (title, ident) }
        }
        return nil
    }

    private static func browserTitle(_ tabLists: [SBElementArray], titleKey: String) -> String {
        for tabs in tabLists {
            guard let urls = tabs.value(forKey: "URL") as? [String], let index = urls.firstIndex(where: isMediaURL),
                  let titles = tabs.value(forKey: titleKey) as? [String], titles.indices.contains(index) else { continue }
            let title = titles[index]
            if urls[index].hasPrefix("https://music.yandex.ru"), title.hasSuffix("на Яндекс.Музыке") { continue }
            return title
        }
        return ""
    }

    private static func isMediaURL(_ url: String) -> Bool {
        url.hasPrefix("https://music.yandex.ru") || url.hasPrefix("https://vk.com/audios") || url.hasPrefix("https://vk.com/music")
            || url.hasPrefix("https://www.youtube.com/watch")
    }

    private func apply(title newTitle: String?, player: Player?) {
        let title = newTitle ?? ""
        setPetShown(title.isEmpty)
        // nil until the first poll, so "nothing playing" at launch still clears the loading placeholder.
        if let current = songTitle, current == title { return }
        songTitle = title
        timer?.invalidate()
        timer = nil
        if title.isEmpty {
            self.title = ""
            image = nil
        } else {
            if disableMarquee {
                self.title = " " + title
            } else {
                self.title = " " + title + "     "
                timer = Timer.widgetTimer(every: 0.25) { [weak self] in self?.marquee() }
            }
            if let player = player, let appPath = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue)?.path {
                let icon = NSWorkspace.shared.icon(forFile: appPath)
                icon.size = iconSize
                image = icon
            }
        }
    }
}

@objc protocol SpotifyApplication {
    @objc optional var currentTrack: SpotifyTrack { get }
    @objc optional func nextTrack()
    @objc optional func previousTrack()
    @objc optional func playpause()
}

extension SBApplication: SpotifyApplication {}

@objc protocol SpotifyTrack {
    @objc optional var artist: String { get }
    @objc optional var name: String { get }
}

extension SBObject: SpotifyTrack {}

extension SpotifyApplication {
    var title: String {
        guard let t = currentTrack else { return "" }
        return (t.artist ?? "") + " — " + (t.name ?? "")
    }
}

@objc protocol iTunesApplication {
    @objc optional var currentTrack: iTunesTrack { get }
    @objc optional func playpause()
    @objc optional func nextTrack()
    @objc optional func previousTrack()
}

extension SBApplication: iTunesApplication {}

@objc protocol iTunesTrack {
    @objc optional var artist: String { get }
    @objc optional var name: String { get }
}

extension SBObject: iTunesTrack {}

extension iTunesApplication {
    var title: String {
        guard let t = currentTrack else { return "" }
        return (t.artist ?? "") + " — " + (t.name ?? "")
    }
}

@objc protocol MusicApplication {
    @objc optional var currentTrack: MusicTrack { get }
    @objc optional func playpause()
    @objc optional func nextTrack()
    @objc optional func previousTrack()
}

extension SBApplication: MusicApplication {}

@objc protocol MusicTrack {
    @objc optional var artist: String { get }
    @objc optional var name: String { get }
}

extension SBObject: MusicTrack {}

extension MusicApplication {
    var title: String {
        guard let t = currentTrack else { return "" }
        return (t.artist ?? "") + " — " + (t.name ?? "")
    }
}

@objc protocol VoxApplication {
    @objc optional func playpause()
    @objc optional func next()
    @objc optional func previous()
    @objc optional var track: String { get }
    @objc optional var artist: String { get }
}

extension SBApplication: VoxApplication {}

extension VoxApplication {
    var title: String {
        return (artist ?? "") + " — " + (track ?? "")
    }
}

@objc public protocol SBObjectProtocol: NSObjectProtocol {
    func get() -> Any!
}

@objc public protocol SBApplicationProtocol: SBObjectProtocol {
    func activate()
    var delegate: SBApplicationDelegate! { get set }
}

@objc public protocol SafariApplication: SBApplicationProtocol {
    @objc optional func windows() -> SBElementArray
    @objc optional func doJavaScript(_ x: String!, in in_: Any!) -> Any // Applies a string of JavaScript code to a document.
}

extension SBApplication: SafariApplication {}

@objc public protocol SafariWindow: SBObjectProtocol {
    @objc optional var name: String { get } // The title of the window.
    @objc optional func tabs() -> SBElementArray
    //    @objc optional var document: SafariDocument { get } // The document whose contents are displayed in the window.
    //    @objc optional func setCurrentTab(_ currentTab: SafariTab!) // The current tab.
}

extension SBObject: SafariWindow {}

// @objc public protocol SafariDocument: SBObjectProtocol {
//    @objc optional var name: String { get } // Its name.
//    @objc optional var URL: String { get } // The current URL of the document.
// }
// extension SBObject: SafariDocument {}

@objc public protocol SafariTab: SBObjectProtocol {
    @objc optional var URL: String { get } // The current URL of the tab.
    @objc optional var name: String { get } // The name of the tab.
}

extension SBObject: SafariTab {}

@objc public protocol GoogleChromeApplication: SBApplicationProtocol {
    @objc optional func windows() -> SBElementArray
    @objc optional func executeJavaScript(javascript: String!) -> Any // Applies a string of JavaScript code to a document. //, id: Any!
}

extension SBApplication: GoogleChromeApplication {}

@objc public protocol GoogleChromeWindow: SBObjectProtocol {
    @objc optional var name: String { get } // The title of the window.
    @objc optional func tabs() -> SBElementArray
}

extension SBObject: GoogleChromeWindow {}

@objc public protocol GoogleChromeTab: SBObjectProtocol {
    @objc optional var URL: String { get } // The current URL of the tab.
    @objc optional var title: String { get } // The name of the tab.
}

extension SBObject: GoogleChromeTab {}
