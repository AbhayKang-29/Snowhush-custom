import AppKit
import Foundation

/// Monitors Mac workload (CPU compile load) and music playback to dynamically drive atmospheric weather.
final class SystemWeather {
    static let shared = SystemWeather()

    private(set) var isBlizzard = false
    private(set) var isMusicPlaying = false
    private(set) var currentSongTitle: String?

    private var prevTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?
    private var timer: Timer?

    /// Callbacks
    var onWeatherModulated: ((_ intensityBoost: Float, _ windBoost: Float) -> Void)?
    var onAuroraPulse: ((_ active: Bool) -> Void)?

    func start() {
        guard timer == nil else { return }

        // 1. Observe Spotify & Apple Music notifications
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleSpotifyNotification(_:)),
            name: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil
        )
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleAppleMusicNotification(_:)),
            name: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil
        )

        // 2. Poll CPU telemetry every 2.0 seconds
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.checkCpuLoad()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func handleSpotifyNotification(_ note: Notification) {
        if let state = note.userInfo?["Player State"] as? String {
            isMusicPlaying = (state == "Playing")
            currentSongTitle = note.userInfo?["Name"] as? String
            onAuroraPulse?(isMusicPlaying)
        }
    }

    @objc private func handleAppleMusicNotification(_ note: Notification) {
        if let state = note.userInfo?["Player State"] as? String {
            isMusicPlaying = (state == "Playing")
            currentSongTitle = note.userInfo?["Name"] as? String
            onAuroraPulse?(isMusicPlaying)
        }
    }

    private func checkCpuLoad() {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var cpuLoadInfo = host_cpu_load_info_data_t()

        let result = withUnsafeMutablePointer(to: &cpuLoadInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }

        guard result == KERN_SUCCESS else { return }

        let user = cpuLoadInfo.cpu_ticks.0
        let system = cpuLoadInfo.cpu_ticks.1
        let idle = cpuLoadInfo.cpu_ticks.2
        let nice = cpuLoadInfo.cpu_ticks.3

        if let prev = prevTicks {
            let dUser = user - prev.user
            let dSystem = system - prev.system
            let dIdle = idle - prev.idle
            let dNice = nice - prev.nice
            let total = dUser + dSystem + dIdle + dNice

            if total > 0 {
                let usage = Double(dUser + dSystem + dNice) / Double(total)
                // Developer Blizzard triggers when compiling/building (> 55% CPU)
                let highLoad = usage > 0.55
                if highLoad != isBlizzard {
                    isBlizzard = highLoad
                    let intensityBoost: Float = highLoad ? 0.35 : 0.0
                    let windBoost: Float = highLoad ? 400.0 : 0.0
                    onWeatherModulated?(intensityBoost, windBoost)
                }
            }
        }

        prevTicks = (user, system, idle, nice)
    }
}
