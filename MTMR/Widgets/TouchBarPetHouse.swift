//
//  TouchBarPetHouse.swift
//  MTMR
//
//  "petHouse": true turns the pet's strip into a small pixel-art yard: a house with a smoking chimney
//  and a door, a food bowl, a ball, the sun or the moon and stars, now and then a butterfly. The pet
//  wanders, sits, eats, chases the ball and visits the house; when the Mac has been idle it goes home
//  to sleep (z's from the lit window) and comes out again on input or a tap. A tap outside makes it
//  hop with a heart.
//
//  Cost: everything is driven by one timer, 6 steps a second while the pet is about and once a
//  second while it sleeps, and only while the strip is on screen. Sprites are rendered once; a step
//  only moves layers or swaps a pre-rendered image, with implicit animations off, so the Touch Bar
//  redraws a few small layers a few times a second.
//

import Cocoa
import QuartzCore

final class TouchBarPetHouseView: NSView, TouchBarPetScene {
    var sleepAfter: TimeInterval = 60

    // MARK: Sprites

    private static let housePixel: CGFloat = 2
    private static let petPixel: CGFloat = 1.5
    private static let smallPixel: CGFloat = 1.5

    private static let houseRows = [
        "..........RR..........",
        ".........RRRR..CC.....",
        "........RRRRRR.CC.....",
        ".......RRRRRRRRCC.....",
        "......RRRRRRRRRRR.....",
        ".....RRRRRRRRRRRRR....",
        "....RRRRRRRRRRRRRRR...",
        "...RRRRRRRRRRRRRRRRR..",
        "....WWWWWWWWWWWWWWW...",
        "....WwwwWWWWWWWDDDW...",
        "....WwwwWWWWWWWDDDW...",
        "....WWWWWWWWWWWDDDW...",
        "....WWWWWWWWWWWDDDW...",
        "....WWWWWWWWWWWDDDW...",
        "....WWWWWWWWWWWDDDW...",
    ]
    /// Door centre and window centre, in points from the house's left edge.
    private static let doorX: CGFloat = 16.5 * housePixel
    private static let windowCenter = CGPoint(x: 6 * housePixel, y: 5.5 * housePixel)
    private static let chimneyTop = CGPoint(x: 16 * housePixel, y: 14 * housePixel)
    private static var houseSize: NSSize { NSSize(width: 22 * housePixel, height: 15 * housePixel) }

    private static let bowlFull = [".FFFF.", "BBBBBB", ".BBBB."]
    private static let bowlEmpty = ["......", "BBBBBB", ".BBBB."]
    private static let ball = [".X.", "XwX", ".X."]
    private static let heart = ["XX.XX", "XXXXX", ".XXX.", "..X.."]
    private static let sun = [".YYY.", "YYYYY", "YYYYY", "YYYYY", ".YYY."]
    private static let moon = [".MM..", "MM...", "MM...", "MM...", ".MM.."]
    private static let butterflyUp = ["YY.YY", ".YbY.", "....."]
    private static let butterflyDown = [".....", ".YbY.", "YY.YY"]

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private struct HouseImages {
        let dayClosed, dayOpen, litClosed, litOpen: CGImage?
        func image(lit: Bool, open: Bool) -> CGImage? {
            lit ? (open ? litOpen : litClosed) : (open ? dayOpen : dayClosed)
        }
    }

    private static let houseImages: HouseImages = {
        func house(window: UInt32, door: UInt32) -> CGImage? {
            PetSprite.render(houseRows, pixel: housePixel, palette: [
                "R": color(0xC8553D), "W": color(0xF2E2C4), "C": color(0x8E8E93), "w": color(window), "D": color(door),
            ])
        }
        return HouseImages(dayClosed: house(window: 0x4A6FA5, door: 0x8A5A35), dayOpen: house(window: 0x4A6FA5, door: 0x2B1D14),
                           litClosed: house(window: 0xFFD45C, door: 0x8A5A35), litOpen: house(window: 0xFFD45C, door: 0x2B1D14))
    }()

    private static func small(_ rows: [String], _ palette: [Character: NSColor]) -> CGImage? {
        PetSprite.render(rows, pixel: smallPixel, palette: palette)
    }

    // MARK: Layers

    private let ground = CALayer()
    private let house = CALayer()
    private let smoke = (0 ..< 3).map { _ in CALayer() }
    private let bowl = CALayer()
    private let ballLayer = CALayer()
    private let sky = CALayer()
    private let stars = (0 ..< 4).map { _ in CALayer() }
    private let butterfly = CALayer()
    private let pet = CALayer()
    private let heartLayer = CALayer()
    private let zLayer = CATextLayer()

    private let walkFrames: [CGImage]
    private let restFrame: CGImage?
    private let bowlImages: (full: CGImage?, empty: CGImage?)
    private let butterflyFrames: [CGImage]
    private let sunImage: CGImage?
    private let moonImage: CGImage?

