import SwiftUI
import UIKit

/// Display modes for leaving the phone on as a clock.
enum DisplayMode: String { case day, night }

/// The blood engine: a band pouring off the top of the screen, drops hanging off the blade tips and rim,
/// splashes that stain, a pool along the bottom, and the hourly flock of bats and crows.
/// All state lives here and is stepped from a Canvas, so none of it triggers SwiftUI updates.
final class FX: ObservableObject {
    static let shared = FX()

    /// Published only so the moon behind the page can fade in while the flock flies.
    @Published private(set) var flockOn = false

    /// Clock face frame in global (screen) coordinates, reported by ClockFace.
    var clockRect: CGRect = .zero { didSet { clockMoved(from: oldValue) } }
    var mode: DisplayMode?
    var handDrips = true

    // MARK: - Particles

    private struct Riv { var x, w, len, max, v, hang, swell: Double; var phase = 0 } // 0 grow, 1 hang, 2 back
    private struct Drop { var x, y, r, vx, vy: Double }
    private struct Part { var x, y, vx, vy, r: Double; var floor: Double?; var pool: Bool }
    private struct Stain { var x, y, size, rot: Double; var sprite: Int; var born: Double }
    private struct Ripple { var x, t, a: Double }
    private struct Crown { var x, y, r, t: Double }
    private struct Tip { var hand: Int?; var deg: Double; var R: Double; var g: Double; var rate: Double; var size: Double }
    private struct Bird { var crow: Bool; var depth, x, y, v, S, ph, fr, wob: Double; var dir: Double }

    private var size: CGSize = .zero
    private var density = 1.0
    private var rivs: [Riv] = []
    private var drops: [Drop] = []
    private var parts: [Part] = []
    private var stains: [Stain] = []
    private var ripples: [Ripple] = []
    private var crowns: [Crown] = []
    private var birds: [Bird] = []
    private var flockStart = 0.0
    private var lastT = 0.0
    private var lastHourKey = ""
    private var lastSecond = -1
    private var angles = [0.0, 0.0, 0.0] // hour, minute, second in degrees
    private let G = 1700.0

    private var tips: [Tip] = [
        Tip(hand: 0, deg: 0, R: 106, g: 0, rate: 0.22, size: 1.15),
        Tip(hand: 1, deg: 0, R: 156, g: 0.5, rate: 0.32, size: 1),
        Tip(hand: 2, deg: 0, R: 164, g: 0.2, rate: 0.5, size: 0.7),
        Tip(hand: nil, deg: 158, R: 182, g: 0.3, rate: 0.18, size: 1),
        Tip(hand: nil, deg: 176, R: 186, g: 0.7, rate: 0.26, size: 1.2),
        Tip(hand: nil, deg: 194, R: 186, g: 0.1, rate: 0.2, size: 1.1),
        Tip(hand: nil, deg: 212, R: 182, g: 0.5, rate: 0.15, size: 0.9),
    ]

    /// Called once a minute boundary passes, and on the hour.
    var onHour: (() -> Void)?

    // MARK: - Geometry

    private struct Geom { let cx, cy, s: Double; let vis: Bool }
    private var geom: Geom? {
        guard clockRect.width > 0 else { return nil }
        let s = clockRect.width / 500
        return Geom(cx: clockRect.midX, cy: clockRect.midY, s: s,
                    vis: clockRect.maxY > -40 && clockRect.minY < size.height + 40)
    }
    private func tipPoint(_ g: Geom, _ radius: Double, _ deg: Double) -> CGPoint {
        let a = deg * .pi / 180
        return CGPoint(x: g.cx + radius * g.s * sin(a), y: g.cy - radius * g.s * cos(a))
    }

    // Stains belong to the page, so they scroll with the clock.
    private func clockMoved(from old: CGRect) {
        guard old.width > 0, abs(old.width - clockRect.width) < 1 else { return }
        let dy = clockRect.minY - old.minY
        guard dy != 0 else { return }
        for i in stains.indices { stains[i].y += dy }
    }

