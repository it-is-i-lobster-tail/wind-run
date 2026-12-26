import CoreLocation
import Foundation
import zlib

nonisolated struct StravaRecording: Sendable {
    var route: [RouteReading] = []
    var heart: [(date: Date, bpm: Double)] = []
    var pauses: [DateInterval] = []

    mutating func append(date: Date, latitude: Double?, longitude: Double?, altitude: Double?, bpm: Double?, speed: Double? = nil) {
        if let bpm, bpm.isFinite, bpm > 0 { heart.append((date, bpm)) }
        guard let latitude, let longitude, (-90...90).contains(latitude), (-180...180).contains(longitude),
              !RouteReading.isEmptyPosition(latitude: latitude, longitude: longitude) else { return }
        let altitude = altitude.flatMap { $0.isFinite ? $0 : nil }
        let speed = speed.flatMap { $0.isFinite ? $0 : nil }
        route.append(RouteReading(timestamp: date, latitude: latitude, longitude: longitude,
                                  altitude: altitude ?? 0, horizontalAccuracy: -1,
                                  verticalAccuracy: altitude == nil ? -1 : RouteReading.importedElevationWithoutAccuracy,
                                  speed: speed ?? -1))
    }

    static func decode(_ data: Data, filename: String) throws -> Self {
        let gzipped = filename.lowercased().hasSuffix(".gz")
        let bytes = gzipped ? try gunzip(data) : data
        let name = gzipped ? String(filename.dropLast(3)) : filename
        switch (name as NSString).pathExtension.lowercased() {
        case "fit": return try fit(bytes)
        case "gpx", "tcx":
            let delegate = StravaTrackXML()
            let parser = XMLParser(data: bytes)
            parser.delegate = delegate
            parser.shouldProcessNamespaces = true
            guard parser.parse(), delegate.recognized else { throw StravaError.track }
            return delegate.recording
        default: throw StravaError.track
        }
    }

    private static func gunzip(_ data: Data) throws -> Data {
        try data.withUnsafeBytes { input in
            var stream = z_stream()
            guard let base = input.bindMemory(to: Bytef.self).baseAddress,
                  let size = uInt(exactly: input.count),
                  inflateInit2_(&stream, 31, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
                throw StravaError.track
            }
            defer { inflateEnd(&stream) }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = size
            var output = Data()
            var buffer = [UInt8](repeating: 0, count: 65536)
            while true {
                let status = buffer.withUnsafeMutableBufferPointer { storage in
                    stream.next_out = storage.baseAddress
                    stream.avail_out = uInt(storage.count)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                guard status == Z_OK || status == Z_STREAM_END else { throw StravaError.track }
                output.append(contentsOf: buffer.prefix(buffer.count - Int(stream.avail_out)))
                guard output.count < 128 * 1024 * 1024 else { throw StravaError.track }
                if status == Z_STREAM_END { return output }
            }
        }
    }
}

private nonisolated final class StravaTrackXML: NSObject, XMLParserDelegate {
    var recording = StravaRecording()
    var recognized = false
    private var stack: [String] = []
    private var inPoint = false
    private var text = ""
    private var date: Date?
    private var lat: Double?
    private var lon: Double?
    private var alt: Double?
    private var bpm: Double?
    private var speed: Double?

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String]) {
        if stack.isEmpty { recognized = ["gpx", "TrainingCenterDatabase"].contains(name) }
        stack.append(name)
        text = ""
        if name == "trkpt" || name == "Trackpoint" {
            inPoint = true
            lat = attributes["lat"].flatMap(Double.init)
            lon = attributes["lon"].flatMap(Double.init)
            date = nil
            alt = nil
            bpm = nil
            speed = nil
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { if inPoint { text += string } }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        _ = stack.popLast()
        guard inPoint else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "time", "Time": date = try? Date.ISO8601FormatStyle().parse(value)
        case "LatitudeDegrees": lat = Double(value)
        case "LongitudeDegrees": lon = Double(value)
        case "ele", "AltitudeMeters": alt = Double(value)
        case "Speed", "speed": speed = Double(value)
        case "hr": bpm = Double(value)
        case "Value" where stack.last == "HeartRateBpm": bpm = Double(value)
        case "trkpt", "Trackpoint":
            if let date { recording.append(date: date, latitude: lat, longitude: lon, altitude: alt, bpm: bpm, speed: speed) }
            inPoint = false
        default: break
        }
    }
}
