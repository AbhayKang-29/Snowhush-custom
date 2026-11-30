import AppKit
import QuartzCore
import simd

/// The animated little yellow snowplow tractor that drives along the bottom of the screen to clear snow.
final class SnowplowView: NSView {
    /// Direction: -1 moves left, 1 moves right.
    var direction: CGFloat = -1
    private var speed: CGFloat = 260
    private var currentX: CGFloat = 0
    private var groundY: CGFloat = 0
    private var isDriving = false
    private var animTimer: Timer?
    private var wheelRotation: CGFloat = 0
    private var beaconPhase: CGFloat = 0
    private var honkTimer: CGFloat = 0
    private var snowWaveHeight: CGFloat = 0
    
    /// Callback to clear simulation ground snow at a given X position.
    var onPlow: ((_ x: Float, _ width: Float) -> Void)?
    var onPuff: ((_ at: SIMD2<Float>, _ size: Float) -> Void)?
    var onFinished: (() -> Void)?
    
    private let plowWidth: CGFloat = 130
    private let plowHeight: CGFloat = 65

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func startPlowing(on screen: NSScreen, direction: CGFloat = -1) {
        guard !isDriving else { return }
        self.direction = direction
        let screenWidth = screen.frame.width
        // Position on top of bottom Dock if present, or right along screen bottom
        groundY = screen.visibleFrame.minY > 10 ? (screen.visibleFrame.minY - 2) : 8
        currentX = direction < 0 ? screenWidth + 20 : -plowWidth - 20
        isDriving = true
        isHidden = false
        snowWaveHeight = 0
        speed = 220
        
        frame = NSRect(x: currentX, y: groundY, width: plowWidth + 60, height: plowHeight + 30)
        
        animTimer?.invalidate()
        let fps: Double = 60.0
        animTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / fps, repeats: true) { [weak self] _ in
            self?.step(dt: CGFloat(1.0 / fps), screenWidth: screenWidth)
        }
    }

    private func step(dt: CGFloat, screenWidth: CGFloat) {
        guard isDriving else { return }
        
        // Check mouse cursor proximity for interactive brake/honk
        let mouse = NSEvent.mouseLocation
        let localMouseX = mouse.x - (window?.frame.minX ?? 0)
        let localMouseY = mouse.y - (window?.frame.minY ?? 0)
        
        let bladeX = direction < 0 ? currentX : currentX + plowWidth
        let nearCursor = abs(localMouseX - bladeX) < 90 && abs(localMouseY - groundY) < 100
        
        var effectiveSpeed = speed
        if nearCursor {
            effectiveSpeed = speed * 0.35 // Slow down for pedestrian cursor
            honkTimer = min(honkTimer + dt * 4, 1.0)
        } else {
            honkTimer = max(honkTimer - dt * 2, 0.0)
        }

        currentX += direction * effectiveSpeed * dt
        wheelRotation += direction * effectiveSpeed * dt * 0.12
        beaconPhase += dt * 8.0
        snowWaveHeight = min(snowWaveHeight + dt * 25, 42)
        
        frame = NSRect(x: currentX, y: groundY, width: plowWidth + 60, height: plowHeight + 40)
        needsDisplay = true
        
        // Notify simulation to scoop snow
        let plowFront = Float(direction < 0 ? currentX + 15 : currentX + plowWidth - 15)
        onPlow?(plowFront, 24)
        
        // Puff tiny snow particles periodically
        if Float.random(in: 0..<1) < 0.35 {
            let puffPos = SIMD2<Float>(plowFront + Float.random(in: -10...10), Float(groundY + 12 + CGFloat.random(in: 0...snowWaveHeight)))
            onPuff?(puffPos, Float.random(in: 18...28))
        }

        // Check if finished driving off-screen
        let finished = direction < 0 ? (currentX < -plowWidth - 70) : (currentX > screenWidth + 70)
        if finished {
            stopPlowing()
        }
    }

    func stopPlowing() {
        isDriving = false
        animTimer?.invalidate()
        animTimer = nil
        isHidden = true
        onFinished?()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()

        // Flip horizontally if moving right
        if direction > 0 {
            ctx.translateBy(x: bounds.width, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }

        let originX: CGFloat = 20
        let originY: CGFloat = 2

        // 1. Draw Front Snow Wave (Pushed by plow)
        drawSnowWave(in: ctx, at: CGPoint(x: originX, y: originY))

        // 2. Headlight Light Beam
        drawHeadlightBeam(in: ctx, at: CGPoint(x: originX, y: originY))

        // 3. Tractor Body (Yellow Cab & Hood)
        drawTractorBody(in: ctx, at: CGPoint(x: originX, y: originY))

        // 4. Cabin Window
        drawCabinWindow(in: ctx, at: CGPoint(x: originX, y: originY))

        // 5. Roof Amber Beacon
        drawBeacon(in: ctx, at: CGPoint(x: originX, y: originY))

        // 6. Exhaust Pipe & Puffs
        drawExhaust(in: ctx, at: CGPoint(x: originX, y: originY))

        // 7. Caterpillar Treads & Wheels
        drawCaterpillarTreads(in: ctx, at: CGPoint(x: originX, y: originY))

        // 8. Steel Curved Scoop Blade
        drawScoopBlade(in: ctx, at: CGPoint(x: originX, y: originY))

        // 9. Honk Bubble if cursor near
        if honkTimer > 0.1 {
            drawHonkBubble(in: ctx, at: CGPoint(x: originX, y: originY), alpha: honkTimer)
        }

        ctx.restoreGState()
    }

    private func drawSnowWave(in ctx: CGContext, at origin: CGPoint) {
        let wavePath = CGMutablePath()
        wavePath.move(to: CGPoint(x: origin.x + 2, y: origin.y + 4))
        wavePath.addCurve(
            to: CGPoint(x: origin.x - 30, y: origin.y + snowWaveHeight),
            control1: CGPoint(x: origin.x - 10, y: origin.y + 8),
            control2: CGPoint(x: origin.x - 25, y: origin.y + snowWaveHeight * 0.7)
        )
        wavePath.addCurve(
            to: CGPoint(x: origin.x - 42, y: origin.y + 4),
            control1: CGPoint(x: origin.x - 38, y: origin.y + snowWaveHeight * 0.8),
            control2: CGPoint(x: origin.x - 40, y: origin.y + 12)
        )
        wavePath.closeSubpath()

        ctx.setFillColor(NSColor(calibratedWhite: 0.98, alpha: 0.94).cgColor)
        ctx.addPath(wavePath)
        ctx.fillPath()

        // Soft shading along the snow wave
        ctx.setStrokeColor(NSColor(calibratedRed: 0.85, green: 0.89, blue: 0.95, alpha: 0.8).cgColor)
        ctx.setLineWidth(1.5)
        ctx.addPath(wavePath)
        ctx.strokePath()
    }

    private func drawHeadlightBeam(in ctx: CGContext, at origin: CGPoint) {
        let beamPath = CGMutablePath()
        let lampX = origin.x + 12
        let lampY = origin.y + 24
        beamPath.move(to: CGPoint(x: lampX, y: lampY))
        beamPath.addLine(to: CGPoint(x: lampX - 60, y: lampY + 18))
        beamPath.addLine(to: CGPoint(x: lampX - 65, y: lampY - 14))
        beamPath.closeSubpath()

        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.6, alpha: 0.18).cgColor)
        ctx.addPath(beamPath)
        ctx.fillPath()
    }

    private func drawTractorBody(in ctx: CGContext, at origin: CGPoint) {
        // Main cab (yellow)
        let bodyRect = CGRect(x: origin.x + 36, y: origin.y + 14, width: 48, height: 38)
        let hoodRect = CGRect(x: origin.x + 14, y: origin.y + 14, width: 26, height: 22)

        let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        let hoodPath = CGPath(roundedRect: hoodRect, cornerWidth: 4, cornerHeight: 4, transform: nil)

        // Yellow gradient
        ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.74, blue: 0.08, alpha: 1.0).cgColor)
        ctx.addPath(bodyPath)
        ctx.fillPath()
        ctx.addPath(hoodPath)
        ctx.fillPath()

        // Dark metallic trim line
        ctx.setStrokeColor(NSColor(calibratedRed: 0.72, green: 0.52, blue: 0.04, alpha: 1.0).cgColor)
        ctx.setLineWidth(1.8)
        ctx.addPath(bodyPath)
        ctx.strokePath()
        ctx.addPath(hoodPath)
        ctx.strokePath()
    }

    private func drawCabinWindow(in ctx: CGContext, at origin: CGPoint) {
        let winRect = CGRect(x: origin.x + 42, y: origin.y + 28, width: 34, height: 18)
        let winPath = CGPath(roundedRect: winRect, cornerWidth: 3, cornerHeight: 3, transform: nil)

        // Soft blue sky reflection
        ctx.setFillColor(NSColor(calibratedRed: 0.62, green: 0.82, blue: 0.98, alpha: 0.9).cgColor)
        ctx.addPath(winPath)
        ctx.fillPath()

        // Reflection streak
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.75).cgColor)
        ctx.setLineWidth(1.4)
        ctx.move(to: CGPoint(x: winRect.minX + 6, y: winRect.maxY - 3))
        ctx.addLine(to: CGPoint(x: winRect.minX + 16, y: winRect.minY + 3))
        ctx.strokePath()
    }

    private func drawBeacon(in ctx: CGContext, at origin: CGPoint) {
        let beaconX = origin.x + 60
        let beaconY = origin.y + 53
        let beaconSize: CGFloat = 8

        let glowAlpha = 0.5 + 0.45 * sin(beaconPhase)
        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.60, blue: 0.0, alpha: glowAlpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: beaconX - beaconSize/2, y: beaconY, width: beaconSize, height: beaconSize))

        // Stem
        ctx.setFillColor(NSColor(calibratedWhite: 0.2, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: beaconX - 1.5, y: beaconY - 2, width: 3, height: 2))
    }

    private func drawExhaust(in ctx: CGContext, at origin: CGPoint) {
        // Vertical chrome exhaust pipe
        let pipeX = origin.x + 78
        let pipeY = origin.y + 36
        ctx.setFillColor(NSColor(calibratedWhite: 0.35, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: pipeX, y: pipeY, width: 4, height: 18))

        // Curved tip
        ctx.fill(CGRect(x: pipeX + 1, y: pipeY + 16, width: 6, height: 3))

        // Puff of exhaust smoke
        let smokeAlpha = 0.3 + 0.2 * sin(beaconPhase * 1.5)
        ctx.setFillColor(NSColor(calibratedWhite: 0.85, alpha: smokeAlpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: pipeX + 5, y: pipeY + 18, width: 7, height: 6))
    }

    private func drawCaterpillarTreads(in ctx: CGContext, at origin: CGPoint) {
        let treadRect = CGRect(x: origin.x + 12, y: origin.y + 3, width: 74, height: 16)
        let treadPath = CGPath(roundedRect: treadRect, cornerWidth: 8, cornerHeight: 8, transform: nil)

        // Dark rubber tread band
        ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.18, blue: 0.20, alpha: 1.0).cgColor)
        ctx.addPath(treadPath)
        ctx.fillPath()

        // 4 Spoked wheels inside tread
        let wheelRadius: CGFloat = 6.0
        let wheelSpacing: CGFloat = 17.5
        for i in 0..<4 {
            let wx = treadRect.minX + 10 + CGFloat(i) * wheelSpacing
            let wy = treadRect.midY
            
            // Wheel rim
            ctx.setFillColor(NSColor(calibratedRed: 0.55, green: 0.58, blue: 0.62, alpha: 1.0).cgColor)
            ctx.fillEllipse(in: CGRect(x: wx - wheelRadius, y: wy - wheelRadius, width: wheelRadius * 2, height: wheelRadius * 2))

            // Wheel hub
            ctx.setFillColor(NSColor(calibratedRed: 0.25, green: 0.25, blue: 0.28, alpha: 1.0).cgColor)
            ctx.fillEllipse(in: CGRect(x: wx - 2.5, y: wy - 2.5, width: 5, height: 5))

            // Rotating spokes
            ctx.setStrokeColor(NSColor(calibratedRed: 0.3, green: 0.3, blue: 0.35, alpha: 1.0).cgColor)
            ctx.setLineWidth(1.0)
            let angle = wheelRotation + CGFloat(i) * 0.4
            ctx.move(to: CGPoint(x: wx - cos(angle) * wheelRadius, y: wy - sin(angle) * wheelRadius))
            ctx.addLine(to: CGPoint(x: wx + cos(angle) * wheelRadius, y: wy + sin(angle) * wheelRadius))
            ctx.strokePath()
        }
    }

    private func drawScoopBlade(in ctx: CGContext, at origin: CGPoint) {
        let bladePath = CGMutablePath()
        bladePath.move(to: CGPoint(x: origin.x + 14, y: origin.y + 34))
        bladePath.addCurve(
            to: CGPoint(x: origin.x - 2, y: origin.y + 2),
            control1: CGPoint(x: origin.x + 4, y: origin.y + 26),
            control2: CGPoint(x: origin.x - 2, y: origin.y + 12)
        )
        bladePath.addLine(to: CGPoint(x: origin.x + 3, y: origin.y + 2))
        bladePath.addCurve(
            to: CGPoint(x: origin.x + 18, y: origin.y + 34),
            control1: CGPoint(x: origin.x + 3, y: origin.y + 12),
            control2: CGPoint(x: origin.x + 9, y: origin.y + 26)
        )
        bladePath.closeSubpath()

        // Heavy steel gradient
        ctx.setFillColor(NSColor(calibratedRed: 0.82, green: 0.85, blue: 0.88, alpha: 1.0).cgColor)
        ctx.addPath(bladePath)
        ctx.fillPath()

        // Red safety lip at base of blade
        ctx.setFillColor(NSColor(calibratedRed: 0.92, green: 0.25, blue: 0.20, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: origin.x - 2, y: origin.y + 1, width: 6, height: 3))

        // Steel edge highlight
        ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.8).cgColor)
        ctx.setLineWidth(1.2)
        ctx.addPath(bladePath)
        ctx.strokePath()
    }

    private func drawHonkBubble(in ctx: CGContext, at origin: CGPoint, alpha: CGFloat) {
        let text = "HONK! 🚜💨"
        let font = NSFont.boldSystemFont(ofSize: 11)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let textSize = (text as NSString).size(withAttributes: attrs)

        let bubbleRect = CGRect(x: origin.x + 20, y: origin.y + 60, width: textSize.width + 12, height: textSize.height + 6)
        let bubblePath = CGPath(roundedRect: bubbleRect, cornerWidth: 6, cornerHeight: 6, transform: nil)

        ctx.setFillColor(NSColor(calibratedRed: 0.15, green: 0.15, blue: 0.18, alpha: 0.85 * alpha).cgColor)
        ctx.addPath(bubblePath)
        ctx.fillPath()

        (text as NSString).draw(at: CGPoint(x: bubbleRect.minX + 6, y: bubbleRect.minY + 3), withAttributes: attrs)
    }
}
