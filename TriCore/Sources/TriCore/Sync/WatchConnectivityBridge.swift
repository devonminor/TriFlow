import Foundation
#if canImport(WatchConnectivity)
import WatchConnectivity
#endif

/// Compact 1 Hz ride payload sent from iPhone to Apple Watch over WatchConnectivity.
public struct WatchTelemetryPayload: Codable, Equatable, Sendable {
    public var isRiding: Bool
    public var isPaused: Bool
    public var powerWatts: Int
    public var targetWatts: Int?
    public var cadenceRPM: Int
    public var speedDisplay: Double
    public var speedUnit: String
    public var distanceDisplay: Double
    public var distanceUnit: String
    public var gradePercent: Double
    public var virtualGear: Int
    public var controlModeRaw: String
    public var chestHeartRateBPM: Int?
    public var elapsedSeconds: Int

    public init(
        isRiding: Bool = false,
        isPaused: Bool = false,
        powerWatts: Int = 0,
        targetWatts: Int? = nil,
        cadenceRPM: Int = 0,
        speedDisplay: Double = 0,
        speedUnit: String = "mph",
        distanceDisplay: Double = 0,
        distanceUnit: String = "mi",
        gradePercent: Double = 0,
        virtualGear: Int = 12,
        controlModeRaw: String = "ERG",
        chestHeartRateBPM: Int? = nil,
        elapsedSeconds: Int = 0
    ) {
        self.isRiding = isRiding
        self.isPaused = isPaused
        self.powerWatts = powerWatts
        self.targetWatts = targetWatts
        self.cadenceRPM = cadenceRPM
        self.speedDisplay = speedDisplay
        self.speedUnit = speedUnit
        self.distanceDisplay = distanceDisplay
        self.distanceUnit = distanceUnit
        self.gradePercent = gradePercent
        self.virtualGear = virtualGear
        self.controlModeRaw = controlModeRaw
        self.chestHeartRateBPM = chestHeartRateBPM
        self.elapsedSeconds = elapsedSeconds
    }
}

/// Remote action sent from Apple Watch back to iPhone during a ride.
public enum WatchRemoteCommand: String, Codable, Sendable {
    case shiftUp
    case shiftDown
    case ergPlus5
    case ergMinus5
    case toggleERG
    case pauseOrResume
}

/// Bidirectional WatchConnectivity bridge shared between the iPhone app and the Apple Watch companion.
/// - iPhone -> Watch: 1 Hz live cycling telemetry + Polar H10 chest strap HR.
/// - Watch -> iPhone: Apple Watch optical wrist HR (for live side-by-side HR comparison) + remote ride commands.
@MainActor
public final class WatchConnectivityBridge: NSObject, ObservableObject {
    @Published public var isReachable: Bool = false
    @Published public var latestWatchHeartRateBPM: Int?
    @Published public var latestReceivedTelemetry: WatchTelemetryPayload = WatchTelemetryPayload()

    public var onWatchHeartRateReceived: ((Int) -> Void)?
    public var onRemoteCommandReceived: ((WatchRemoteCommand) -> Void)?

    public override init() {
        super.init()
        #if canImport(WatchConnectivity) && !os(macOS)
        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
        #endif
    }

    /// iPhone calls this every 1 s to push live cycling metrics & Polar H10 chest HR to the Apple Watch.
    public func sendTelemetryToWatch(_ telemetry: LiveTelemetry, isRiding: Bool, units: UnitSystem) {
        #if os(iOS) && canImport(WatchConnectivity)
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        let payload = WatchTelemetryPayload(
            isRiding: isRiding,
            isPaused: telemetry.isPaused,
            powerWatts: telemetry.threeSecondPowerWatts,
            targetWatts: telemetry.targetPowerWatts,
            cadenceRPM: Int(telemetry.cadenceRPM.rounded()),
            speedDisplay: units.formatSpeed(metersPerSecond: telemetry.speedMetersPerSecond),
            speedUnit: units.speedSymbol,
            distanceDisplay: units.formatDistance(meters: telemetry.distanceMeters),
            distanceUnit: units.distanceSymbol,
            gradePercent: telemetry.currentGradePercent,
            virtualGear: telemetry.virtualGear,
            controlModeRaw: telemetry.controlMode.displayName,
            chestHeartRateBPM: telemetry.chestHeartRateBPM,
            elapsedSeconds: Int(telemetry.elapsedSeconds)
        )
        guard let encoded = try? JSONEncoder().encode(payload) else { return }
        let message: [String: Any] = ["telemetry": encoded]

        if session.isReachable {
            session.sendMessage(message, replyHandler: nil, errorHandler: nil)
        } else {
            try? session.updateApplicationContext(message)
        }
        #endif
    }

    /// Apple Watch calls this to send its live optical wrist HR back to iPhone for chest-vs-wrist comparison.
    public func sendWatchHeartRateToPhone(_ bpm: Int) {
        #if os(watchOS) && canImport(WatchConnectivity)
        guard WCSession.isSupported(), WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["watchHR": bpm], replyHandler: nil, errorHandler: nil)
        #endif
    }

    /// Apple Watch calls this to shift gears, adjust ERG watts, or pause/resume on iPhone.
    public func sendCommandToPhone(_ command: WatchRemoteCommand) {
        #if os(watchOS) && canImport(WatchConnectivity)
        guard WCSession.isSupported(), WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["command": command.rawValue], replyHandler: nil, errorHandler: nil)
        #endif
    }
}

#if canImport(WatchConnectivity) && !os(macOS)
extension WatchConnectivityBridge: WCSessionDelegate {
    nonisolated public func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
        }
    }

    nonisolated public func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
        }
    }

    #if os(iOS)
    nonisolated public func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated public func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
    #endif

    nonisolated public func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleIncoming(message)
    }

    nonisolated public func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handleIncoming(applicationContext)
    }

    nonisolated private func handleIncoming(_ payload: [String: Any]) {
        if let watchHR = payload["watchHR"] as? Int {
            Task { @MainActor in
                self.latestWatchHeartRateBPM = watchHR
                self.onWatchHeartRateReceived?(watchHR)
            }
        }
        if let cmdRaw = payload["command"] as? String, let cmd = WatchRemoteCommand(rawValue: cmdRaw) {
            Task { @MainActor in
                self.onRemoteCommandReceived?(cmd)
            }
        }
        if let data = payload["telemetry"] as? Data,
           let decoded = try? JSONDecoder().decode(WatchTelemetryPayload.self, from: data) {
            Task { @MainActor in
                self.latestReceivedTelemetry = decoded
            }
        }
    }
}
#endif
