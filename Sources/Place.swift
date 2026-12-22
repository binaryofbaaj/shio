import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Where you are. Saved in ~/.config/<app>/place.json; found by city name with Open-Meteo's free geocoder,
// or borrowed from tsuki or kissa if you set one there, or guessed from your time zone so it works offline.
struct Place: Codable {
    var latitude: Double, longitude: Double, name: String
    var guessed: Bool? = nil

    static var app = "app"
    private static var home: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()) }
    static var file: URL { home.appendingPathComponent(".config/\(app)/place.json") }

    static func load() -> Place {
        if let data = try? Data(contentsOf: file), let p = try? JSONDecoder().decode(Place.self, from: data) { return p }
        for other in ["hoshi", "hikari", "shio", "sora", "kissa"] where other != app { // another of these apps knows
            let url = home.appendingPathComponent(".config/\(other)/place.json")
            if let data = try? Data(contentsOf: url), var p = try? JSONDecoder().decode(Place.self, from: data), p.guessed != true {
                p.guessed = nil; return p
            }
        }
        if let text = try? String(contentsOf: home.appendingPathComponent(".config/tsuki/location"), encoding: .utf8) {
            let f = text.split(whereSeparator: { $0 == "," || $0.isWhitespace }).compactMap { Double($0) }
            if f.count == 2 { return Place(latitude: f[0], longitude: f[1], name: String(format: "%.1f, %.1f", f[0], f[1])) }
        }
        return timeZoneGuess()
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Place.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Place.file)
    }

    static func forget() { try? FileManager.default.removeItem(at: file) }

    // The main city of your time zone, from the system's zone table (e.g. Asia/Tokyo → Tokyo).
    static func timeZoneGuess() -> Place {
        let id = TimeZone.current.identifier
        let city = id.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? id
        for table in ["/usr/share/zoneinfo/zone1970.tab", "/usr/share/zoneinfo/zone.tab"] {
            guard let text = try? String(contentsOfFile: table, encoding: .utf8) else { continue }
            for line in text.split(separator: "\n") where !line.hasPrefix("#") {
                let f = line.split(separator: "\t")
                guard f.count >= 3, f[2] == id, let c = parse(String(f[1])) else { continue }
                return Place(latitude: c.0, longitude: c.1, name: city, guessed: true)
            }
        }
        return Place(latitude: 51.5, longitude: 0, name: "Greenwich", guessed: true)
    }

    // "+2232+08822" or "+513030-0000731"
    private static func parse(_ s: String) -> (Double, Double)? {
        let chars = Array(s)
        guard let split = chars.indices.dropFirst().first(where: { chars[$0] == "+" || chars[$0] == "-" }) else { return nil }
        func value(_ part: ArraySlice<Character>, _ degreeDigits: Int) -> Double? {
            let sign: Double = part.first == "-" ? -1 : 1
            let digits = Array(part.dropFirst())
            guard digits.count >= degreeDigits + 2, let d = Double(String(digits[0..<degreeDigits])),
                  let m = Double(String(digits[degreeDigits..<degreeDigits + 2])) else { return nil }
            let sec = digits.count >= degreeDigits + 4 ? Double(String(digits[degreeDigits + 2..<degreeDigits + 4])) ?? 0 : 0
            return sign * (d + m / 60 + sec / 3600)
        }
        guard let lat = value(chars[..<split], 2), let lon = value(chars[split...], 3) else { return nil }
        return (lat, lon)
    }

    // Only the city name you typed is sent.
    static func find(city: String) -> Place? {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [URLQueryItem(name: "name", value: city), URLQueryItem(name: "count", value: "1")]
        guard let url = c.url, let data = fetch(url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (json["results"] as? [[String: Any]])?.first,
              let lat = first["latitude"] as? Double, let lon = first["longitude"] as? Double else { return nil }
        let name = [first["name"] as? String, first["country"] as? String].compactMap { $0 }.joined(separator: ", ")
        return Place(latitude: lat, longitude: lon, name: name)
    }

    static func parse(coordinates text: String) -> Place? {
        let f = text.split(whereSeparator: { $0 == "," || $0.isWhitespace }).compactMap { Double($0) }
        guard f.count == 2, abs(f[0]) <= 90, abs(f[1]) <= 180 else { return nil }
        return Place(latitude: f[0], longitude: f[1], name: String(format: "%.2f°%@ %.2f°%@", abs(f[0]), f[0] >= 0 ? "N" : "S", abs(f[1]), f[1] >= 0 ? "E" : "W"))
    }
}

func fetch(_ url: URL, timeout: Double = 12) -> Data? {
    var result: Data?
    let done = DispatchSemaphore(value: 0)
    var request = URLRequest(url: url, timeoutInterval: timeout)
    request.setValue(Place.app, forHTTPHeaderField: "User-Agent")
    URLSession.shared.dataTask(with: request) { data, response, _ in
        if (response as? HTTPURLResponse)?.statusCode == 200 { result = data }
        done.signal()
    }.resume()
    done.wait()
    return result
}
