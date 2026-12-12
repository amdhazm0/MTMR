//
//  TouchBarPet.swift
//  MTMR
//
//  A small pixel-art pet that walks back and forth in an otherwise empty widget (the music widget
//  while nothing plays). It falls asleep when the Mac has been idle for a while, wakes on input, and
//  hops when tapped.
//
//  Cost: the pet moves in pixel-art steps, 6 times a second, and only while it is on screen. A
//  smooth Core Animation walk looked nicer but made the Touch Bar server redraw at full frame rate
//  (about 7% of a core on an M1); 6 steps a second cost a fraction of that. Asleep, it updates once
//  a second (the z's), and the Mac's idle time is checked every 5 s.
//

import Cocoa
import QuartzCore

enum PetKind: String, CaseIterable {
    case cat, dog, dino

    /// Sprite rows, 16 columns each. X body, D darker body, e eye, - closed eye, p nose or tongue.
    var walkA: [String] { sprites.walkA }
    var walkB: [String] { sprites.walkB }
    var sleep: [String] { sprites.sleep }

    var body: NSColor {
        switch self {
        case .cat: return NSColor(srgbRed: 0.96, green: 0.64, blue: 0.38, alpha: 1)
        case .dog: return NSColor(srgbRed: 0.85, green: 0.70, blue: 0.55, alpha: 1)
        case .dino: return NSColor(srgbRed: 0.48, green: 0.83, blue: 0.54, alpha: 1)
        }
    }

    private var sprites: (walkA: [String], walkB: [String], sleep: [String]) {
        switch self {
        case .cat:
            let top = [
                "................",
                "..........X...X.",
                "..........XX.XX.",
                "X.........XXXXX.",
                "X.........XeXeX.",
                ".X........XXpXX.",
                ".X.XXXXXXXXXXX..",
                "..XXXXXXXXXXXX..",
                "...XXXXXXXXXXX..",
            ]
            return (top + ["...X.X.....X.X..", "...X.X.....X.X..", "................"],
                    top + ["....X.X...X.X...", "....X.X...X.X...", "................"],
                    [
                        "................", "................", "................", "................",
                        "..........X...X.",
                        "..........XX.XX.",
                        "...XXXXXXXXXXXX.",
                        "..XXXXXXXXX-X-X.",
                        ".XXXXXXXXXXXXXX.",
                        ".XXXXXXXXXXXXXX.",
                        "XXX.............",
                        "................",
                    ])
        case .dog:
            let top = [
                "................",
                "...........XXX..",
                "..X.......XXXXX.",
                "..X......XXXeXXX",
                "...X.....DXXXXXp",
                "...X.....DXXXX..",
                "...XXXXXXXXXXX..",
                "...XXXXXXXXXXX..",
                "...XXXXXXXXXXX..",
            ]
            return (top + ["...X.X.....X.X..", "...X.X.....X.X..", "................"],
                    top + ["....X.X...X.X...", "....X.X...X.X...", "................"],
                    [
                        "................", "................", "................", "................",
                        "................",
                        "..........XXX...",
                        "...XXXXXXXXXXXX.",
                        "..XXXXXXXXD-XXXp",
                        ".XXXXXXXXXXXXXX.",
                        ".XXXXXXXXXXXXXX.",
                        "................",
                        "................",
                    ])
        case .dino:
            let top = [
                "..........XXXXX.",
                ".........XXeXXXX",
                ".........XXXXXXX",
                ".........XXXX...",
                "X........XXXXX..",
                "XX......XXXXXXX.",
                ".XXX..XXXXXXX.X.",
                "..XXXXXXXXXX....",
                "...XXXXXXXXX....",
                "....XXXXXXX.....",
            ]
            return (top + ["....XX..XX......", "....X....X......"],
                    top + [".....XX.XX......", ".....X...X......"],
                    [
                        "................", "................", "................", "................",
                        "................", "................",
                        ".........XXXXX..",
                        "........XX-XXXXX",
                        "XXX....XXXXXXXXX",
                        ".XXXXXXXXXXXXX..",
                        "..XXXXXXXXXXX...",
                        "....XX....XX....",
                    ])
        }
    }
}

/// Renders sprite rows into a CGImage: each sprite pixel is `pixel` points, drawn at 2x.
enum PetSprite {
    static let columns = 16
    static let rows = 12
    static let pixel: CGFloat = 2
    static var pointSize: NSSize { NSSize(width: CGFloat(columns) * pixel, height: CGFloat(rows) * pixel) }

    static func image(_ rows: [String], body: NSColor) -> CGImage? {
        let dark = body.blended(withFraction: 0.35, of: .black) ?? body
        return render(rows, pixel: pixel, palette: [
            "X": body, "D": dark, "e": NSColor(white: 0.1, alpha: 1), "-": NSColor(white: 0.1, alpha: 1),
            "p": NSColor(srgbRed: 1, green: 0.56, blue: 0.64, alpha: 1),
        ])
    }

