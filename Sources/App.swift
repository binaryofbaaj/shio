import Foundation

typealias RGB = (Double, Double, Double)
private func hm(_ d: Date) -> String { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d) }
private func span(_ s: Double) -> String {
    let m = Int((s / 60).rounded())
    return m < 60 ? "\(m) min" : "\(m / 60) h \(String(format: "%02d", m % 60)) m"
}

private func sunAltitude(_ date: Date, _ p: Place) -> Double {
    let s = Planets.sunPosition(date)
    return Observer(latitude: p.latitude, longitude: p.longitude, date: date).horizontal(ra: s.ra, dec: s.dec).alt
}

private func skyColours(_ sunAlt: Double) -> (RGB, RGB) {
    switch sunAlt {
    case ..<(-12): return ((8, 10, 24), (26, 32, 56))
    case ..<(-4): return (mix3((8, 10, 24), (40, 52, 110), (sunAlt + 12) / 8), mix3((26, 32, 56), (110, 104, 150), (sunAlt + 12) / 8))
    case ..<6: return (mix3((40, 52, 110), (96, 140, 200), (sunAlt + 4) / 10), mix3((226, 150, 120), (240, 200, 160), (sunAlt + 4) / 10))
    default: return ((92, 150, 214), (200, 222, 238))
    }
}

