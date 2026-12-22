import Foundation

// Low-precision ephemeris (after Paul Schlyter's method, with the main lunar perturbations).
// Good to a few arcminutes: plenty for phase, illumination, rise and set times.

@inline(__always) func rad(_ d: Double) -> Double { d * .pi / 180 }
@inline(__always) func deg(_ r: Double) -> Double { r * 180 / .pi }
@inline(__always) func norm360(_ d: Double) -> Double { let x = d.truncatingRemainder(dividingBy: 360); return x < 0 ? x + 360 : x }

struct Sky {
    let sunLon: Double          // ecliptic longitude of the Sun, degrees
    let moonLon: Double, moonLat: Double
    let moonDistance: Double    // Earth radii
    let ra: Double, dec: Double // Moon, degrees
    let gmst0: Double           // degrees
    let utHours: Double

    // Days since 2000 Jan 0.0 UT.
    static func dayNumber(_ date: Date) -> Double { date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451543.5 }

    init(_ date: Date) {
        let d = Sky.dayNumber(date)
        utHours = (d - floor(d)) * 24

        // Sun
        let ws = 282.9404 + 4.70935e-5 * d
        let es = 0.016709 - 1.151e-9 * d
        let ms = norm360(356.0470 + 0.9856002585 * d)
        let eSun = ms + deg(es * sin(rad(ms)) * (1 + es * cos(rad(ms))))
        let xs = cos(rad(eSun)) - es, ys = sqrt(1 - es * es) * sin(rad(eSun))
        sunLon = norm360(deg(atan2(ys, xs)) + ws)
        let ls = norm360(ms + ws)

        // Moon
        let n = norm360(125.1228 - 0.0529538083 * d)
        let i = 5.1454, a = 60.2666, e = 0.054900
        let w = norm360(318.0634 + 0.1643573223 * d)
        let mm = norm360(115.3654 + 13.0649929509 * d)
        var ecc = mm + deg(e * sin(rad(mm)) * (1 + e * cos(rad(mm))))
        for _ in 0..<5 { ecc -= (ecc - deg(e * sin(rad(ecc))) - mm) / (1 - e * cos(rad(ecc))) }
        let xv = a * (cos(rad(ecc)) - e), yv = a * sqrt(1 - e * e) * sin(rad(ecc))
        let v = deg(atan2(yv, xv)), r = sqrt(xv * xv + yv * yv)
        let vw = rad(v + w)
        let xh = r * (cos(rad(n)) * cos(vw) - sin(rad(n)) * sin(vw) * cos(rad(i)))
        let yh = r * (sin(rad(n)) * cos(vw) + cos(rad(n)) * sin(vw) * cos(rad(i)))
        let zh = r * sin(vw) * sin(rad(i))
        var lon = deg(atan2(yh, xh)), lat = deg(atan2(zh, sqrt(xh * xh + yh * yh)))

        let lm = norm360(mm + w + n), dd = lm - ls, f = lm - n
        func s(_ x: Double) -> Double { sin(rad(x)) }
        lon += -1.274 * s(mm - 2 * dd) + 0.658 * s(2 * dd) - 0.186 * s(ms) - 0.059 * s(2 * mm - 2 * dd)
            - 0.057 * s(mm - 2 * dd + ms) + 0.053 * s(mm + 2 * dd) + 0.046 * s(2 * dd - ms) + 0.041 * s(mm - ms)
            - 0.035 * s(dd) - 0.031 * s(mm + ms) - 0.015 * s(2 * f - 2 * dd) + 0.011 * s(mm - 4 * dd)
        lat += -0.173 * s(f - 2 * dd) - 0.055 * s(mm - f - 2 * dd) - 0.046 * s(mm + f - 2 * dd)
            + 0.033 * s(f + 2 * dd) + 0.017 * s(2 * mm + f)
        moonDistance = r - 0.58 * cos(rad(mm - 2 * dd)) - 0.46 * cos(rad(2 * dd))
        moonLon = norm360(lon)
        moonLat = lat

        // Equatorial coordinates
        let obliquity = rad(23.4393 - 3.563e-7 * d)
        let x = cos(rad(moonLon)) * cos(rad(lat)), y = sin(rad(moonLon)) * cos(rad(lat)), z = sin(rad(lat))
        let ye = y * cos(obliquity) - z * sin(obliquity), ze = y * sin(obliquity) + z * cos(obliquity)
        ra = norm360(deg(atan2(ye, x)))
        dec = deg(atan2(ze, sqrt(x * x + ye * ye)))
        gmst0 = norm360(ls + 180)
    }