    private func bandY(_ x: Double, _ t: Double) -> Double {
        13 + sin(x * 0.021 + t * 0.4) * 3 + sin(x * 0.057 - t * 0.7) * 1.8 + sin(x * 0.13 + t * 0.2) * 1.1
    }
    private var poolBase: Double { mode == nil ? 26 : 38 }
    private func poolY(_ x: Double, _ t: Double) -> Double {
        var y = poolBase + sin(x * 0.03 + t * 0.9) * 1.6 + sin(x * 0.011 - t * 0.5) * 2.2
        for r in ripples {
            let dx = x - r.x, age = t - r.t
            y += r.a * exp(-age * 2.2) * cos(dx * 0.12 - age * 9) * exp(-abs(dx) / 70)
        }
        return size.height - y
    }

    // MARK: - Setup

    private func resize(_ s: CGSize) {
        size = s
        let n = max(7, Int((s.width / 46 * density).rounded()))
        rivs = (0..<n).map { i in newRiv((Double(i) + .random(in: 0.15...0.85)) / Double(n) * s.width, scatter: true) }
    }
    private func newRiv(_ x: Double, scatter: Bool) -> Riv {
        let max = Double.random(in: 18...110) * (Double.random(in: 0...1) < 0.15 ? 2.2 : 1)
        return Riv(x: x, w: .random(in: 2.4...5.5), len: scatter ? .random(in: 0...max) : 2, max: max, v: .random(in: 5...16), hang: 0, swell: 0)
    }
    func setDensity(_ d: Double) { density = d; if size.width > 0 { resize(size) } }

    // MARK: - Events

    private func addDrop(_ x: Double, _ y: Double, _ r: Double, vx: Double = 0, vy: Double = 30) {
        if drops.count < 90 { drops.append(Drop(x: x, y: y, r: r, vx: vx, vy: vy)) }
    }

    func spray(hand: Int, power: Double) {
        guard let g = geom, g.vis, let t = tips.first(where: { $0.hand == hand }) else { return }
        let deg = angles[hand], a = deg * .pi / 180
        let p = tipPoint(g, t.R, deg)
        for _ in 0..<Int(14 * power) {
            let sp = Double.random(in: 180...520) * power, spread = Double.random(in: -0.35...0.35)
            addDrop(p.x, p.y, .random(in: 0.9...2.6) * max(g.s * 1.16, 0.6),
                    vx: cos(a + spread) * sp, vy: sin(a + spread) * sp - .random(in: 40...160))
        }
    }
    func sprayAll() { for h in 0..<3 { spray(hand: h, power: 1.4) } }

    func summon(crowsOnly: Bool = false) {
        guard size.width > 0 else { return }
        let dir: Double = Bool.random() ? 1 : -1, scale = min(1.6, max(0.8, size.width / 420))
        var list: [Bird] = []
        func add(_ crow: Bool, _ n: Int) {
            for _ in 0..<n {
                let depth = Double.random(in: 0.45...1)
                list.append(Bird(crow: crow, depth: depth,
                                 x: dir > 0 ? -Double.random(in: 40...(size.width * 0.9)) : size.width + Double.random(in: 40...(size.width * 0.9)),
                                 y: size.height * .random(in: 0.1...0.72),
                                 v: (crow ? Double.random(in: 120...190) : .random(in: 150...250)) * (0.6 + depth * 0.5) * scale,
                                 S: (crow ? 44 : 30) * depth * scale,
                                 ph: .random(in: 0...7), fr: crow ? .random(in: 7...9) : .random(in: 15...19),
                                 wob: .random(in: 0...7), dir: dir))
            }
        }
        if crowsOnly { add(true, 9) } else { add(true, 6); add(false, 11) }
        birds = list.sorted { $0.depth < $1.depth }
        flockStart = lastT
        setFlock(true)
    }
    private func setFlock(_ on: Bool) {
        guard on != flockOn else { return }
        DispatchQueue.main.async { withAnimation(.easeInOut(duration: 1.6)) { self.flockOn = on } }
    }

