import XCTest
import ImageIO

class ParseConfig: XCTestCase {
    func testButtonNoAction() {
        let buttonNoActionFixture = """
            [  { "type": "staticButton",  "title": "Pew" } ]
        """.data(using: .utf8)!
        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: buttonNoActionFixture)
        guard case .staticButton("Pew")? = result?.first?.type else {
            XCTFail()
            return
        }
        guard result?.first?.actions.count == 0 else {
            XCTFail()
            return
        }
    }

    func testButtonKeyCodeAction() {
        let buttonKeycodeFixture = """
            [  { "type": "staticButton",  "title": "Pew", "actions": [ { "trigger": "singleTap", "action": "hidKey", "keycode": 123 } ] } ]
        """.data(using: .utf8)!
        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: buttonKeycodeFixture)
        guard case .staticButton("Pew")? = result?.first?.type else {
            XCTFail()
            return
        }
        guard case .hidKey(keycode: 123)? = result?.first?.actions.filter({ $0.trigger == .singleTap }).first?.value else {
            XCTFail()
            return
        }
    }
    
    func testButtonKeyCodeLegacyAction() {
        let buttonKeycodeFixture = """
            [  { "type": "staticButton",  "title": "Pew", "action": "hidKey", "keycode": 123 } ]
        """.data(using: .utf8)!
        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: buttonKeycodeFixture)
        guard case .staticButton("Pew")? = result?.first?.type else {
            XCTFail()
            return
        }
        guard case .hidKey(keycode: 123)? = result?.first?.legacyAction else {
            XCTFail()
            return
        }
    }

    func testPredefinedItem() {
        let buttonKeycodeFixture = """
            [  { "type": "escape" } ]
        """.data(using: .utf8)!
        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: buttonKeycodeFixture)
        guard case .staticButton("esc")? = result?.first?.type else {
            XCTFail()
            return
        }
        guard case .keyPress(keycode: 53)? = result?.first?.actions.filter({ $0.trigger == .singleTap }).first?.value else {
            XCTFail()
            return
        }
    }

    func testCodexItemsAndKeyCombo() {
        let fixture = """
            [
              {
                "type": "staticButton",
                "title": "",
                "image": { "systemName": "bubble.left.and.bubble.right" },
                "action": "keyCombo",
                "keycode": 45,
                "modifiers": ["command", "option"]
              },
              { "type": "codexToday", "refreshInterval": 20 },
              { "type": "codexQuota", "refreshInterval": 30 }
            ]
        """.data(using: .utf8)!

        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: fixture)
        XCTAssertEqual(result?.count, 3)

        guard case let .keyCombo(keycode, modifiers)? = result?.first?.legacyAction else {
            return XCTFail("Expected keyCombo action")
        }
        XCTAssertEqual(keycode, 45)
        XCTAssertEqual(modifiers, ["command", "option"])
        guard case let .image(source)? = result?.first?.additionalParameters[.image] else {
            return XCTFail("Expected SF Symbol image source")
        }
        XCTAssertNotNil(source.image)

        guard case .codexToday(refreshInterval: 20)? = result?[1].type else {
            return XCTFail("Expected codexToday item")
        }
        guard case .codexQuota(refreshInterval: 30)? = result?[2].type else {
            return XCTFail("Expected codexQuota item")
        }
    }

    func testCodexItemsDefaultToTenSecondRefresh() throws {
        let fixture = """
            [
              { "type": "codexToday" },
              { "type": "codexQuota" }
            ]
        """.data(using: .utf8)!

        let result = try JSONDecoder().decode([BarItemDefinition].self, from: fixture)
        guard case .codexToday(refreshInterval: 10) = result[0].type else {
            return XCTFail("Expected a 10-second codexToday default")
        }
        guard case .codexQuota(refreshInterval: 10) = result[1].type else {
            return XCTFail("Expected a 10-second codexQuota default")
        }
    }

    func testExtendedWidthForPredefinedItem() {
        let buttonKeycodeFixture = """
            [  { "type": "escape", "width": 110}, ]
        """.data(using: .utf8)!
        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: buttonKeycodeFixture)
        guard case .staticButton("esc")? = result?.first?.type else {
            XCTFail()
            return
        }
        guard case .keyPress(keycode: 53)? = result?.first?.actions.filter({ $0.trigger == .singleTap }).first?.value else {
            XCTFail()
            return
        }
        guard case .width(110)? = result?.first?.additionalParameters[.width] else {
            XCTFail()
            return
        }
    }

    func testAnimatedImageDecodes() {
        let fixture = """
            [ { "type": "animatedImage", "source": { "filePath": "~/a.gif" }, "width": 60 } ]
        """.data(using: .utf8)!
        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: fixture)
        guard case .animatedImage(source: _)? = result?.first?.type else {
            XCTFail("decoded as \(String(describing: result?.first?.type))")
            return
        }
    }

    func testAnimatedImageReadsGIFTiming() throws {
        // 3 frames, 120x40 px, delays 0.05 / 0.2 / 0 (0 plays as 0.1 s, as in browsers), loop forever.
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "com.compuserve.gif" as CFString, 3, nil))
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for delay in [0.05, 0.2, 0] {
            let context = try XCTUnwrap(CGContext(data: nil, width: 120, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(CGColor(gray: delay, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 40))
            CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()),
                                       [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let animation = try XCTUnwrap(AnimatedImage(data: data as Data))
        XCTAssertEqual(animation.frames.count, 3)
        XCTAssertEqual(animation.delays[0], 0.05, accuracy: 0.001)
        XCTAssertEqual(animation.delays[1], 0.2, accuracy: 0.001)
        XCTAssertEqual(animation.delays[2], 0.1, accuracy: 0.001)
        XCTAssertEqual(animation.loopCount, 0)
        XCTAssertEqual(animation.pointSize, NSSize(width: 60, height: 20)) // under 60 px tall: kept, shown at 2x

        let small = try XCTUnwrap(AnimatedImage(data: data as Data, maxPixelHeight: 20))
        XCTAssertEqual(small.pointSize, NSSize(width: 30, height: 10)) // downsampled to 20 px tall
        XCTAssertNil(AnimatedImage(data: Data("not an image".utf8)))
    }

    func testGreetingDecodes() {
        let fixture = """
            [ { "type": "greeting", "name": "Sam", "language": "ar", "emoji": false }, { "type": "greeting" } ]
        """.data(using: .utf8)!
        let result = try? JSONDecoder().decode([BarItemDefinition].self, from: fixture)
        guard case .greeting(name: "Sam", language: "ar", emoji: false)? = result?.first?.type,
              case .greeting(name: nil, language: "en", emoji: true)? = result?.last?.type else {
            XCTFail()
            return
        }
    }

    func testGreetingText() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func at(_ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: hour))! }
        XCTAssertEqual(GreetingBarItem.text(for: at(4), name: "Sam", language: .en, emoji: false, calendar: calendar), "Good night, Sam")
        XCTAssertEqual(GreetingBarItem.text(for: at(5), name: "Sam", language: .en, emoji: true, calendar: calendar), "☀️ Good morning, Sam")
        XCTAssertEqual(GreetingBarItem.text(for: at(12), name: "Sam", language: .en, emoji: false, calendar: calendar), "Good afternoon, Sam")
        XCTAssertEqual(GreetingBarItem.text(for: at(17), name: "", language: .en, emoji: false, calendar: calendar), "Good evening")
        XCTAssertEqual(GreetingBarItem.text(for: at(22), name: "Sam", language: .ar, emoji: false, calendar: calendar), "تصبح على خير يا Sam")
    }

    func testTypeTextAction() {
        let fixture = """
            [ { "type": "staticButton", "title": "gs", "actions": [
                { "trigger": "singleTap", "action": "typeText", "text": "git status" },
                { "trigger": "longTap", "action": "typeText", "text": "ls", "pressReturn": false } ] } ]
        """.data(using: .utf8)!
        let actions = (try? JSONDecoder().decode([BarItemDefinition].self, from: fixture))?.first?.actions ?? []
        guard case .typeText(text: "git status", pressReturn: true)? = actions.first(where: { $0.trigger == .singleTap })?.value,
              case .typeText(text: "ls", pressReturn: false)? = actions.first(where: { $0.trigger == .longTap })?.value else {
            XCTFail()
            return
        }
    }

    func testBundledPresetsDecode() throws {
        let folder = URL(fileURLWithPath: #file).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("MTMR")
        for name in ["defaultPreset", "developerPreset"] {
            let data = try Data(contentsOf: folder.appendingPathComponent("\(name).json"))
            let items = try JSONDecoder().decode([BarItemDefinition].self, from: data)
            XCTAssertFalse(items.isEmpty, name)
        }
    }
}
