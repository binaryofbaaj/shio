import Foundation

// Sea level every 15 minutes from Open-Meteo's marine model (free, no key), cached for a few hours.
// Only the place's coordinates, rounded to two decimals, are sent.
struct Tides: Codable {
    var times: [Double]          // unix seconds
    var levels: [Double]         // metres above mean sea level
    var waves: Double            // significant wave height now, metres
    var fetched: Double
    var latitude: Double, longitude: Double

    struct Turn { let time: Date, level: Double, high: Bool }

    private static var cacheFile: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("shio/tides.json")
    }

    static func load(for place: Place, refresh: Bool = false) -> Tides? {
        if !refresh, let data = try? Data(contentsOf: cacheFile), let t = try? JSONDecoder().decode(Tides.self, from: data),
           abs(t.latitude - place.latitude) < 0.01, abs(t.longitude - place.longitude) < 0.01,
           Date().timeIntervalSince1970 - t.fetched < 3 * 3600 { return t }
        var c = URLComponents(string: "https://marine-api.open-meteo.com/v1/marine")!
        c.queryItems = [URLQueryItem(name: "latitude", value: String(format: "%.2f", place.latitude)),
                        URLQueryItem(name: "longitude", value: String(format: "%.2f", place.longitude)),
                        URLQueryItem(name: "minutely_15", value: "sea_level_height_msl"),
                        URLQueryItem(name: "current", value: "wave_height"),
                        URLQueryItem(name: "past_days", value: "1"), URLQueryItem(name: "forecast_days", value: "3"),
                        URLQueryItem(name: "timeformat", value: "unixtime"), URLQueryItem(name: "cell_selection", value: "sea")]
        guard let url = c.url, let data = fetch(url, timeout: 25),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let m = json["minutely_15"] as? [String: Any], let times = m["time"] as? [Double],
              let raw = m["sea_level_height_msl"] as? [Any] else {
            // Offline: an older reading is better than none.
            if let data = try? Data(contentsOf: cacheFile), let t = try? JSONDecoder().decode(Tides.self, from: data),
               abs(t.latitude - place.latitude) < 0.01 { return t }
            return nil
        }
        var ts: [Double] = [], ls: [Double] = []
        for (t, v) in zip(times, raw) { if let l = v as? Double { ts.append(t); ls.append(l) } }
        guard ls.count > 20 else { return Tides(times: [], levels: [], waves: 0, fetched: 0, latitude: place.latitude, longitude: place.longitude) }
        let waves = ((json["current"] as? [String: Any])?["wave_height"] as? Double) ?? 0.4
        let t = Tides(times: ts, levels: ls, waves: waves, fetched: Date().timeIntervalSince1970,
                      latitude: place.latitude, longitude: place.longitude)
        try? FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(t).write(to: cacheFile)
        return t
    }

    var isEmpty: Bool { levels.isEmpty }

    func level(at date: Date) -> Double {
        let s = date.timeIntervalSince1970
        guard let first = times.first, let last = times.last else { return 0 }
        if s <= first { return levels[0] }
        if s >= last { return levels[levels.count - 1] }
        let i = min(times.count - 2, Int((s - first) / 900))
        let f = (s - times[i]) / max(1, times[i + 1] - times[i])
        return levels[i] + (levels[i + 1] - levels[i]) * f
    }

    // Highs and lows: where the curve turns, refined with a parabola through three points.
    var turns: [Turn] {
        var out: [Turn] = []
        guard levels.count > 2 else { return out }
        for i in 1..<(levels.count - 1) {
            let a = levels[i - 1], b = levels[i], c = levels[i + 1]
            let high = b > a && b >= c, low = b < a && b <= c
            guard high || low else { continue }
            let denom = a - 2 * b + c
            let off = denom != 0 ? 0.5 * (a - c) / denom : 0
            let level = b - 0.25 * (a - c) * off
            out.append(Turn(time: Date(timeIntervalSince1970: times[i] + off * 900), level: level, high: high))
        }
        // Drop tiny wiggles: keep a turn only if it differs from the previous one kept by 5 cm or more.
        var kept: [Turn] = []
        for t in out {
            if let last = kept.last, last.high == t.high { if (t.high && t.level > last.level) || (!t.high && t.level < last.level) { kept[kept.count - 1] = t }; continue }
            if let last = kept.last, abs(last.level - t.level) < 0.05 { kept.removeLast(); continue }
            kept.append(t)
        }
        return kept
    }
}