    private func stain(_ x: Double, _ y: Double, _ size: Double, _ t: Double) {
        stains.append(Stain(x: x, y: y, size: size, rot: .random(in: 0...(2 * .pi)), sprite: .random(in: 0..<Sprites.splats.count), born: t))
        if stains.count > 260 { stains.removeFirst(stains.count - 260) }
    }
    private func splash(_ x: Double, _ y: Double, _ r: Double, pool: Bool, _ t: Double) {
        let n = Int(Double(min(16, max(3, Int(3 + r * 2.6)))) * (mode == .night ? 0.5 : 1))
        for _ in 0..<n where parts.count < 420 {
            let a = -Double.pi / 2 + .random(in: -1.25...1.25), sp = Double.random(in: 90...330) * (r / 3).squareRoot()
            parts.append(Part(x: x, y: y - 1, vx: cos(a) * sp, vy: sin(a) * sp, r: .random(in: 0.6...1.6) * (r / 2.5).squareRoot(),
                              floor: pool ? nil : y + .random(in: 1...14), pool: pool))
        }
        crowns.append(Crown(x: x, y: y, r: r, t: t))
        if pool { ripples.append(Ripple(x: x, t: t, a: min(5, max(1, r * 0.9)))) } else { stain(x, y + 2, r * .random(in: 6...10), t) }
        if ripples.count > 24 { ripples.removeFirst() }
    }

    private enum Surface { case clock, ledge, pool }
    private func hit(_ x: Double, _ py: Double, _ y: Double, _ t: Double) -> (Double, Surface)? {
        if let g = geom, g.vis {
            let dx = x - g.cx, R = 196 * g.s, r2 = 171 * g.s
            if abs(dx) < R { let top = g.cy - (R * R - dx * dx).squareRoot(); if py < top && y >= top { return (top, .clock) } }
            if abs(dx) < r2 {
                let hh = (r2 * r2 - dx * dx).squareRoot(), bot = g.cy + hh
                if py > g.cy - hh && py < bot && y >= bot { return (bot, .ledge) }
            }
        }
        let p = poolY(x, t)
        return y >= p ? (p, .pool) : nil
    }

    // MARK: - Frame

    func frame(_ ctx: inout GraphicsContext, size s: CGSize, date: Date, still: Bool) {
        if s != size { resize(s) }
        let t = date.timeIntervalSinceReferenceDate
        let dt = lastT > 0 ? min(0.05, max(0, t - lastT)) : 0.016
        lastT = t
        updateAngles(date)
        if !still { step(t, dt) }
        draw(&ctx, t, dt)
    }

    private func updateAngles(_ date: Date) {
        let c = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let sec = c.second ?? 0
        let s = Double(sec) + (mode == .night ? 0 : Double(c.nanosecond ?? 0) / 1e9)
        let m = Double(c.minute ?? 0) + s / 60, h = Double((c.hour ?? 0) % 12) + m / 60
        angles = [h * 30, m * 6, s * 6]
        if sec != lastSecond {
            if sec == 0 && lastSecond == 59 { spray(hand: 2, power: 1) }
            lastSecond = sec
            if c.minute == 0 && sec < 30 {
                let key = "\(Calendar.current.component(.day, from: date))-\(c.hour ?? 0)"
                if key != lastHourKey {
                    lastHourKey = key
                    summon(); sprayAll()
                    onHour?()
                }
            }
        }
    }

