import AppKit
import Metal
import QuartzCore

@main struct EffectTests {
    typealias Effect = FlightShape.Effect

    static let window = CGRect(x: 200, y: 300, width: 800, height: 560)
    static let tiles: [(DockEdge, CGRect)] = [(.bottom, CGRect(x: 900, y: 15, width: 41, height: 41)), (.left, CGRect(x: 15, y: 200, width: 41, height: 41)),
                                              (.right, CGRect(x: 1456, y: 700, width: 41, height: 41))]
    static let windows = [window, CGRect(x: 600, y: 200, width: 41, height: 44), CGRect(x: 60, y: 60, width: 3780, height: 2060),
                          CGRect(x: 300, y: 500, width: 1500, height: 120), CGRect(x: 700, y: 100, width: 180, height: 1000)]
    static let icon = FlightSampleArt.icon(106)!

    static func shape(_ effect: Effect, _ window: CGRect = window, _ edge: DockEdge = .bottom, _ tile: CGRect = tiles[0].1, withIcon: Bool = true) -> FlightShape {
        FlightShape(window: window, tile: tile, edge: edge, effect: effect, icon: withIcon ? FlightIcon(frame: tile.insetBy(dx: -6.5, dy: -6.5), picture: icon) : nil)
    }

    static func main() {
        genie()
        ways()
        turns()
        proportions()
        icons()
        perspective()
        drawing()
        taste()
        samples()
        speed()
        print("Effect tests passed")
    }

    static func points(_ shape: FlightShape, _ p: CGFloat) -> [CGPoint] { (0..<shape.slices).flatMap { shape.corners($0, at: p) } }
    static func outline(_ shape: FlightShape, _ p: CGFloat) -> CGRect { FlightShape.bounds(points(shape, p)) }
    static func isNear(_ a: CGRect, _ b: CGRect, _ limit: CGFloat = 0.01) -> Bool {
        abs(a.minX - b.minX) < limit && abs(a.minY - b.minY) < limit && abs(a.maxX - b.maxX) < limit && abs(a.maxY - b.maxY) < limit
    }

    // MARK: Geometry

