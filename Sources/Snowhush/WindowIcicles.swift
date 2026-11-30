import AppKit
import QuartzCore
import simd

/// Thermodynamic icicles that hang and drip from active warm windows.
final class WindowIcicles {
    struct Droplet {
        var position: CGPoint
        var velocity: CGFloat
        var radius: CGFloat
        var splashTimer: CGFloat = 0
    }

    struct Icicle {
        let xOffset: CGFloat
        let length: CGFloat
        let taper: CGFloat
    }

    private var droplets: [Droplet] = []
    private var icicleSets: [CGWindowID: [Icicle]] = [:]
    private var lastDripTime: CFTimeInterval = 0

    func update(dt: CGFloat, activeWindowFrame: CGRect?, groundLevel: CGFloat) {
        guard let frame = activeWindowFrame, frame.width > 120 else {
            droplets.removeAll()
            return
        }

        // Spawn droplets periodically from warm active window
        let now = CACurrentMediaTime()
        if now - lastDripTime > Double.random(in: 1.2...2.8) {
            lastDripTime = now
            let dropX = frame.minX + CGFloat.random(in: 30...(frame.width - 30))
            let dropY = frame.maxY - 14
            droplets.append(Droplet(position: CGPoint(x: dropX, y: dropY), velocity: 0, radius: 2.2))
        }

        // Step existing droplets
        var i = droplets.count - 1
        while i >= 0 {
            if droplets[i].splashTimer > 0 {
                droplets[i].splashTimer += dt * 3.5
                if droplets[i].splashTimer > 1.0 {
                    droplets.remove(at: i)
                }
            } else {
                droplets[i].velocity += 980 * dt // Gravity
                droplets[i].position.y -= droplets[i].velocity * dt
                if droplets[i].position.y <= groundLevel + 4 {
                    droplets[i].position.y = groundLevel + 4
                    droplets[i].splashTimer = 0.05
                }
            }
            i -= 1
        }
    }

    func draw(in ctx: CGContext, windowFrame: CGRect, isFocused: Bool, screenOrigin: CGPoint) {
        guard windowFrame.width > 80 else { return }
        let localX = windowFrame.minX - screenOrigin.x
        let localY = windowFrame.maxY - screenOrigin.y
        let width = windowFrame.width

        ctx.saveGState()

        // Draw hanging icicles along top edge of active window
        let count = max(Int(width / 32), 4)
        for i in 1..<count {
            let seed = Float(i * 17)
            let ix = localX + CGFloat(i) * (width / CGFloat(count))
            let length: CGFloat = isFocused ? CGFloat(8 + 14 * sin(seed)) : CGFloat(4 + 6 * sin(seed))
            
            let iciclePath = CGMutablePath()
            iciclePath.move(to: CGPoint(x: ix - 2.5, y: localY))
            iciclePath.addLine(to: CGPoint(x: ix, y: localY - length))
            iciclePath.addLine(to: CGPoint(x: ix + 2.5, y: localY))
            iciclePath.closeSubpath()

            // Translucent glacial ice
            ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.94, blue: 1.0, alpha: isFocused ? 0.72 : 0.45).cgColor)
            ctx.addPath(iciclePath)
            ctx.fillPath()

            // Specular glint along spine
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.85).cgColor)
            ctx.setLineWidth(0.8)
            ctx.move(to: CGPoint(x: ix, y: localY - 2))
            ctx.addLine(to: CGPoint(x: ix, y: localY - length + 1))
            ctx.strokePath()
        }

        // Draw falling water droplets
        for drop in droplets {
            let dx = drop.position.x - screenOrigin.x
            let dy = drop.position.y - screenOrigin.y

            if drop.splashTimer > 0 {
                // Splash ripple
                let rippleR = drop.radius * (1.0 + drop.splashTimer * 4.0)
                let alpha = (1.0 - drop.splashTimer) * 0.7
                ctx.setStrokeColor(NSColor(calibratedRed: 0.85, green: 0.92, blue: 1.0, alpha: alpha).cgColor)
                ctx.setLineWidth(1.2)
                ctx.strokeEllipse(in: CGRect(x: dx - rippleR, y: dy - rippleR * 0.4, width: rippleR * 2, height: rippleR * 0.8))
            } else {
                // Teardrop shape
                ctx.setFillColor(NSColor(calibratedRed: 0.82, green: 0.92, blue: 1.0, alpha: 0.85).cgColor)
                ctx.fillEllipse(in: CGRect(x: dx - drop.radius, y: dy - drop.radius * 1.4, width: drop.radius * 2, height: drop.radius * 2.8))
            }
        }

        ctx.restoreGState()
    }
}