    private func step(_ t: Double, _ dt: Double) {
        let W = size.width
        for i in rivs.indices {
            var r = rivs[i]
            switch r.phase {
            case 0:
                r.len += r.v * (1 - r.len / (r.max * 1.6)) * dt * 2.2
                if r.len >= r.max { r.phase = 1; r.hang = .random(in: 0.3...1.4) }
            case 1:
                r.swell = min(1, r.swell + dt * 1.5); r.hang -= dt
                if r.hang <= 0 { addDrop(r.x, bandY(r.x, t) + r.len, r.w * (0.9 + r.swell * 0.5)); r.swell = 0; r.phase = 2 }
            default:
                r.len -= dt * 40
                if r.len < r.max * 0.45 {
                    if Double.random(in: 0...1) < 0.25 { r = newRiv(min(W - 4, max(4, r.x + .random(in: -20...20))), scatter: false) }
                    else { r.phase = 0; r.max = .random(in: 18...110) * (Double.random(in: 0...1) < 0.15 ? 2.2 : 1); r.v = .random(in: 5...16) }
                }
            }
            rivs[i] = r
        }
        if let g = geom, g.vis {
            let rateK = mode == .night ? 0.5 : 1.0
            for i in tips.indices {
                if tips[i].hand != nil && !handDrips { continue }
                tips[i].g += tips[i].rate * dt * rateK * .random(in: 0.6...1.4)
                if tips[i].g >= 1 {
                    let deg = tips[i].hand.map { angles[$0] } ?? tips[i].deg
                    let p = tipPoint(g, tips[i].R, deg), k = max(g.s * 1.16, 0.55) * tips[i].size
                    addDrop(p.x, p.y + 8.5 * k, 3.7 * k * 0.8, vy: 20)
                    tips[i].g = 0
                    tips[i].rate = .random(in: 0.15...0.55) * (tips[i].hand == 2 ? 1.4 : 1)
                }
            }
        }
        var i = drops.count - 1
        while i >= 0 {
            var d = drops[i]; let py = d.y
            d.vy += G * dt; d.x += d.vx * dt; d.y += d.vy * dt; d.vx *= 0.995
            if let h = hit(d.x, py, d.y, t) { splash(d.x, h.0, d.r, pool: h.1 == .pool, t); drops.remove(at: i) }
            else if d.y > size.height + 40 || d.x < -40 || d.x > W + 40 { drops.remove(at: i) }
            else { drops[i] = d }
            i -= 1
        }
        i = parts.count - 1
        while i >= 0 {
            var p = parts[i]
            p.vy += G * dt; p.x += p.vx * dt; p.y += p.vy * dt
            let floor = p.floor ?? poolY(p.x, t)
            if p.vy > 0 && p.y >= floor {
                if !p.pool && Bool.random() { stain(p.x, p.y, p.r * .random(in: 4...7), t) }
                parts.remove(at: i)
            } else if p.y > size.height + 20 { parts.remove(at: i) }
            else { parts[i] = p }
            i -= 1
        }
        // stains dry and fade over about 2 minutes
        stains.removeAll { t - $0.born > 120 }
        crowns.removeAll { t - $0.t > 0.18 }
    }