    /// Any sprite: one character per pixel, `.` or an unknown character is transparent.
    static func render(_ rows: [String], pixel: CGFloat, palette: [Character: NSColor]) -> CGImage? {
        let scale = max(1, Int((pixel * 2).rounded()))
        let columns = rows.map(\.count).max() ?? 0
        let rowCount = rows.count
        guard columns > 0, rowCount > 0,
              let context = CGContext(data: nil, width: columns * scale, height: rowCount * scale, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for (row, line) in rows.enumerated() {
            for (column, character) in line.enumerated() {
                guard let fill = palette[character] else { continue }
                context.setFillColor(fill.cgColor)
                // Row 0 is the top of the sprite; CoreGraphics counts from the bottom.
                context.fill(CGRect(x: column * scale, y: (rowCount - 1 - row) * scale, width: scale, height: scale))
            }
        }
        return context.makeImage()
    }

}

/// A pet view the music widget can show while nothing plays.
protocol TouchBarPetScene: NSView {
    /// Called on a tap.
    func react()
}

/// The view that hosts the pet. It fills its superview and passes touches through to it.
final class TouchBarPetView: NSView, TouchBarPetScene {
    /// Mac idle time (no keyboard, mouse or trackpad input) after which the pet sleeps.
    var sleepAfter: TimeInterval = 60
    /// Walking steps per second; each step moves `stepLength` points and swaps the legs.
    static let stepsPerSecond: Double = 6
    static let stepLength: CGFloat = 3

    private let petLayer = CALayer()
    private let zLayer = CATextLayer()
    private let walkFrames: [CGImage]
    private let sleepFrame: CGImage?
    private var stepTimer: Timer?
    private var idleTimer: Timer?
    private var isSleeping = false
    private var x: CGFloat = 0
    private var direction: CGFloat = 1
    private var step = 0
    /// Remaining hop heights, one per step.
    private var hop: [CGFloat] = []

    init(kind: PetKind) {
        walkFrames = [kind.walkA, kind.walkB].compactMap { PetSprite.image($0, body: kind.body) }
        sleepFrame = PetSprite.image(kind.sleep, body: kind.body)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true

        petLayer.bounds = CGRect(origin: .zero, size: PetSprite.pointSize)
        petLayer.anchorPoint = CGPoint(x: 0.5, y: 0)
        petLayer.contentsScale = 2
        petLayer.magnificationFilter = .nearest
        petLayer.contents = walkFrames.first
        petLayer.actions = Self.noAnimations
        layer?.addSublayer(petLayer)

        zLayer.string = "z Z"
        zLayer.fontSize = 9
        zLayer.font = NSFont.boldSystemFont(ofSize: 9)
        zLayer.foregroundColor = NSColor(white: 0.85, alpha: 1).cgColor
        zLayer.contentsScale = 2
        zLayer.bounds = CGRect(x: 0, y: 0, width: 24, height: 12)
        zLayer.anchorPoint = .zero
        zLayer.isHidden = true
        zLayer.actions = Self.noAnimations
        layer?.addSublayer(zLayer)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Every change is a jump to the next pixel-art frame: no implicit animations.
    private static let noAnimations: [String: CAAction] = [
        "position": NSNull(), "contents": NSNull(), "transform": NSNull(), "hidden": NSNull(), "opacity": NSNull(),
    ]

    override func hitTest(_: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        x = min(max(x, minX), maxX)
        draw()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateRunning()
    }

    override func viewDidHide() {
        super.viewDidHide()
        updateRunning()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateRunning()
    }

    private var minX: CGFloat { PetSprite.pointSize.width / 2 }
    private var maxX: CGFloat { max(minX, bounds.width - PetSprite.pointSize.width / 2) }

    private func updateRunning() {
        if window != nil, !isHiddenOrHasHiddenAncestor {
            if idleTimer == nil {
                idleTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.checkIdle() }
                idleTimer?.tolerance = 2
            }
            if Self.secondsSinceInput >= sleepAfter { fallAsleep() } else { startTicking() }
        } else {
            idleTimer?.invalidate()
            idleTimer = nil
            stepTimer?.invalidate()
            stepTimer = nil
        }
    }

    private func startTicking() {
        stepTimer?.invalidate()
        let interval = isSleeping ? 1 : 1 / Self.stepsPerSecond
        stepTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        stepTimer?.tolerance = interval / 5
    }

    private func tick() {
        step += 1
        if isSleeping {
            zLayer.opacity = step % 2 == 0 ? 1 : 0.35
            return
        }
        if hop.isEmpty {
            x += direction * Self.stepLength
            if x >= maxX { x = maxX; direction = -1 }
            if x <= minX { x = minX; direction = 1 }
        }
        draw()
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let lift = hop.isEmpty ? 0 : hop.removeFirst()
        petLayer.position = CGPoint(x: x, y: 2 + lift)
        petLayer.transform = direction < 0 ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity
        if isSleeping {
            petLayer.contents = sleepFrame
        } else if !walkFrames.isEmpty {
            petLayer.contents = walkFrames[step % walkFrames.count]
        }
        CATransaction.commit()
    }

    /// Hop and wake up. Called on a tap.
    func react() {
        if isSleeping { wake() }
        hop = [3, 5, 3, 0, 2, 0]
        draw()
    }

    private static var secondsSinceInput: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    private func checkIdle() {
        let idle = Self.secondsSinceInput
        if !isSleeping, idle >= sleepAfter {
            fallAsleep()
        } else if isSleeping, idle < 5 {
            wake()
        }
    }

    private func fallAsleep() {
        guard !isSleeping else { return }
        isSleeping = true
        hop = []
        draw()
        let zX = x + (direction < 0 ? -PetSprite.pointSize.width / 2 - 2 : PetSprite.pointSize.width / 2 - 6)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        zLayer.position = CGPoint(x: zX, y: 16)
        zLayer.isHidden = false
        CATransaction.commit()
        startTicking()
    }

    private func wake() {
        guard isSleeping else { return }
        isSleeping = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        zLayer.isHidden = true
        CATransaction.commit()
        draw()
        startTicking()
    }
}
