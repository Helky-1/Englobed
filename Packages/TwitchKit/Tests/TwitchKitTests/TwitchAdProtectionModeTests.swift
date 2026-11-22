import Foundation
import Testing
@testable import TwitchKit

@Suite("Twitch ad protection mode")
struct TwitchAdProtectionModeTests {

    @Test func delayPrefersVodAndMonitors() {
        #expect(TwitchAdProtectionMode.delay.prefersVodDelay)
        #expect(TwitchAdProtectionMode.delay.monitorsAds)
    }

    @Test func muteSkipsVodButMonitors() {
        #expect(TwitchAdProtectionMode.mute.prefersVodDelay == false)
        #expect(TwitchAdProtectionMode.mute.monitorsAds)
    }

    @Test func offSkipsVodAndMonitor() {
        #expect(TwitchAdProtectionMode.off.prefersVodDelay == false)
        #expect(TwitchAdProtectionMode.off.monitorsAds == false)
    }

    @Test func rawValuesRoundTrip() {
        for mode in TwitchAdProtectionMode.allCases {
            #expect(TwitchAdProtectionMode(rawValue: mode.rawValue) == mode)
        }
        #expect(TwitchAdProtectionMode(rawValue: "unknown") == nil)
    }
}