    private func draw(_ ctx: inout GraphicsContext, _ t: Double, _ dt: Double) {
        let W = size.width, H = size.height
        let drop = ctx.resolve(Image(uiImage: Sprites.drop))

        // stains first, under everything else
        let splats = Sprites.splats.map { ctx.resolve(Image(uiImage: $0)) }
        for s in stains {
            let fade = 1 - min(1, max(0, (t - s.born - 30) / 90))
            var c = ctx
            c.opacity = 0.9 * fade
            c.translateBy(x: s.x, y: s.y); c.rotate(by: .radians(s.rot))
            c.draw(splats[s.sprite], in: CGRect(x: -s.size / 2, y: -s.size / 2, width: s.size, height: s.size))
        }

        // the band across the top
        var band = Path()
        band.move(to: .zero)
        for x in stride(from: 0.0, through: W + 6, by: 6) { band.addLine(to: CGPoint(x: x, y: bandY(x, t))) }
        band.addLine(to: CGPoint(x: W, y: 0)); band.closeSubpath()
        ctx.fill(band, with: .linearGradient(Gradient(stops: [.init(color: Color(hex: 0x2A0003), location: 0), .init(color: Color(hex: 0x8C0911), location: 0.6), .init(color: Color(hex: 0xB8121C), location: 1)]),
                                             startPoint: .zero, endPoint: CGPoint(x: 0, y: 20)))

        // rivulets hanging from it
        let rivGrad = Gradient(stops: [.init(color: Color(hex: 0x4A0207), location: 0), .init(color: Color(hex: 0xC01520), location: 0.35),
                                       .init(color: Color(hex: 0x9E0B12), location: 0.6), .init(color: Color(hex: 0x3A0105), location: 1)])
        for r in rivs {
            let top = bandY(r.x, t) - 2, end = top + r.len, w = r.w, bulb = w * (0.95 + r.swell * 0.6)
            var p = Path()
            p.move(to: CGPoint(x: r.x - w * 1.8, y: top - 2))
            p.addQuadCurve(to: CGPoint(x: r.x - w * 0.55, y: max(top + 4, end - bulb)), control: CGPoint(x: r.x - w * 0.7, y: top + 4))
            p.addArc(center: CGPoint(x: r.x, y: end), radius: bulb, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            p.addLine(to: CGPoint(x: r.x + w * 0.55, y: max(top + 4, end - bulb)))
            p.addQuadCurve(to: CGPoint(x: r.x + w * 1.8, y: top - 2), control: CGPoint(x: r.x + w * 0.7, y: top + 4))
            p.closeSubpath()
            ctx.fill(p, with: .linearGradient(rivGrad, startPoint: CGPoint(x: r.x - w, y: 0), endPoint: CGPoint(x: r.x + w, y: 0)))
            ctx.fill(Path(ellipseIn: CGRect(x: r.x - bulb * 0.56, y: end - bulb * 0.54, width: bulb * 0.36, height: bulb * 0.68)),
                     with: .color(Color(red: 1, green: 0.78, blue: 0.78).opacity(0.5)))
        }
        var gloss = Path()
        for x in stride(from: 0.0, through: W, by: 8) {
            let pt = CGPoint(x: x, y: bandY(x, t) - 3)
            x == 0 ? gloss.move(to: pt) : gloss.addLine(to: pt)
        }
        ctx.stroke(gloss, with: .color(Color(red: 1, green: 0.55, blue: 0.55).opacity(0.22)), lineWidth: 1.2)

        // drops hanging off the blade tips and the rim
        if let g = geom, g.vis {
            for p in tips {
                if p.hand != nil && !handDrips { continue }
                let deg = p.hand.map { angles[$0] } ?? p.deg
                let pt = tipPoint(g, p.R, deg)
                let k = max(g.s * 1.16, 0.55) * p.size, r = (1.1 + p.g * 2.6) * k, hang = (1.5 + p.g * 7) * k
                var neck = Path(); neck.move(to: pt); neck.addLine(to: CGPoint(x: pt.x, y: pt.y + hang))
                ctx.stroke(neck, with: .color(Color(hex: 0x8A0810)), style: StrokeStyle(lineWidth: max(0.8, r * 0.55), lineCap: .round))
                ctx.draw(drop, in: CGRect(x: pt.x - r * 1.45, y: pt.y + hang - r * 3, width: r * 2.9, height: r * 4.35))
            }
        }

        // falling drops, stretched by speed
        for d in drops {
            let st = 1 + min(hypot(d.vx, d.vy) / 900, 1.3), w = d.r * 2.9 / st.squareRoot(), h = d.r * 4.35 * st
            var c = ctx
            c.translateBy(x: d.x, y: d.y)
            if d.vx != 0 { c.rotate(by: .radians(atan2(d.vy, d.vx) - .pi / 2)) }
            c.draw(drop, in: CGRect(x: -w / 2, y: -h * 0.7, width: w, height: h))
        }
        // splash particles
        var dots = Path()
        for p in parts { dots.addEllipse(in: CGRect(x: p.x - p.r, y: p.y - p.r, width: p.r * 2, height: p.r * 2)) }
        ctx.fill(dots, with: .color(Color(hex: 0xB0101A)))
        for c in crowns {
            let k = (t - c.t) / 0.18, rr = c.r * (2 + k * 4)
            var arc = Path()
            arc.addArc(center: .zero, radius: rr, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            var cc = ctx
            cc.translateBy(x: c.x, y: c.y); cc.scaleBy(x: 1, y: 0.35)
            cc.stroke(arc, with: .color(Color(red: 0.78, green: 0.08, blue: 0.12).opacity(0.7 * (1 - k))), lineWidth: c.r * 0.6)
        }

        // the pool along the bottom
        var pool = Path()
        pool.move(to: CGPoint(x: 0, y: H))
        for x in stride(from: 0.0, through: W + 6, by: 6) { pool.addLine(to: CGPoint(x: x, y: poolY(x, t))) }
        pool.addLine(to: CGPoint(x: W, y: H)); pool.closeSubpath()
        ctx.fill(pool, with: .linearGradient(Gradient(stops: [.init(color: Color(hex: 0xB8121C), location: 0), .init(color: Color(hex: 0x7A060D), location: 0.25), .init(color: Color(hex: 0x1E0002), location: 1)]),
                                             startPoint: CGPoint(x: 0, y: H - poolBase - 6), endPoint: CGPoint(x: 0, y: H)))
        var surf = Path()
        for x in stride(from: 0.0, through: W, by: 8) {
            let pt = CGPoint(x: x, y: poolY(x, t) + 2)
            x == 0 ? surf.move(to: pt) : surf.addLine(to: pt)
        }
        ctx.stroke(surf, with: .color(Color(red: 1, green: 0.63, blue: 0.63).opacity(0.28)), lineWidth: 1.2)

        if !birds.isEmpty { drawFlock(&ctx, t, dt) }
    }

    // MARK: - Flock

    private func drawFlock(_ ctx: inout GraphicsContext, _ t: Double, _ dt: Double) {
        var alive = 0
        for i in birds.indices {
            var b = birds[i]
            b.ph += b.fr * dt; b.x += b.v * b.dir * dt
            if b.crow { b.y += sin(b.ph * 0.5) * 6 * dt }
            else { b.wob += dt * .random(in: 2...5); b.y += sin(b.wob) * 40 * dt + sin(b.wob * 2.3) * 22 * dt }
            birds[i] = b
            if (b.dir > 0 && b.x < size.width + 80) || (b.dir < 0 && b.x > -80) { alive += 1 }
            let path = b.crow ? crowPath(b) : batPath(b)
            // black silhouettes rim-lit by the blood moon
            ctx.drawLayer { l in
                l.addFilter(.shadow(color: Color(red: 0.9, green: 0.16, blue: 0.2).opacity(0.55 + 0.4 * b.depth), radius: 2 + 3 * b.depth))
                l.fill(path, with: .color(b.depth > 0.75 ? Color(hex: 0x020001) : Color(hex: 0x14070A)))
            }
        }
        if alive == 0 || t - flockStart > 18 { birds = []; setFlock(false) }
    }

    private func batPath(_ b: Bird) -> Path {
        let L = sin(b.ph)
        var p = Path()
        for sx in [1.0, -1.0] {
            func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * sx, y: y) }
            p.move(to: P(0.08, -0.12))
            p.addQuadCurve(to: P(0.45, -0.32 - 0.38 * L), control: P(0.25, -0.3 - 0.25 * L))
            p.addLine(to: P(1, -0.12 - 0.6 * L))
            p.addQuadCurve(to: P(0.76, 0.12 - 0.4 * L), control: P(0.86, -0.02 - 0.5 * L))
            p.addQuadCurve(to: P(0.52, 0.16 - 0.22 * L), control: P(0.63, 0.02 - 0.3 * L))
            p.addQuadCurve(to: P(0.1, 0.2), control: P(0.3, 0.06 - 0.1 * L))
            p.closeSubpath()
        }
        p.addEllipse(in: CGRect(x: -0.13, y: -0.26, width: 0.26, height: 0.56))
        p.addEllipse(in: CGRect(x: -0.1, y: -0.4, width: 0.2, height: 0.2))
        p.move(to: CGPoint(x: -0.09, y: -0.34)); p.addLine(to: CGPoint(x: -0.12, y: -0.52)); p.addLine(to: CGPoint(x: -0.02, y: -0.38)); p.closeSubpath()
        p.move(to: CGPoint(x: 0.09, y: -0.34)); p.addLine(to: CGPoint(x: 0.12, y: -0.52)); p.addLine(to: CGPoint(x: 0.02, y: -0.38)); p.closeSubpath()
        return p.applying(CGAffineTransform(translationX: b.x, y: b.y).scaledBy(x: b.S, y: b.S))
    }

