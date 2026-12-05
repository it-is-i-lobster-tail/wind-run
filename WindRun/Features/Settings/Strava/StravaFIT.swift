import FITSwiftSDK
import Foundation

extension StravaRecording {
    nonisolated static func fit(_ data: Data) throws -> Self {
        let decoder = FITSwiftSDK.Decoder(stream: FITSwiftSDK.InputStream(data: data))
        guard try decoder.checkIntegrity() else { throw StravaError.track }
        let listener = FitListener()
        decoder.addMesgListener(listener)
        try decoder.read()
        var recording = Self()
        let degrees = 180.0 / 2_147_483_648
        for point in listener.fitMessages.recordMesgs {
            guard let date = point.getTimestamp()?.date else { continue }
            recording.append(date: date, latitude: point.getPositionLat().map { Double($0) * degrees },
                             longitude: point.getPositionLong().map { Double($0) * degrees },
                             altitude: point.getEnhancedAltitude() ?? point.getAltitude(),
                             bpm: point.getHeartRate().map(Double.init), speed: point.getEnhancedSpeed() ?? point.getSpeed())
        }
        var stopped: Date?
        for event in listener.fitMessages.eventMesgs where event.getEvent() == .timer {
            guard let date = event.getTimestamp()?.date else { continue }
            switch event.getEventType() {
            case .stop, .stopAll, .stopDisable, .stopDisableAll: stopped = stopped ?? date
            case .start:
                if let from = stopped, date > from { recording.pauses.append(DateInterval(start: from, end: date)) }
                stopped = nil
            default: break
            }
        }
        return recording
    }
}