    /// The numbers version 2.0.3 drew.
    static func genie() {
        let known: [(DockEdge, CGFloat, Int, [CGFloat])] = [
            (.bottom, 0.35, 0, [200.0, 860.0, 1000.0, 860.0, 999.9728452980266, 850.0, 200.322174430193, 850.0]),
            (.bottom, 0.35, 20, [347.84951247234767, 621.8653874142259, 987.5383982344736, 621.8653874142259, 986.1410573764917, 606.9051683973116, 364.4281328212849, 606.9051683973116]),
            (.bottom, 0.35, 55, [875.1979842814596, 146.86569579533892, 943.0904556105627, 146.86569579533892, 942.6966423382053, 137.51964569091797, 879.8703451399376, 137.51964569091797]),
            (.bottom, 0.6, 0, [316.7555758776608, 651.5555555555557, 990.1591728903114, 651.5555555555557, 988.4279013899181, 631.6759458303802, 337.2960852043604, 631.6759458303802]),
            (.bottom, 0.6, 20, [749.0518989771253, 296.9703152822125, 953.7227685147852, 296.9703152822125, 952.4134457539228, 282.54779223877904, 764.5862368178643, 282.54779223877904]),
            (.bottom, 0.6, 55, [900.0, 20.16303663255877, 941.0, 20.16303663255877, 941.0, 18.20068359375, 900.0, 18.20068359375]),
            (.left, 0.35, 0, [985.7142857142857, 859.579013585326, 1000.0, 860.0, 1000.0, 300.0, 985.7142857142857, 299.9319892706504]),
            (.left, 0.35, 20, [653.3691822145269, 670.9108239280257, 672.8048015538615, 688.4587648365051, 672.8048015538615, 272.28736103982317, 653.3691822145269, 269.4524755941883]),
            (.left, 0.35, 55, [94.5302963256836, 244.00947968190496, 104.2128744015207, 245.6789588126694, 104.2128744015207, 200.75588995358146, 94.5302963256836, 200.48618411662437]),
            (.left, 0.6, 0, [730.107615845551, 737.139771204769, 755.2592592592594, 756.7547121881828, 755.2592592592594, 283.320632017477, 730.107615845551, 280.1518208731452]),
            (.left, 0.6, 20, [302.3978674993968, 345.50009923911364, 319.40029000141965, 358.68352415844186, 319.40029000141965, 219.0118778931247, 302.3978674993968, 216.8820838835402]),
            (.left, 0.6, 55, [17.07763671875, 241.0, 18.721833244232442, 241.0, 18.721833244232442, 200.0, 17.07763671875, 200.0]),
            (.right, 0.35, 0, [200.0, 860.0, 214.28571428571428, 859.9541660586017, 214.28571428571428, 300.15406366856564, 200.0, 300.0]),
            (.right, 0.35, 20, [546.4276182330755, 837.8349546464797, 568.6953715660495, 835.2575124714397, 568.6953715660495, 383.1680253060849, 546.4276182330755, 374.50435412948036]),
            (.right, 0.35, 55, [1268.7516600401225, 748.1459878583436, 1283.3429336547852, 747.1279300566423, 1283.3429336547852, 679.4019157759919, 1268.7516600401225, 675.9798727450637]),
            (.right, 0.6, 0, [525.6296296296296, 840.1515521007976, 555.6031554037827, 836.7846421078355, 555.6031554037827, 378.0348164442508, 525.6296296296296, 366.71747193009185]),
            (.right, 0.6, 20, [1063.6863816124005, 768.5773373501466, 1085.7376628743482, 765.9274429904082, 1085.7376628743482, 616.2102756624935, 1063.6863816124005, 607.3030677305998]),
            (.right, 0.6, 55, [1488.5802739197904, 741.0, 1491.41845703125, 741.0, 1491.41845703125, 700.0, 1488.5802739197904, 700.0]),
        ]
        for (edge, p, index, numbers) in known {
            let shape = FlightShape(window: window, tile: tiles.first { $0.0 == edge }!.1, edge: edge, effect: .genie)
            precondition(shape.slices == 56 && shape.corners(index, at: p).flatMap { [$0.x, $0.y] } == numbers, "\(edge) \(p) \(index)")
        }
    }