    private func crowPath(_ b: Bird) -> Path {
        let L = 0.2 + sin(b.ph) * 0.8
        var p = Path()
        p.move(to: CGPoint(x: 0.64, y: -0.02))
        p.addQuadCurve(to: CGPoint(x: 0.4, y: -0.14), control: CGPoint(x: 0.52, y: -0.11))
        p.addQuadCurve(to: CGPoint(x: 0, y: -0.09), control: CGPoint(x: 0.2, y: -0.13))
        p.addQuadCurve(to: CGPoint(x: -0.34, y: -0.05), control: CGPoint(x: -0.2, y: -0.06))
        p.addLine(to: CGPoint(x: -0.64, y: -0.11)); p.addLine(to: CGPoint(x: -0.7, y: 0)); p.addLine(to: CGPoint(x: -0.62, y: 0.08))
        p.addLine(to: CGPoint(x: -0.32, y: 0.07))
        p.addQuadCurve(to: CGPoint(x: 0.28, y: 0.09), control: CGPoint(x: 0, y: 0.13))
        p.addQuadCurve(to: CGPoint(x: 0.5, y: 0), control: CGPoint(x: 0.42, y: 0.05))
        p.closeSubpath()
        let F: [(Double, Double)] = [(-0.16, -0.9), (-0.2, -0.8), (-0.25, -0.9), (-0.28, -0.77), (-0.34, -0.84), (-0.36, -0.7), (-0.43, -0.74), (-0.43, -0.6), (-0.48, -0.6)]
        for (o, l) in [(0.06, L * 0.85), (0, L)] {
            p.move(to: CGPoint(x: 0.14 + o, y: -0.08))
            p.addQuadCurve(to: CGPoint(x: -0.14 + o, y: -0.88 * l), control: CGPoint(x: 0.12 + o, y: -0.55 * l))
            for (x, y) in F { p.addLine(to: CGPoint(x: x + o, y: y * l)) }
            p.addQuadCurve(to: CGPoint(x: -0.14 + o, y: -0.05), control: CGPoint(x: -0.32 + o, y: -0.28 * l))
            p.closeSubpath()
        }
        let tilt = -0.05 * cos(b.ph)
        return p.applying(CGAffineTransform(translationX: b.x, y: b.y).scaledBy(x: b.S * b.dir, y: b.S).rotated(by: tilt))
    }
}