    // 0 at new moon, 180 at full.
    var elongation: Double { norm360(moonLon - sunLon) }
    var waxing: Bool { elongation < 180 }
    var phaseAngle: Double { // Sun-Moon-Earth angle
        let c = cos(rad(moonLon - sunLon)) * cos(rad(moonLat))
        return 180 - deg(acos(max(-1, min(1, c))))
    }
    var illumination: Double { (1 + cos(rad(phaseAngle))) / 2 }
    var age: Double { elongation / 360 * 29.530588853 }
    var distanceKm: Double { moonDistance * 6378.14 }

    // Topocentric altitude of the Moon's centre for an observer, degrees.
    func altitude(latitude: Double, longitude: Double) -> Double {
        let lst = gmst0 + utHours * 15 + longitude
        let ha = rad(lst - ra)
        let sinAlt = sin(rad(latitude)) * sin(rad(dec)) + cos(rad(latitude)) * cos(rad(dec)) * cos(ha)
        let alt = deg(asin(sinAlt))
        let parallax = deg(asin(1 / moonDistance))
        return alt - parallax * cos(rad(alt))
    }
}

// ---------------------------------------------------------------- the Sun and planets

struct Body { let name: String, ja: String, ra: Double, dec: Double, mag: Double, color: UInt8 }

enum Planets {
    // Schlyter's orbital elements: N, i, w, a, e, M (each as value + rate per day).
    private static let elements: [(String, String, [Double], Double, UInt8)] = [
        ("Mercury", "水星", [48.3313, 3.24587e-5, 7.0047, 5.00e-8, 29.1241, 1.01444e-5, 0.387098, 0, 0.205635, 5.59e-10, 168.6562, 4.0923344368], 0.0, 181),
        ("Venus", "金星", [76.6799, 2.46590e-5, 3.3946, 2.75e-8, 54.8910, 1.38374e-5, 0.723330, 0, 0.006773, -1.302e-9, 48.0052, 1.6021302244], -4.2, 230),
        ("Mars", "火星", [49.5574, 2.11081e-5, 1.8497, -1.78e-8, 286.5016, 2.92961e-5, 1.523688, 0, 0.093405, 2.516e-9, 18.6021, 0.5240207766], 0.5, 209),
        ("Jupiter", "木星", [100.4542, 2.76854e-5, 1.3030, -1.557e-7, 273.8777, 1.64505e-5, 5.20256, 0, 0.048498, 4.469e-9, 19.8950, 0.0830853001], -2.3, 223),
        ("Saturn", "土星", [113.6634, 2.38980e-5, 2.4886, -1.081e-7, 339.3939, 2.97661e-5, 9.55475, 0, 0.055546, -9.499e-9, 316.9670, 0.0334442282], 0.6, 187),
    ]

    private static func kepler(_ m: Double, _ e: Double) -> Double {
        var ecc = m + deg(e * sin(rad(m)) * (1 + e * cos(rad(m))))
        for _ in 0..<6 { ecc -= (ecc - deg(e * sin(rad(ecc))) - m) / (1 - e * cos(rad(ecc))) }
        return ecc
    }

    static func sun(_ d: Double) -> (x: Double, y: Double) { // geocentric ecliptic, AU
        let w = 282.9404 + 4.70935e-5 * d, e = 0.016709 - 1.151e-9 * d, m = norm360(356.0470 + 0.9856002585 * d)
        let ecc = kepler(m, e)
        let xv = cos(rad(ecc)) - e, yv = sqrt(1 - e * e) * sin(rad(ecc))
        let v = deg(atan2(yv, xv)), r = sqrt(xv * xv + yv * yv)
        return (r * cos(rad(v + w)), r * sin(rad(v + w)))
    }

