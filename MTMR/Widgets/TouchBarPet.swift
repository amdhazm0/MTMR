//
//  TouchBarPet.swift
//  MTMR
//
//  A small pixel-art pet that walks back and forth in an otherwise empty widget (the music widget
//  while nothing plays). It falls asleep when the Mac has been idle for a while, wakes on input, and
//  hops when tapped.
//
//  Cost: walking, the leg frames and the z's are Core Animation animations, played by the render
//  server. MTMR itself only checks the idle time every few seconds while the pet is shown.
//

import Cocoa
import QuartzCore

enum PetKind: String, CaseIterable {
    case cat, dog, dino

    /// Sprite rows, 16 columns each. X body, D darker body, e eye, - closed eye, p nose or tongue.
    fileprivate var walkA: [String] { sprites.walkA }
    fileprivate var walkB: [String] { sprites.walkB }
    fileprivate var sleep: [String] { sprites.sleep }

    fileprivate var body: NSColor {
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
        let scale = Int(pixel * 2)
        let width = columns * scale, height = self.rows * scale
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let dark = body.blended(withFraction: 0.35, of: .black) ?? body
        for (row, line) in rows.prefix(self.rows).enumerated() {
            for (column, character) in line.prefix(columns).enumerated() {
                let color: NSColor?
                switch character {
                case "X": color = body
                case "D": color = dark
                case "e", "-": color = NSColor(white: 0.1, alpha: 1)
                case "p": color = NSColor(srgbRed: 1, green: 0.56, blue: 0.64, alpha: 1)
                default: color = nil
                }
                guard let fill = color else { continue }
                context.setFillColor(fill.cgColor)
                // Row 0 is the top of the sprite; CoreGraphics counts from the bottom.
                context.fill(CGRect(x: column * scale, y: (self.rows - 1 - row) * scale, width: scale, height: scale))
            }
        }
        return context.makeImage()
    }
}

/// The view that hosts the pet. It fills its superview and passes touches through to it.
final class TouchBarPetView: NSView {
    /// Mac idle time (no keyboard, mouse or trackpad input) after which the pet sleeps.
    var sleepAfter: TimeInterval = 60
    private let kind: PetKind
    private let petLayer = CALayer()
    private let zLayer = CATextLayer()
    private let walkFrames: [CGImage]
    private let sleepFrame: CGImage?
    private var idleTimer: Timer?
    private var isSleeping = false
    private var walkWidth: CGFloat = 0
    /// Points per second.
    private let speed: CGFloat = 18

    init(kind: PetKind) {
        self.kind = kind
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
        layer?.addSublayer(petLayer)

        zLayer.string = "z Z"
        zLayer.fontSize = 9
        zLayer.font = NSFont.boldSystemFont(ofSize: 9)
        zLayer.foregroundColor = NSColor(white: 0.85, alpha: 1).cgColor
        zLayer.contentsScale = 2
        zLayer.bounds = CGRect(x: 0, y: 0, width: 24, height: 12)
        zLayer.anchorPoint = .zero
        zLayer.isHidden = true
        layer?.addSublayer(zLayer)
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width - PetSprite.pointSize.width)
        guard width != walkWidth else { return }
        walkWidth = width
        if !isHidden, window != nil { restart() }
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

    private func updateRunning() {
        if window != nil, !isHiddenOrHasHiddenAncestor {
            restart()
            if idleTimer == nil {
                idleTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.checkIdle() }
                idleTimer?.tolerance = 2
            }
        } else {
            idleTimer?.invalidate()
            idleTimer = nil
            petLayer.removeAllAnimations()
            zLayer.removeAllAnimations()
        }
    }

    /// Hop and wake up. Called on a tap.
    func react() {
        if isSleeping { wake() }
        let hop = CAKeyframeAnimation(keyPath: "position.y")
        hop.values = [0, 5, 0, 3, 0]
        hop.keyTimes = [0, 0.25, 0.5, 0.75, 1]
        hop.isAdditive = true
        hop.duration = 0.6
        hop.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeOut), count: 4)
        petLayer.add(hop, forKey: "hop")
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
        isSleeping = true
        freezeWalkPosition()
        petLayer.removeAnimation(forKey: "walk")
        petLayer.removeAnimation(forKey: "legs")
        // A stretch first: squash and stretch once, then lie down.
        let stretch = CAKeyframeAnimation(keyPath: "transform.scale.y")
        stretch.values = [1, 0.8, 1.15, 1]
        stretch.duration = 0.8
        petLayer.add(stretch, forKey: "stretch")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self = self, self.isSleeping else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.petLayer.contents = self.sleepFrame
            let facingLeft = (self.petLayer.value(forKeyPath: "transform.scale.x") as? CGFloat ?? 1) < 0
            let x = self.petLayer.position.x + (facingLeft ? -PetSprite.pointSize.width / 2 - 2 : PetSprite.pointSize.width / 2 - 6)
            self.zLayer.position = CGPoint(x: x, y: 16)
            self.zLayer.isHidden = false
            CATransaction.commit()
            let float = CABasicAnimation(keyPath: "opacity")
            float.fromValue = 0.2
            float.toValue = 1
            float.duration = 1.2
            float.autoreverses = true
            float.repeatCount = .infinity
            self.zLayer.add(float, forKey: "z")
        }
    }

    private func wake() {
        isSleeping = false
        zLayer.removeAllAnimations()
        zLayer.isHidden = true
        restart(fromCurrentPosition: true)
    }

    /// Copies where the walk animation has the pet right now into the model layer.
    private func freezeWalkPosition() {
        guard let presentation = petLayer.presentation() else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        petLayer.position = presentation.position
        petLayer.transform = presentation.transform
        CATransaction.commit()
    }

    private func restart(fromCurrentPosition: Bool = false) {
        guard !isSleeping else { return }
        let minX = PetSprite.pointSize.width / 2
        let maxX = minX + walkWidth
        let start = fromCurrentPosition ? min(max(petLayer.position.x, minX), maxX) : minX
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        petLayer.contents = walkFrames.first
        petLayer.position = CGPoint(x: start, y: 2)
        petLayer.transform = CATransform3DIdentity
        CATransaction.commit()
        petLayer.removeAnimation(forKey: "walk")
        petLayer.removeAnimation(forKey: "legs")

        if walkFrames.count > 1 {
            let legs = CAKeyframeAnimation(keyPath: "contents")
            legs.values = walkFrames
            legs.keyTimes = [0, 0.5, 1]
            legs.calculationMode = .discrete
            legs.duration = 0.5
            legs.repeatCount = .infinity
            petLayer.add(legs, forKey: "legs")
        }
        guard walkWidth > 4 else { return }

        // There and back again: x goes min -> max -> min while the sprite faces the way it walks.
        let leg = Double(walkWidth / speed)
        let x = CAKeyframeAnimation(keyPath: "position.x")
        x.values = [minX, maxX, minX]
        x.keyTimes = [0, 0.5, 1]
        let flip = CAKeyframeAnimation(keyPath: "transform")
        flip.values = [CATransform3DIdentity, CATransform3DMakeScale(-1, 1, 1)].map { NSValue(caTransform3D: $0) }
        flip.keyTimes = [0, 0.5, 1]
        flip.calculationMode = .discrete
        let walk = CAAnimationGroup()
        walk.animations = [x, flip]
        walk.duration = 2 * leg
        walk.repeatCount = .infinity
        // Start the loop where the pet stands (walking right), so waking up does not jump.
        walk.timeOffset = Double((start - minX) / max(walkWidth, 1)) * leg
        petLayer.add(walk, forKey: "walk")
    }
}