/// Pre-rendered drop and splatter sprites.
enum Sprites {
    static let drop: UIImage = {
        let r: CGFloat = 22, size = CGSize(width: 64, height: 96)
        return UIGraphicsImageRenderer(size: size).image { c in
            let g = c.cgContext, cx = size.width / 2, cy: CGFloat = 66
            let p = UIBezierPath()
            p.move(to: CGPoint(x: cx, y: cy - r * 2.7))
            p.addCurve(to: CGPoint(x: cx + r, y: cy), controlPoint1: CGPoint(x: cx + r * 0.35, y: cy - r * 1.6), controlPoint2: CGPoint(x: cx + r, y: cy - r * 0.9))
            p.addArc(withCenter: CGPoint(x: cx, y: cy), radius: r, startAngle: 0, endAngle: .pi, clockwise: true)
            p.addCurve(to: CGPoint(x: cx, y: cy - r * 2.7), controlPoint1: CGPoint(x: cx - r, y: cy - r * 0.9), controlPoint2: CGPoint(x: cx - r * 0.35, y: cy - r * 1.6))
            p.close()
            g.saveGState(); p.addClip()
            let cols = [UIColor(rgb: 0xEF2B35), UIColor(rgb: 0xA80C16), UIColor(rgb: 0x5A0309), UIColor(rgb: 0x2A0103)].map(\.cgColor) as CFArray
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.45, 0.85, 1])!
            g.drawRadialGradient(grad, startCenter: CGPoint(x: cx - r * 0.3, y: cy - r * 0.1), startRadius: 2, endCenter: CGPoint(x: cx, y: cy), endRadius: r * 1.3, options: [.drawsAfterEndLocation])
            g.restoreGState()
            UIColor(white: 1, alpha: 0.8).setFill()
            g.saveGState(); g.translateBy(x: cx - r * 0.38, y: cy - r * 0.3); g.rotate(by: -0.3)
            UIBezierPath(ovalIn: CGRect(x: -r * 0.16, y: -r * 0.3, width: r * 0.32, height: r * 0.6)).fill()
            g.restoreGState()
        }
    }()

    static let splats: [UIImage] = (0..<7).map { _ in
        let size = CGSize(width: 128, height: 128), C: CGFloat = 64, R = CGFloat.random(in: 16...24)
        return UIGraphicsImageRenderer(size: size).image { c in
            let g = c.cgContext
            func blob(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ col: UIColor) {
                let p = UIBezierPath()
                for i in 0...16 {
                    let t = CGFloat(i) / 16 * 2 * .pi, rr = r * .random(in: 0.7...1.2)
                    let pt = CGPoint(x: x + cos(t) * rr, y: y + sin(t) * rr)
                    i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                }
                p.close(); col.setFill(); p.fill()
            }
            let ray = UIColor(red: 100 / 255, green: 3 / 255, blue: 8 / 255, alpha: 0.9)
            for _ in 0..<Int.random(in: 5...10) {
                let a = CGFloat.random(in: 0...(2 * .pi)), len = CGFloat.random(in: (R * 0.9)...(C - 6)), w0 = CGFloat.random(in: 2...5)
                let p = UIBezierPath()
                p.move(to: CGPoint(x: C + cos(a + 0.5) * w0, y: C + sin(a + 0.5) * w0))
                p.addLine(to: CGPoint(x: C + cos(a) * len, y: C + sin(a) * len))
                p.addLine(to: CGPoint(x: C + cos(a - 0.5) * w0, y: C + sin(a - 0.5) * w0))
                ray.setFill(); p.fill()
                let d = CGFloat.random(in: 1.5...4)
                UIBezierPath(ovalIn: CGRect(x: C + cos(a) * len - d, y: C + sin(a) * len - d, width: d * 2, height: d * 2)).fill()
            }
            for _ in 0..<12 {
                let a = CGFloat.random(in: 0...(2 * .pi)), d = CGFloat.random(in: R...(C - 4)), s = CGFloat.random(in: 0.8...3)
                UIColor(red: 120 / 255, green: 5 / 255, blue: 10 / 255, alpha: 0.85).setFill()
                UIBezierPath(ovalIn: CGRect(x: C + cos(a) * d - s, y: C + sin(a) * d - s, width: s * 2, height: s * 2)).fill()
            }
            blob(C, C, R, UIColor(red: 70 / 255, green: 1 / 255, blue: 5 / 255, alpha: 0.95))
            blob(C - 1, C - 1, R * 0.82, UIColor(red: 140 / 255, green: 8 / 255, blue: 15 / 255, alpha: 0.92))
            g.saveGState(); g.translateBy(x: C - R * 0.3, y: C - R * 0.35); g.rotate(by: -0.5)
            UIColor(red: 1, green: 0.75, blue: 0.75, alpha: 0.22).setFill()
            UIBezierPath(ovalIn: CGRect(x: -R * 0.3, y: -R * 0.14, width: R * 0.6, height: R * 0.28)).fill()
            g.restoreGState()
        }
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// Full-screen overlay that draws the blood engine. Frame rate drops on the nightstand.
struct BloodFXView: View {
    @ObservedObject private var fx = FX.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var mode: DisplayMode?
    var ringing = false

    private var fps: Double {
        switch mode {
        case .night: return fx.flockOn || ringing ? 30 : 12
        case .day: return 30
        case nil: return 60
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1 / fps)) { tl in
            Canvas { ctx, size in
                FX.shared.frame(&ctx, size: size, date: tl.date, still: reduceMotion)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The red moon that rises behind the page while the flock flies.
struct BloodMoon: View {
    @ObservedObject private var fx = FX.shared
    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height) * 0.9
            RadialGradient(stops: [.init(color: Color(red: 0.84, green: 0.2, blue: 0.18).opacity(0.75), location: 0),
                                   .init(color: Color(red: 0.84, green: 0.2, blue: 0.18).opacity(0.75), location: 0.15),
                                   .init(color: Color(red: 0.59, green: 0.05, blue: 0.08).opacity(0.4), location: 0.17),
                                   .init(color: Color(red: 0.43, green: 0.02, blue: 0.05).opacity(0.16), location: 0.42),
                                   .init(color: .clear, location: 0.7)],
                           center: .center, startRadius: 0, endRadius: d / 2)
                .frame(width: d, height: d)
                .position(x: geo.size.width - d * 0.5 + d * 0.24, y: d * 0.5 - d * 0.16)
        }
        .opacity(fx.flockOn ? 1 : 0)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
