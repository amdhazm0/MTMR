//
//  AnimatedImageBarItem.swift
//  MTMR
//
//  Plays an animated GIF (or any multi-frame image ImageIO reads, such as APNG) on the Touch Bar.
//
//  Cost: frames are decoded once, already downsampled to the Touch Bar height, and handed to one
//  Core Animation keyframe animation. The render server flips the frames, so MTMR runs no timer and
//  does no per-frame work. The animation is removed while the item is off screen.
//

import Cocoa
import ImageIO
import QuartzCore

class AnimatedImageBarItem: CustomButtonTouchBarItem {
    /// Frames are decoded at most this tall (pixels): the Touch Bar is 30 pt at 2x.
    static let maxPixelHeight: CGFloat = 60
    /// Keeps memory bounded for very long GIFs (500 frames of 120x60 px are about 14 MB).
    static let maxFrames = 500

    private let animatedView: AnimatedImageView

    init(identifier: NSTouchBarItem.Identifier, source: SourceProtocol) {
        let animation = source.data.flatMap { AnimatedImage(data: $0) }
        animatedView = AnimatedImageView(animation: animation)
        super.init(identifier: identifier, title: animation == nil ? "bad gif" : "")
        guard let animation = animation else { return }

        // A clear placeholder of the frame size makes the button lay out (and auto-size) as for a
        // static image; the animated layer is drawn above it.
        let placeholder = NSImage(size: animation.pointSize)
        image = placeholder
        installAnimatedView()
        finishViewConfiguration = { [weak self] in self?.installAnimatedView() }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func installAnimatedView() {
        guard let animation = animatedView.animation, animatedView.superview !== view else { return }
        animatedView.removeFromSuperview()
        animatedView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(animatedView)
        NSLayoutConstraint.activate([
            animatedView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            animatedView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            animatedView.widthAnchor.constraint(equalToConstant: animation.pointSize.width),
            animatedView.heightAnchor.constraint(equalToConstant: animation.pointSize.height),
        ])
    }
}

/// Decoded frames plus their timing.
struct AnimatedImage {
    let frames: [CGImage]
    /// Seconds each frame stays on screen.
    let delays: [Double]
    /// 0 = loop forever (GIF convention).
    let loopCount: Int
    let pointSize: NSSize

    var duration: Double { delays.reduce(0, +) }

    init?(data: Data, maxPixelHeight: CGFloat = AnimatedImageBarItem.maxPixelHeight, maxFrames: Int = AnimatedImageBarItem.maxFrames) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = min(CGImageSourceGetCount(source), maxFrames)
        guard count > 0 else { return nil }

        let first = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let pixelWidth = (first?[kCGImagePropertyPixelWidth] as? CGFloat) ?? maxPixelHeight
        let pixelHeight = (first?[kCGImagePropertyPixelHeight] as? CGFloat) ?? maxPixelHeight
        guard pixelWidth > 0, pixelHeight > 0 else { return nil }
        let scale = min(1, maxPixelHeight / pixelHeight)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int((max(pixelWidth, pixelHeight) * scale).rounded())),
        ]

        var frames: [CGImage] = []
        var delays: [Double] = []
        for index in 0 ..< count {
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { continue }
            frames.append(frame)
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            delays.append(AnimatedImage.delay(from: properties))
        }
        guard let firstFrame = frames.first else { return nil }

        self.frames = frames
        self.delays = delays
        let container = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        let gif = container?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let png = container?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        loopCount = (gif?[kCGImagePropertyGIFLoopCount] as? Int) ?? (png?[kCGImagePropertyAPNGLoopCount] as? Int) ?? 0
        // Frames are 2x pixels.
        pointSize = NSSize(width: CGFloat(firstFrame.width) / 2, height: CGFloat(firstFrame.height) / 2)
    }

    /// Frame delay as browsers play it: the unclamped value, and 0.1 s for anything at or below 0.01 s.
    static func delay(from properties: [CFString: Any]?) -> Double {
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let png = properties?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        let value = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
            ?? (png?[kCGImagePropertyAPNGUnclampedDelayTime] as? Double)
            ?? (png?[kCGImagePropertyAPNGDelayTime] as? Double)
            ?? 0.1
        return value <= 0.01 ? 0.1 : value
    }
}

/// Layer-backed view whose `contents` is driven by a discrete keyframe animation.
final class AnimatedImageView: NSView {
    let animation: AnimatedImage?
    private static let animationKey = "mtmr.animatedImage"

    init(animation: AnimatedImage?) {
        self.animation = animation
        super.init(frame: NSRect(origin: .zero, size: animation?.pointSize ?? .zero))
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        layer?.contentsScale = 2
        layer?.contents = animation?.frames.first
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Taps go to the button underneath, so actions keep working.
    override func hitTest(_: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            layer?.removeAnimation(forKey: Self.animationKey)
        } else {
            startAnimating()
        }
    }

    private func startAnimating() {
        guard let animation = animation, animation.frames.count > 1, let layer = layer,
              layer.animation(forKey: Self.animationKey) == nil else { return }
        let total = animation.duration
        var keyTimes: [NSNumber] = []
        var elapsed = 0.0
        for delay in animation.delays {
            keyTimes.append(NSNumber(value: elapsed / total))
            elapsed += delay
        }
        // Discrete keyframes need one more key time than values.
        keyTimes.append(1)

        let keyframes = CAKeyframeAnimation(keyPath: "contents")
        keyframes.values = animation.frames
        keyframes.keyTimes = keyTimes
        keyframes.calculationMode = .discrete
        keyframes.duration = total
        keyframes.repeatCount = animation.loopCount == 0 ? .infinity : Float(animation.loopCount)
        keyframes.isRemovedOnCompletion = false
        keyframes.fillMode = .forwards
        // Stays in step with the layer's own time, so a re-added animation starts from frame one.
        keyframes.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil)
        layer.add(keyframes, forKey: Self.animationKey)
    }
}