    static func ways() {
        for (edge, place) in tiles { for window in windows { for effect in Effect.allCases { for withIcon in effect == .morph ? [true, false] : [false] {
            // The Dock is on the edge of a display that has room for the window.
            let tile = edge == .right ? place.offsetBy(dx: max(0, window.maxX - 1400), dy: 0) : place
            let shape = shape(effect, window, edge, tile, withIcon: withIcon), name = "\(effect) \(edge) \(window) \(withIcon)"
            precondition(isNear(outline(shape, 0), window) && shape.opacity(at: 0) == 1 && shape.shadow(at: 0) == 1, "\(name): begins exactly on the window")
            let end = outline(shape, 1)
            precondition(shape.opacity(at: 1) == 0, "\(name): nothing is left over the tile")
            if !shape.fadesWhole { precondition(tile.insetBy(dx: -6.6, dy: -6.6).contains(end) && end.width > 0, "\(name): ends in the tile, \(end)") }
            let area = shape.reach.insetBy(dx: -60, dy: -60)
            // In steps far shorter than a frame a jump stands out at any speed.
            let steps = 400, span = window.union(tile).width + window.union(tile).height
            var last: (points: [CGPoint], opacity: CGFloat, card: FlightShape.Card)?
            for step in 0...steps {
                let p = CGFloat(step) / CGFloat(steps), points = points(shape, p), card = shape.morph(at: p)
                let opacity = shape.opacity(at: p), shadow = shape.shadow(at: p)
                precondition(points.allSatisfy { $0.x.isFinite && $0.y.isFinite && area.contains($0) }, "\(name) \(p)")
                precondition([opacity, shadow, card.icon, card.opacity].allSatisfy { (0...1).contains($0) }, "\(name) \(p)")
                if let last {
                    let way = zip(points, last.points).map { hypot($0.x - $1.x, $0.y - $1.y) }.max()!
                    precondition(way <= span * 5 / CGFloat(steps), "\(name) \(p): jumps by \(way)")
                    precondition(abs(opacity - last.opacity) < 0.051 && abs(card.icon - last.card.icon) < 0.02 && abs(card.radius - last.card.radius) < span / 200, "\(name) \(p)")
                }
                last = (points, opacity, card)
            }
            guard shape.slices > 1 else { continue }
            // Slices follow each other without gaps, never fold over, and show the whole picture together.
            for step in 0...40 { for index in 1..<shape.slices {
                let p = CGFloat(step) / 40, n = CGFloat(shape.slices), a = shape.row(CGFloat(index - 1) / n, at: p).start, b = shape.row(CGFloat(index) / n, at: p).start
                let ahead = switch edge { case .bottom: a.y - b.y; case .left: a.x - b.x; case .right: b.x - a.x }
                precondition(ahead > -0.01, "\(name) \(p) \(index)")
            } }
            precondition(abs((0..<shape.slices).map { shape.crop($0) }.reduce(0) { $0 + $1.width * $1.height } - 1) < 0.0001)
        } } } }
        // No room for a funnel.
        for effect in [Effect.genie, .suck] { precondition(shape(effect, CGRect(x: 0, y: 20, width: 400, height: 60)).effect == .scale) }
    }

    /// Another click turns the flight round. It must be seen at once, wherever it is.
    static func turns() {
        for (edge, tile) in tiles { for effect in Effect.allCases { for start in [0.05, 0.25, 0.5, 0.75, 0.95] as [CGFloat] { for sign in [-1.0, 1] {
            let shape = shape(effect, window, edge, tile), next = min(1, max(0, start + CGFloat(0.05 / effect.duration * sign)))
            let way = zip(points(shape, start), points(shape, next)).map { hypot($0.x - $1.x, $0.y - $1.y) }.max()!
            let change = abs(shape.opacity(at: start) - shape.opacity(at: next))
            precondition(next == 0 || next == 1 || way > 4 || change > 0.08, "\(effect) \(edge) \(start) \(sign): stuck, \(way) points in 50 ms")
        } } } }
    }

    static func proportions() {
        for effect in [Effect.scale, .glide, .windows, .fade] { for window in windows { for step in 0...20 {
            let frame = shape(effect, window, withIcon: false).frame(at: CGFloat(step) / 20)
            precondition(abs(frame.width / frame.height / (window.width / window.height) - 1) < 0.001, "\(effect): not squeezed")
        } } }
        // Morph covers what doesn't fit instead, and is as square as the icon before that shows.
        for window in windows {
            let shape = shape(.morph, window)
            for step in 0...50 {
                let card = shape.morph(at: CGFloat(step) / 50)
                let part = CGSize(width: card.crop.width * window.width, height: card.crop.height * window.height)
                precondition(abs(part.width / part.height / (card.frame.width / card.frame.height) - 1) < 0.001)
                precondition(card.crop.minX >= -0.0001 && card.crop.maxX <= 1.0001 && card.crop.minY >= 0 && card.crop.maxY <= 1.0001)
                precondition(card.radius <= min(card.frame.width, card.frame.height) / 2 + 0.001)
                if window == windows[0], card.icon > 0.3 { precondition(card.frame.width / card.frame.height < 1.1) }
            }
        }
    }