private func compose(w: Int, h: Int, place: Place, tides: Tides, now: Date, t: Double, live: Bool) -> Canvas {
    var c = Canvas(w, h)
    let panel = 9, sceneH = max(10, h - panel)
    let sun = sunAltitude(now, place), night = sun < -6
    let (skyTop, skyLow) = skyColours(sun)
    let dark: Double = sun > 6 ? 1 : sun > -4 ? 0.75 : sun > -10 ? 0.45 : 0.28

    // The day's range sets the scale, so a big spring tide looks big.
    let lo = (tides.levels.min() ?? -1) - 0.15, hi = (tides.levels.max() ?? 1) + 0.15
    let level = tides.level(at: now)
    let highRow = Double(sceneH) * 0.42, lowRow = Double(sceneH) * 0.78
    func row(_ l: Double) -> Double { lowRow - (l - lo) / max(0.1, hi - lo) * (lowRow - highRow) }
    let waterY = row(level)
    // The shore: dunes on the left, a long beach sloping down under the sea.
    func groundY(_ x: Int) -> Double {
        let u = Double(x) / Double(w)
        let dune = u < 0.16 ? Double(sceneH) * 0.34 + sin(u * 40) * 0.8 : 0
        let beach = Double(sceneH) * 0.36 + (u - 0.16) * Double(sceneH) * 0.85
        return u < 0.16 ? dune : min(Double(sceneH) + 2, beach + fbm(u * 30, 1, 3, octaves: 2) * 0.6)
    }
    let reach = row(tides.levels.max() ?? level) // the highest tide in the window: the strandline
    let recent = (0...24).map { tides.level(at: now.addingTimeInterval(-Double($0) * 1800)) }.max() ?? level
    let wetY = row(recent)

    for y in 0..<sceneH { for x in 0..<w {
        let g = groundY(x)
        let surface = waterY + sin(Double(x) * 0.35 - t * 1.8) * min(0.9, tides.waves * 0.6)
        if Double(y) >= g { // sand, dune or seabed
            let underwater = g > surface // only the seabed under open water
            var sand: RGB = Double(x) < Double(w) * 0.16 ? (196, 178, 132) : Double(y) > wetY - 0.5 ? (150, 132, 98) : (214, 196, 150)
            if underwater { sand = mix3(sand, (40, 70, 86), 0.7) }
            c.sky(x, y, (sand.0 * dark, sand.1 * dark, sand.2 * dark))
            if !underwater && hash(x, y, 4) > 0.92 { c.put(x, y, ".", 137) }
            if Double(x) < Double(w) * 0.16 && Int(g) == y && hash(x, 1, 5) > 0.5 { c.put(x, y, hash(x, 2, 6) > 0.5 ? "\\" : "/", 107) } // dune grass
        } else if Double(y) > surface { // the sea
            let depth = (Double(y) - surface) / Double(sceneH)
            let sea: RGB = mix3(mix3(skyLow, (52, 104, 132), 0.6), (14, 40, 64), min(1, depth * 3))
            c.sky(x, y, (sea.0 * dark, sea.1 * dark, sea.2 * dark))
            if Int(surface) + 1 == y && Int(t * 3 + Double(x)) % 5 == 0 { c.put(x, y, "~", night ? 60 : 153) }
        } else { // sky
            c.sky(x, y, mix3(skyTop, skyLow, pow(Double(y) / (Double(sceneH) * 0.6), 1.2)))
        }
    }}
    // foam where the water meets the sand
    for x in 1..<w {
        let g = groundY(x), surface = waterY + sin(Double(x) * 0.35 - t * 1.8) * min(0.9, tides.waves * 0.6)
        if abs(g - surface) < 1.2 && g > surface - 1 { c.put(x, Int(surface), "°", 255); c.put(x - 1, Int(surface), "~", 252) }
    }
    // the strandline: seaweed where the highest tide reached
    for x in 0..<w where abs(groundY(x) - reach) < 0.6 && hash(x, 9, 7) > 0.5 { c.put(x, Int(groundY(x)), "~", 58) }

    // a pier, and a boat that rides the water
    let pierX = Int(Double(w) * 0.68), deck = Int(highRow) - 2
    for x in (pierX - 10)..<(pierX + 12) where x >= 0 && x < w { c.put(x, deck, "=", 94) }
    for px in [pierX - 8, pierX - 1, pierX + 6] { for y in (deck + 1)..<sceneH where Double(y) < groundY(px) + 0.5 { c.put(px, y, "|", 94) } }
    let bx = Int(Double(w) * 0.84), by = Int(waterY + sin(t * 1.2) * 0.4) - 1
    if Double(by) < groundY(bx) - 1 {
        for (i, row) in [" |\\", " |_\\", "\\___/"].enumerated() { c.text(bx, by - 2 + i, row, i == 2 ? 137 : 253) }
    }
    // gulls
    for k in 0..<3 {
        let x = Int((Double(k) * 37 + t * (2.5 + Double(k))).truncatingRemainder(dividingBy: Double(w)))
        if !night { c.text(x, 2 + k * 2 + Int(sin(t + Double(k)) * 0.8), Int(t * 2 + Double(k)) % 2 == 0 ? "v" : "-", 240) }
    }

    // the Moon and its pull
    let moon = Sky(now), obs = Observer(latitude: place.latitude, longitude: place.longitude, date: now)
    let mh = obs.horizontal(ra: moon.ra, dec: moon.dec)
    if mh.alt > 0 {
        var off = mh.az - 180; if off > 180 { off -= 360 }; if off < -180 { off += 360 }
        let mx = max(3, min(w - 4, Int(Double(w) / 2 + off / 180 * Double(w)))), my = max(1, Int((1 - mh.alt / 90) * highRow * 0.7))
        c.text(mx - 1, my, moon.illumination > 0.6 ? "(@)" : moon.waxing ? " @)" : "(@ ", 230)
        for y in (my + 1)..<Int(waterY) where y % 2 == 0 && y < sceneH { c.put(mx, y, ":", night ? 60 : 110) }
    }

    // ---------------------------------------------------------------- the panel
    var y = sceneH + 1
    let turns = tides.turns
    let next = turns.first { $0.time > now }
    let rising = tides.level(at: now.addingTimeInterval(600)) > level
    var headline = String(format: "%@ %@  ·  %+.2f m", rising ? "↑" : "↓", rising ? "rising" : "falling", level)
    if let n = next { headline += "  ·  \(n.high ? "high" : "low") tide in \(span(n.time.timeIntervalSince(now)))  (\(hm(n.time)), \(String(format: "%+.2f", n.level)) m)" }
    c.text(2, y, headline, 230)
    y += 2
    // the day's curve, as a sparkline across the width
    let cal = Calendar.current, start = cal.startOfDay(for: now)
    let bars: [Unicode.Scalar] = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]
    let width = w - 4
    for x in 0..<width {
        let at = start.addingTimeInterval(Double(x) / Double(width) * 86400)
        let l = tides.level(at: at), k = Int((l - lo) / max(0.1, hi - lo) * 7.99)
        let past = at < now
        c.put(2 + x, y, bars[max(0, min(7, k))], past ? 67 : 110)
    }
    let nowX = 2 + Int(now.timeIntervalSince(start) / 86400 * Double(width))
    c.put(nowX, y, "█", 231)
    for hour in stride(from: 0, through: 24, by: 6) { c.text(min(w - 3, 2 + Int(Double(hour) / 24 * Double(width))), y + 1, String(format: "%02d", hour % 24), 242) }
    y += 3
    let today = turns.filter { cal.isDate($0.time, inSameDayAs: now) }
    let list = today.map { "\($0.high ? "high" : "low") \(hm($0.time)) \(String(format: "%+.2f", $0.level))" }.joined(separator: "  ·  ")
    c.text(2, y, "today: " + (list.isEmpty ? "the sea is quiet" : list), 246)
    y += 1
    let lit = moon.illumination
    let springNeap = lit > 0.88 || lit < 0.12 ? "spring tides: bigger highs and lower lows" : abs(lit - 0.5) < 0.15 ? "neap tides: gentle highs and lows" : ""
    let moonText = String(format: "moon %d%%%@", Int(lit * 100), springNeap.isEmpty ? "" : " · " + springNeap)
    c.text(2, y, moonText, 187)
    let note = "\(place.name) · tide model by Open-Meteo · not for navigation"
    if live && Canvas.width(moonText) + Canvas.width(note) + 8 < w { c.text(w - Canvas.width(note) - 2, y, note, 238) }
    if live { c.text(w - 14, 0, "q quit  r fetch", 240) }
    return c
}

