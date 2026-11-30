import AppKit
import QuartzCore
import simd

/// Interactive snowball rolling and snowman crafting with cursor dragging.
final class SnowballCrafting {
    static let shared = SnowballCrafting()

    struct CraftedSnowball {
        var position: CGPoint
        var radius: CGFloat
        var isBase: Bool = false
        var rotation: CGFloat = 0
    }

    private var activeBall: CraftedSnowball?
    private var restingBalls: [CraftedSnowball] = []
    private var lastMousePos: CGPoint = .zero
    private var dragStartPos: CGPoint = .zero
    private var isDragging = false
    private var monitors: [Any] = []

    /// Callbacks
    var onSnowmanCreated: ((_ at: CGPoint) -> Void)?
    var onSnowScooped: ((_ x: Float, _ y: Float, _ amount: Float) -> Void)?
    var onPuff: ((_ at: SIMD2<Float>, _ size: Float) -> Void)?

    func startTracking() {
        guard monitors.isEmpty else { return }

        // Left mouse down
        let down = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.handleMouseDown(NSEvent.mouseLocation)
        }
        // Left mouse dragged
        let drag = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] event in
            self?.handleMouseDragged(NSEvent.mouseLocation)
        }
        // Left mouse up
        let up = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            self?.handleMouseUp(NSEvent.mouseLocation)
        }

        monitors = [down, drag, up].compactMap { $0 }
    }

    func stopTracking() {
        for m in monitors { NSEvent.removeMonitor(m) }
        monitors.removeAll()
    }

    private func handleMouseDown(_ mouse: CGPoint) {
        dragStartPos = mouse
        lastMousePos = mouse
        // Start forming snowball if dragging along bottom 180 points of screen
        if mouse.y < 200 {
            activeBall = CraftedSnowball(position: mouse, radius: 10, isBase: false, rotation: 0)
            isDragging = true
        }
    }

    private func handleMouseDragged(_ mouse: CGPoint) {
        guard isDragging, var ball = activeBall else { return }

        let dx = mouse.x - lastMousePos.x
        let dy = mouse.y - lastMousePos.y
        let dist = hypot(dx, dy)

        if dist > 1.5 {
            // Scoop snow as ball rolls
            ball.radius = min(ball.radius + dist * 0.045, 38.0)
            ball.rotation += dx * 0.08
            ball.position = mouse

            // Carve snow out of the ground at this X position
            onSnowScooped?(Float(mouse.x), Float(mouse.y), Float(ball.radius * 0.4))
            
            // Tiny sparkle trail
            if Float.random(in: 0..<1) < 0.25 {
                onPuff?(SIMD2<Float>(Float(mouse.x), Float(mouse.y)), Float(ball.radius * 0.8))
            }
        }

        lastMousePos = mouse
        activeBall = ball
    }

    private func handleMouseUp(_ mouse: CGPoint) {
        guard isDragging, let ball = activeBall else {
            isDragging = false
            activeBall = nil
            return
        }
        isDragging = false
        activeBall = nil

        // Check if placed on top of an existing resting ball to CRAFT A SNOWMAN!
        if let baseIndex = restingBalls.firstIndex(where: {
            hypot($0.position.x - mouse.x, $0.position.y - mouse.y) < ($0.radius + ball.radius + 18)
        }) {
            let base = restingBalls.remove(at: baseIndex)
            let snowmanLocation = CGPoint(x: (base.position.x + mouse.x) / 2.0, y: min(base.position.y, mouse.y))
            
            // Celebration powder burst!
            onPuff?(SIMD2<Float>(Float(snowmanLocation.x), Float(snowmanLocation.y + 20)), 45.0)
            onPuff?(SIMD2<Float>(Float(snowmanLocation.x - 15), Float(snowmanLocation.y + 35)), 30.0)
            onPuff?(SIMD2<Float>(Float(snowmanLocation.x + 15), Float(snowmanLocation.y + 35)), 30.0)
            
            // Trigger snowman creation in the living world!
            onSnowmanCreated?(snowmanLocation)
        } else {
            // Drop as resting snowball
            var placed = ball
            placed.position.y = max(mouse.y, 8) // Sits on ground
            placed.isBase = ball.radius > 22.0
            restingBalls.append(placed)
            if restingBalls.count > 6 { restingBalls.removeFirst() }
        }
    }

    /// Renders active rolling snowball and resting snowballs into the overlay view.
    func draw(in ctx: CGContext, screenOrigin: CGPoint) {
        let allBalls = restingBalls + (activeBall.map { [$0] } ?? [])
        for ball in allBalls {
            let localX = ball.position.x - screenOrigin.x
            let localY = ball.position.y - screenOrigin.y
            let r = ball.radius
            let rect = CGRect(x: localX - r, y: localY - r, width: r * 2, height: r * 2)

            ctx.saveGState()
            
            // Soft shadow under snowball
            ctx.setFillColor(NSColor(calibratedWhite: 0.1, alpha: 0.25).cgColor)
            ctx.fillEllipse(in: CGRect(x: localX - r * 0.9, y: localY - r - 3, width: r * 1.8, height: r * 0.45))

            // Pure white sphere with soft gradient
            let spherePath = CGPath(ellipseIn: rect, transform: nil)
            ctx.setFillColor(NSColor(calibratedWhite: 0.97, alpha: 0.98).cgColor)
            ctx.addPath(spherePath)
            ctx.fillPath()

            // Subtle 3D spherical shade
            let shading = CGMutablePath()
            shading.addArc(center: CGPoint(x: localX, y: localY), radius: r, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.setStrokeColor(NSColor(calibratedRed: 0.82, green: 0.86, blue: 0.94, alpha: 0.8).cgColor)
            ctx.setLineWidth(r * 0.22)
            ctx.addPath(shading)
            ctx.strokePath()

            // Highlight glint
            ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.85).cgColor)
            ctx.fillEllipse(in: CGRect(x: localX - r * 0.4, y: localY + r * 0.3, width: r * 0.45, height: r * 0.35))

            ctx.restoreGState()
        }
    }
}