    static func icons() {
        let place = CGRect(x: 100, y: 10, width: 53, height: 53), it = FlightIcon(frame: place, picture: FlightSampleArt.icon(200)!)
        precondition(abs(it.body.minX - 0.1) < 0.011 && abs(it.body.width - 0.8) < 0.021 && abs(it.body.minY - 0.1) < 0.011, "\(it.body)")
        precondition((0.17...0.28).contains(it.roundness), "\(it.roundness)")
        precondition(isNear(it.frame(filling: it.bodyFrame), place, 0.0001))
        // It lands on the icon to the pixel, and stays there while it hands over.
        for (edge, _) in tiles { for p in [FlightShape.landed, 0.97, 1] {
            let card = FlightShape(window: window, tile: place.insetBy(dx: 6, dy: 6), edge: edge, effect: .morph, icon: it).morph(at: p)
            precondition(isNear(it.frame(filling: card.frame), place, 0.0001) && card.icon == 1 && card.opacity == 0)
        } }
        func picture(_ draw: @escaping (NSRect) -> Void) -> CGImage {
            TileIcons.render(NSImage(size: NSSize(width: 100, height: 100), flipped: false) { draw($0); return true }, side: 100, scale: 1, appearance: NSAppearance(named: .aqua)!)!
        }
        precondition(FlightIcon(frame: place, picture: picture { NSColor.red.setFill(); NSBezierPath(ovalIn: $0).fill() }).roundness > 0.45)
        precondition(FlightIcon(frame: place, picture: picture { _ in }).body.width == 1, "an empty picture is no reason to fail")
    }

    static func perspective() {
        // It really meets all four corners.
        let corners = [CGPoint(x: 10, y: 90), CGPoint(x: 220, y: 95), CGPoint(x: 160, y: 20), CGPoint(x: 60, y: 15)]
        let t = FlightDrawing.transform(to: corners, side: 100)
        for (corner, source) in zip(corners, [CGPoint(x: 0, y: 100), CGPoint(x: 100, y: 100), CGPoint(x: 100, y: 0), CGPoint(x: 0, y: 0)]) {
            let w = source.x * t.m14 + source.y * t.m24 + t.m44
            let x = (source.x * t.m11 + source.y * t.m21 + t.m41) / w, y = (source.x * t.m12 + source.y * t.m22 + t.m42) / w
            precondition(abs(x - corner.x) < 0.001 && abs(y - corner.y) < 0.001)
        }
    }

    // MARK: Drawing

    static func drawing() {
        let window = CGRect(x: 80, y: 90, width: 300, height: 200), picture = FlightSampleArt.window(window.size, scale: 1, isDark: false)!
        let plain = CALayer()
        plain.contents = picture
        plain.frame = window
        let original = pixels(plain, inside: window)
        precondition(Set(original).count > 20, "there is a picture to compare with")
        for effect in Effect.allCases {
            let shape = shape(effect, window, .bottom, CGRect(x: 300, y: 10, width: 41, height: 41))
            weak var gone: FlightDrawing?
            autoreleasepool {
                let drawing = FlightDrawing(shape: shape, picture: picture)
                gone = drawing
                // The first frame can't be told from the window. Slices overlap by half a point, which moves a few lines.
                if shape.slices == 1 {
                    let worst = zip(pixels(drawing.layer, inside: window), original).map { abs(Int($0) - Int($1)) }.max()!
                    precondition(worst <= 3, "\(effect): the first frame differs by \(worst)")
                }
                // Where it came from makes no difference.
                for p in [0.05, 0.25, 0.5, 0.75, 0.95] as [CGFloat] {
                    let fresh = FlightDrawing(shape: shape, picture: picture)
                    fresh.show(p)
                    for other in [1, p + 0.04, 0, p - 0.04, p] { drawing.show(other) }
                    precondition(state(fresh.layer) == state(drawing.layer), "\(effect) \(p)")
                }
                precondition((drawing.layer.sublayers![1].sublayers ?? []).count <= 56)
            }
            precondition(gone == nil, "nothing is kept")
        }
    }

    static func state(_ layer: CALayer) -> [String] {
        ["\(layer.transform) \(layer.position) \(layer.bounds) \(layer.opacity) \(layer.contentsRect) \(layer.cornerRadius)"] + (layer.sublayers ?? []).flatMap(state)
    }