@main struct Shio {
    static let usage = """
    shio: the tide at your coast, in the terminal.

      shio                        The sea right now (r fetch again, q quit)
      shio --city Kamakura        Set your coast by name (saved)
      shio --here 35.3,139.55     Set it by coordinates
      shio --line                 One line: rising or falling, and the next high or low
      shio --once                 Print once and exit
      shio --forget               Forget your place
    """

    static func main() {
        Place.app = "shio"
        var args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--help") || args.contains("-h") { print(usage); return }
        func take(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag) else { return nil }
            guard i + 1 < args.count else { fail("\(flag) needs a value") }
            let v = args[i + 1]; args.removeSubrange(i...i + 1); return v
        }
        if args == ["--forget"] { Place.forget(); try? FileManager.default.removeItem(at: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("shio")); print("Forgotten."); return }
        var place = Place.load()
        if let city = take("--city") {
            guard let p = Place.find(city: city) else { fail("Couldn't find \(city). Try --here LAT,LON instead.") }
            place = p; try? place.save(); print("Saved \(p.name).")
        }
        if let here = take("--here") {
            guard let p = Place.parse(coordinates: here) else { fail("Use --here LAT,LON, for example --here 35.3,139.55") }
            place = p; try? place.save(); print("Saved \(p.name).")
        }
        var now = Date()
        if let at = take("--at") {
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"
            guard let p = f.date(from: at) else { fail("Use --at \"YYYY-MM-DD HH:MM\"") }
            now = p
        }
        let once = args.contains("--once"), line = args.contains("--line")
        args.removeAll { $0 == "--once" || $0 == "--line" }
        guard args.isEmpty else { fail(usage) }

        guard var tides = Tides.load(for: place) else { fail("Couldn't reach the tide model. Check your connection and try again.") }
        if tides.isEmpty {
            fail("There's no open sea near \(place.name). Set a coast to watch: shio --city \"Goa\" (or any seaside town).")
        }
        if line {
            let l = tides.level(at: now), rising = tides.level(at: now.addingTimeInterval(600)) > l
            var text = "\(rising ? "↑ rising" : "↓ falling") \(String(format: "%+.2f", l)) m"
            if let n = tides.turns.first(where: { $0.time > now }) { text += " · \(n.high ? "high" : "low") \(hm(n.time))" }
            print("🌊 " + text)
            return
        }
        let env = ProcessInfo.processInfo.environment
        let tty = isatty(STDOUT_FILENO) == 1
        let color = env["NO_COLOR"] == nil && (tty || env["FORCE_COLOR"] != nil)
        if once || !tty || isatty(STDIN_FILENO) != 1 {
            var (w, h) = tty ? terminalSize() : (100, 30)
            if let c = env["COLUMNS"].flatMap(Int.init), let l = env["LINES"].flatMap(Int.init) { (w, h) = (c, l) }
            print(compose(w: w, h: h - 1, place: place, tides: tides, now: now, t: 3, live: false).render(color: color))
            return
        }
        signal(SIGINT) { _ in quitFlag = 1 }
        signal(SIGTERM) { _ in quitFlag = 1 }
        signal(SIGHUP) { _ in quitFlag = 1 }
        let terminal = Terminal()
        terminal.open()
        defer { terminal.close() }
        let began = Date()
        var size = (0, 0), lastFetch = Date()
        while quitFlag == 0 {
            var refetch = false
            for key in terminal.keys() {
                switch key {
                case 113, 81, 3: quitFlag = 1
                case 114, 82: refetch = true
                default: break
                }
            }
            if refetch || Date().timeIntervalSince(lastFetch) > 3 * 3600 {
                if let fresh = Tides.load(for: place, refresh: true), !fresh.isEmpty { tides = fresh }
                lastFetch = Date()
            }
            let s = terminalSize()
            let clear = s != size ? "\u{1b}[2J" : ""
            size = s
            write(clear + "\u{1b}[H" + compose(w: s.0, h: s.1, place: place, tides: tides, now: Date(), t: Date().timeIntervalSince(began), live: true).render(color: color))
            usleep(100_000)
        }
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("shio: \(message)\n".utf8))
        exit(1)
    }
}