    static func equatorial(_ x: Double, _ y: Double, _ z: Double, _ d: Double) -> (ra: Double, dec: Double) {
        let ob = rad(23.4393 - 3.563e-7 * d)
        let ye = y * cos(ob) - z * sin(ob), ze = y * sin(ob) + z * cos(ob)
        return (norm360(deg(atan2(ye, x))), deg(atan2(ze, sqrt(x * x + ye * ye))))
    }

    static func sunPosition(_ date: Date) -> (ra: Double, dec: Double) {
        let d = Sky.dayNumber(date), s = sun(d)
        return equatorial(s.x, s.y, 0, d)
    }

    static func all(_ date: Date) -> [Body] {
        let d = Sky.dayNumber(date), s = sun(d)
        return elements.map { name, ja, k, mag, color in
            let n = k[0] + k[1] * d, i = k[2] + k[3] * d, w = k[4] + k[5] * d, a = k[6], e = k[8] + k[9] * d, m = norm360(k[10] + k[11] * d)
            let ecc = kepler(m, e)
            let xv = a * (cos(rad(ecc)) - e), yv = a * sqrt(1 - e * e) * sin(rad(ecc))
            let v = deg(atan2(yv, xv)), r = sqrt(xv * xv + yv * yv), vw = rad(v + w)
            let xh = r * (cos(rad(n)) * cos(vw) - sin(rad(n)) * sin(vw) * cos(rad(i)))
            let yh = r * (sin(rad(n)) * cos(vw) + cos(rad(n)) * sin(vw) * cos(rad(i)))
            let zh = r * sin(vw) * sin(rad(i))
            let eq = equatorial(xh + s.x, yh + s.y, zh, d)
            return Body(name: name, ja: ja, ra: eq.ra, dec: eq.dec, mag: mag, color: color)
        }
    }
}

// ---------------------------------------------------------------- where things are in your sky

struct Observer {
    let latitude: Double, longitude: Double, lst: Double // local sidereal time, degrees

    init(latitude: Double, longitude: Double, date: Date) {
        self.latitude = latitude; self.longitude = longitude
        let jd = date.timeIntervalSince1970 / 86400 + 2440587.5
        lst = norm360(280.46061837 + 360.98564736629 * (jd - 2451545) + longitude)
    }

    // Altitude and azimuth (from north, through east), degrees.
    func horizontal(ra: Double, dec: Double) -> (alt: Double, az: Double) {
        let h = rad(lst - ra), d = rad(dec), p = rad(latitude)
        let sinAlt = sin(p) * sin(d) + cos(p) * cos(d) * cos(h)
        let alt = asin(max(-1, min(1, sinAlt)))
        let az = atan2(-sin(h) * cos(d), cos(p) * sin(d) - sin(p) * cos(d) * cos(h))
        return (deg(alt), norm360(deg(az)))
    }

    func equatorial(alt: Double, az: Double) -> (ra: Double, dec: Double) {
        let a = rad(alt), z = rad(az), p = rad(latitude)
        let sinDec = sin(p) * sin(a) + cos(p) * cos(a) * cos(z)
        let dec = asin(max(-1, min(1, sinDec)))
        let h = atan2(-sin(z) * cos(a), cos(p) * sin(a) - sin(p) * cos(a) * cos(z))
        return (norm360(lst - deg(h)), deg(dec))
    }
}

// Galactic latitude and longitude, for drawing the Milky Way.
func galactic(ra: Double, dec: Double) -> (l: Double, b: Double) {
    let r = rad(ra), d = rad(dec)
    let x = cos(d) * cos(r), y = cos(d) * sin(r), z = sin(d)
    let gx = -0.0548755604 * x - 0.8734370902 * y - 0.4838350155 * z
    let gy = 0.4941094279 * x - 0.4448296300 * y + 0.7469822445 * z
    let gz = -0.8676661490 * x - 0.1980763734 * y + 0.4559837762 * z
    return (norm360(deg(atan2(gy, gx))), deg(asin(max(-1, min(1, gz)))))
}