    /// Drawn the way the screen is, into memory.
    static func pixels(_ layer: CALayer, inside place: CGRect) -> [UInt8] {
        let width = 480, height = 360, stage = CALayer()
        stage.frame = CGRect(x: 0, y: 0, width: width, height: height)
        stage.addSublayer(layer)
        let kind = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        kind.usage = [.renderTarget, .shaderRead]
        kind.storageMode = .shared
        let device = MTLCreateSystemDefaultDevice()!, queue = device.makeCommandQueue()!, texture = device.makeTexture(descriptor: kind)!
        let renderer = CARenderer(mtlTexture: texture, options: [kCARendererMetalCommandQueue: queue])
        renderer.layer = stage
        renderer.bounds = stage.bounds
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        let wait = queue.makeCommandBuffer()!
        wait.commit()
        wait.waitUntilCompleted()
        renderer.layer = nil
        layer.removeFromSuperlayer()
        // Without the corners, where the shadow shows through.
        let part = place.insetBy(dx: 12, dy: 12)
        var bytes = [UInt8](repeating: 0, count: Int(part.width * part.height) * 4)
        texture.getBytes(&bytes, bytesPerRow: Int(part.width) * 4, from: MTLRegionMake2D(Int(part.minX), Int(part.minY), Int(part.width), Int(part.height)), mipmapLevel: 0)
        return bytes
    }

    // MARK: Choosing

    static func taste() {
        for effect in Effect.allCases {
            let normal = FlightTaste().duration(of: effect)
            precondition(normal <= 0.4 && FlightTaste(speed: -1).duration(of: effect) == normal * 2 && FlightTaste(speed: 5).duration(of: effect) == normal / 2)
        }
        precondition(DockPreferences(store: nil).flight == nil, "like macOS until something else is chosen")
        let isReduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        precondition(FlightTaste(choice: .morph).effect == (isReduced ? .fade : .morph) && FlightTaste().effect == (isReduced ? .fade : FlightTaste.system))
        // As it is saved.
        for choice in [nil, .morph] as [Effect?] { precondition(try! JSONDecoder().decode(Effect?.self, from: JSONEncoder().encode(choice)) == choice) }
    }

    static func samples() {
        for (edge, _) in tiles { for effect in Effect.allCases {
            let view = FlightSampleView(frame: CGRect(x: 0, y: 0, width: 90, height: 64))
            view.show(effect, edge, speed: 0, plays: true)
            precondition(!view.isPlaying && (0.3...0.5).contains(view.progress), "nothing runs outside a window")
        } }
        // There, back, and again.
        let round = [0, 0.12, 0.27, 0.42, 0.7, 0.92, 1.07, 1.3].map { FlightSampleView.progress(after: $0, duration: 0.3) }
        for (value, wanted) in zip(round, [0, 0, 0.5, 1, 1, 0.5, 0, 0]) { precondition(abs(value - wanted) < 0.001, "\(round)") }
        precondition(abs(FlightSampleView.progress(after: 0.27 + 1.5, duration: 0.3) - 0.5) < 0.001)
    }

    /// The main thread's share of a frame, with a window as large as a 4K display.
    static func speed() {
        let window = CGRect(x: 0, y: 60, width: 1920, height: 1080), picture = FlightSampleArt.window(window.size, scale: 2, isDark: false)!
        for effect in Effect.allCases {
            let drawing = FlightDrawing(shape: shape(effect, window), picture: picture), frames = 400, start = CACurrentMediaTime()
            for frame in 0...frames { drawing.show(CGFloat(frame) / CGFloat(frames)) }
            let each = (CACurrentMediaTime() - start) / Double(frames) * 1000
            print(String(format: "  %@: %.3f ms per frame", effect.title, each))
            precondition(each < 2, "a quarter of a frame at 120 Hz, even unoptimized")
        }
    }
}