    // MARK: State

    private enum Activity {
        case walking(to: CGFloat, then: Next)
        case sitting(ticks: Int)
        case eating(ticks: Int)
        case chasing
        case inside(ticks: Int)
        case sleeping
        case comingOut(ticks: Int)
    }

    private enum Next { case choose, eat, kick, enter }

    private var activity = Activity.sitting(ticks: 12)
    private var x: CGFloat = 80
    private var direction: CGFloat = 1
    private var tickCount = 0
    private var hop: [CGFloat] = []
    private var heartTicks = 0
    private var ballX: CGFloat = 140
    private var ballSpeed: CGFloat = 0
    private var ballBounce = 0
    private var bowlFull = true
    private var bowlRefillTick = 0
    private var butterflyX: CGFloat?
    private var isNight = false
    private var stepTimer: Timer?
    private var idleTimer: Timer?
    private var generator = SystemRandomNumberGenerator()

    private var petSize: NSSize { NSSize(width: 16 * Self.petPixel, height: 12 * Self.petPixel) }
    private var bowlX: CGFloat { Self.houseSize.width + 8 }
    private var minX: CGFloat { Self.doorX }
    private var maxX: CGFloat { max(minX + 1, bounds.width - petSize.width / 2 - 2) }

    init(kind: PetKind) {
        let dark = kind.body.blended(withFraction: 0.35, of: .black) ?? kind.body
        let petPalette: [Character: NSColor] = [
            "X": kind.body, "D": dark, "e": NSColor(white: 0.1, alpha: 1), "-": NSColor(white: 0.1, alpha: 1), "p": Self.color(0xFF8FA3),
        ]
        walkFrames = [kind.walkA, kind.walkB].compactMap { PetSprite.render($0, pixel: Self.petPixel, palette: petPalette) }
        restFrame = PetSprite.render(kind.sleep, pixel: Self.petPixel, palette: petPalette)
        bowlImages = (Self.small(Self.bowlFull, ["B": Self.color(0x4FA3E0), "F": Self.color(0xC68B59)]),
                      Self.small(Self.bowlEmpty, ["B": Self.color(0x4FA3E0)]))
        butterflyFrames = [Self.butterflyUp, Self.butterflyDown].compactMap {
            Self.small($0, ["Y": Self.color(0xFFE082), "b": Self.color(0x6D4C41)])
        }
        sunImage = Self.small(Self.sun, ["Y": Self.color(0xFFD54F)])
        moonImage = Self.small(Self.moon, ["M": Self.color(0xF5F3CE)])
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        setUpLayers()
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setUpLayers() {
        let none: [String: CAAction] = ["position": NSNull(), "contents": NSNull(), "transform": NSNull(), "hidden": NSNull(),
                                        "opacity": NSNull(), "bounds": NSNull()]
        func add(_ layer: CALayer, size: NSSize, anchor: CGPoint = CGPoint(x: 0.5, y: 0)) {
            layer.bounds = CGRect(origin: .zero, size: size)
            layer.anchorPoint = anchor
            layer.contentsScale = 2
            layer.magnificationFilter = .nearest
            layer.actions = none
            self.layer?.addSublayer(layer)
        }
        add(ground, size: NSSize(width: 4000, height: 1), anchor: .zero)
        ground.backgroundColor = Self.color(0x3E7D3A).cgColor
        ground.position = .zero
        add(house, size: Self.houseSize, anchor: .zero)
        house.position = CGPoint(x: 0, y: 0)
        for puff in smoke {
            add(puff, size: NSSize(width: 2, height: 2))
            puff.backgroundColor = NSColor(white: 0.75, alpha: 1).cgColor
        }
        add(bowl, size: NSSize(width: 6 * Self.smallPixel, height: 3 * Self.smallPixel))
        bowl.position = CGPoint(x: bowlX, y: 1)
        add(ballLayer, size: NSSize(width: 3 * Self.smallPixel, height: 3 * Self.smallPixel))
        ballLayer.contents = Self.small(Self.ball, ["X": Self.color(0xFF5252), "w": .white])
        add(sky, size: NSSize(width: 5 * Self.smallPixel, height: 5 * Self.smallPixel))
        for star in stars {
            add(star, size: NSSize(width: 1.5, height: 1.5))
            star.backgroundColor = NSColor.white.cgColor
        }
        add(butterfly, size: NSSize(width: 5 * Self.smallPixel, height: 3 * Self.smallPixel))
        butterfly.isHidden = true
        add(pet, size: petSize)
        add(heartLayer, size: NSSize(width: 5 * Self.smallPixel, height: 4 * Self.smallPixel))
        heartLayer.contents = Self.small(Self.heart, ["X": Self.color(0xFF6B8B)])
        heartLayer.isHidden = true
        zLayer.string = "z Z"
        zLayer.fontSize = 8
        zLayer.font = NSFont.boldSystemFont(ofSize: 8)
        zLayer.foregroundColor = NSColor(white: 0.9, alpha: 1).cgColor
        zLayer.contentsScale = 2
        add(zLayer, size: NSSize(width: 20, height: 10), anchor: .zero)
        zLayer.isHidden = true
        updateDayNight(force: true)
    }

    // MARK: Life cycle

    override func hitTest(_: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        x = min(max(x, minX), maxX)
        ballX = min(max(ballX, bowlX + 12), maxX)
        placeSky()
        render()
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
            if idleTimer == nil {
                idleTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.checkIdle() }
                idleTimer?.tolerance = 2
            }
            checkIdle()
            startTicking()
        } else {
            idleTimer?.invalidate()
            idleTimer = nil
            stepTimer?.invalidate()
            stepTimer = nil
        }
    }

    private var isAsleep: Bool {
        if case .sleeping = activity { return true }
        return false
    }

    private func startTicking() {
        stepTimer?.invalidate()
        let interval = isAsleep ? 1.0 : 1.0 / 6
        stepTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        stepTimer?.tolerance = interval / 5
    }

    private static var secondsSinceInput: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    private func checkIdle() {
        let idle = Self.secondsSinceInput
        if idle >= sleepAfter {
            switch activity {
            case .sleeping, .walking(_, .enter): break
            case .inside: activity = .sleeping; startTicking()
            default: activity = .walking(to: minX, then: .enter)
            }
        } else if isAsleep, idle < 5 {
            wakeUp()
        }
    }

    private func wakeUp() {
        activity = .comingOut(ticks: 3)
        startTicking()
        render()
    }

    // MARK: Behaviour

    func react() {
        switch activity {
        case .sleeping, .inside: wakeUp()
        default:
            hop = [3, 5, 3, 0, 2, 0]
            heartTicks = 9
            render()
        }
    }

    private func random(_ range: ClosedRange<Int>) -> Int { Int.random(in: range, using: &generator) }

    private func chooseNext() {
        let roll = random(0 ... 99)
        if roll < 35 {
            activity = .walking(to: CGFloat(random(Int(bowlX + 20) ... Int(max(bowlX + 21, maxX)))), then: .choose)
        } else if roll < 55 {
            activity = .sitting(ticks: random(18 ... 36))
        } else if roll < 70, bowlFull {
            activity = .walking(to: bowlX + petSize.width / 2 + 3, then: .eat)
        } else if roll < 90 {
            let side: CGFloat = ballX > x ? -1 : 1
            activity = .walking(to: min(max(ballX + side * (petSize.width / 2 + 3), minX), maxX), then: .kick)
        } else {
            activity = .walking(to: minX, then: .enter)
        }
    }

    private func tick() {
        tickCount += 1
        if tickCount % 60 == 0 { updateDayNight(force: false) }
        if !bowlFull, tickCount >= bowlRefillTick { bowlFull = true }

        switch activity {
        case let .walking(target, next):
            if hop.isEmpty {
                let step: CGFloat = 3
                if abs(target - x) <= step {
                    x = target
                    arrive(next)
                } else {
                    direction = target > x ? 1 : -1
                    x += direction * step
                }
            }
        case let .sitting(ticks):
            activity = ticks > 0 ? .sitting(ticks: ticks - 1) : .sitting(ticks: 0)
            if ticks <= 0 { chooseNext() }
        case let .eating(ticks):
            if ticks <= 0 {
                bowlFull = false
                bowlRefillTick = tickCount + 6 * 120
                chooseNext()
            } else {
                activity = .eating(ticks: ticks - 1)
            }
        case .chasing:
            if ballSpeed < 0.4 {
                ballSpeed = 0
                activity = .sitting(ticks: 12)
            } else {
                let target = ballX - direction * (petSize.width / 2 + 2)
                if abs(target - x) > 2 { x += (target > x ? 1 : -1) * min(3, abs(target - x)) }
            }
        case let .inside(ticks):
            if ticks <= 0 { activity = .comingOut(ticks: 3) } else { activity = .inside(ticks: ticks - 1) }
        case .sleeping:
            break
        case let .comingOut(ticks):
            if ticks <= 0 {
                direction = 1
                activity = .walking(to: min(maxX, minX + 30), then: .choose)
                startTicking()
            } else {
                activity = .comingOut(ticks: ticks - 1)
            }
        }
        moveBall()
        moveButterfly()
        render()
    }

    private func arrive(_ next: Next) {
        switch next {
        case .choose: chooseNext()
        case .eat:
            direction = -1
            activity = .eating(ticks: 24)
        case .kick:
            direction = ballX >= x ? 1 : -1
            ballSpeed = 6
            ballBounce = 0
            activity = .chasing
        case .enter:
            activity = Self.secondsSinceInput >= sleepAfter ? .sleeping : .inside(ticks: random(24 ... 60))
            if isAsleep { startTicking() }
        }
    }

    private func moveBall() {
        guard ballSpeed > 0 else { return }
        ballX += direction * ballSpeed
        let low = bowlX + 10, high = maxX + petSize.width / 2 - 2
        if ballX > high { ballX = high; direction = -1 }
        if ballX < low { ballX = low; direction = 1 }
        ballSpeed *= 0.88
        ballBounce += 1
    }

    private func moveButterfly() {
        if let bx = butterflyX {
            let next = bx - 2
            butterflyX = next < -10 ? nil : next
        } else if !isNight, !isAsleep, random(0 ... 400) == 0 {
            butterflyX = bounds.width + 6
        }
    }

    private func updateDayNight(force: Bool) {
        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour >= 19 || hour < 6
        guard force || night != isNight else { return }
        isNight = night
        render()
    }

    private func placeSky() {
        sky.position = CGPoint(x: bounds.width - 7, y: 22)
        let spots: [CGPoint] = [CGPoint(x: 0.55, y: 27), CGPoint(x: 0.68, y: 24.5), CGPoint(x: 0.8, y: 28), CGPoint(x: 0.9, y: 25)]
        for (star, spot) in zip(stars, spots) {
            star.position = CGPoint(x: bounds.width * spot.x, y: spot.y)
        }
    }

    // MARK: Drawing

    private func render() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        var petVisible = true
        var doorOpen = false
        var lit = isNight
        switch activity {
        case .sleeping:
            petVisible = false
            lit = true
        case .inside:
            petVisible = false
        case let .comingOut(ticks):
            petVisible = ticks <= 1
            doorOpen = true
        case .walking(_, .enter) where abs(x - minX) < 4:
            doorOpen = true
        default: break
        }
        house.contents = Self.houseImages.image(lit: lit, open: doorOpen)

        // Smoke: three puffs drifting up and right from the chimney, two steps a second.
        let phase = tickCount / 3
        for (index, puff) in smoke.enumerated() {
            let p = (phase + index * 2) % 6
            puff.position = CGPoint(x: Self.chimneyTop.x + 2 + CGFloat(p) * 1.5, y: min(28, Self.chimneyTop.y + CGFloat(p) * 0.5))
            puff.opacity = Float(1 - Double(p) / 6) * (isNight ? 0.6 : 0.9)
        }

        bowl.contents = bowlFull ? bowlImages.full : bowlImages.empty
        let bounce: [CGFloat] = [0, 3, 4, 3, 0, 1.5, 0]
        ballLayer.position = CGPoint(x: ballX, y: 1 + (ballSpeed > 0 ? bounce[ballBounce % bounce.count] : 0))

        sky.contents = isNight ? moonImage : sunImage
        for (index, star) in stars.enumerated() {
            star.isHidden = !isNight
            star.opacity = (tickCount / 6 + index) % 3 == 0 ? 0.35 : 1
        }

        if let bx = butterflyX {
            butterfly.isHidden = false
            butterfly.position = CGPoint(x: bx, y: 22 + (tickCount % 4 < 2 ? 2 : 0))
            butterfly.contents = butterflyFrames.isEmpty ? nil : butterflyFrames[tickCount % butterflyFrames.count]
        } else {
            butterfly.isHidden = true
        }

        pet.isHidden = !petVisible
        let lift = hop.isEmpty ? 0 : hop.removeFirst()
        var bob: CGFloat = 0
        switch activity {
        case .eating: bob = tickCount % 4 < 2 ? -1.5 : 0
        default: break
        }
        pet.position = CGPoint(x: x, y: 1 + lift + bob)
        pet.transform = direction < 0 ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity
        switch activity {
        case .sitting: pet.contents = restFrame ?? walkFrames.first
        case .eating: pet.contents = walkFrames.first
        case .walking, .chasing, .comingOut: pet.contents = walkFrames.isEmpty ? nil : walkFrames[tickCount % walkFrames.count]
        default: break
        }

        if heartTicks > 0, petVisible {
            heartTicks -= 1
            heartLayer.isHidden = false
            heartLayer.position = CGPoint(x: x, y: petSize.height + 2 + CGFloat(9 - heartTicks) * 0.6)
            heartLayer.opacity = Float(heartTicks) / 9 + 0.2
        } else {
            heartLayer.isHidden = true
        }

        zLayer.isHidden = !isAsleep
        if isAsleep {
            zLayer.position = CGPoint(x: Self.windowCenter.x + 4, y: Self.windowCenter.y + 6 + CGFloat(tickCount % 3))
            zLayer.opacity = tickCount % 2 == 0 ? 1 : 0.5
        }
    }
}
