import Testing
@testable import EnglobeDCore

@Test func autoOpensTSThenRetriesHLSOnceUnlessBan() {
    #expect(
        IPTVFormatFallback.decide(preference: .auto, remembered: nil, attempt: 0, failureIsBan: false)
            == .open(.ts)
    )
    #expect(
        IPTVFormatFallback.decide(preference: .auto, remembered: nil, attempt: 1, failureIsBan: false)
            == .retryHLS
    )
    #expect(
        IPTVFormatFallback.decide(preference: .auto, remembered: nil, attempt: 1, failureIsBan: true)
            == .stop
    )
    #expect(
        IPTVFormatFallback.decide(preference: .auto, remembered: nil, attempt: 2, failureIsBan: false)
            == .stop
    )
    #expect(
        IPTVFormatFallback.decide(preference: .auto, remembered: .hls, attempt: 0, failureIsBan: false)
            == .open(.hls)
    )
    #expect(
        IPTVFormatFallback.decide(preference: .auto, remembered: .hls, attempt: 1, failureIsBan: false)
            == .stop
    )
    #expect(
        IPTVFormatFallback.decide(preference: .auto, remembered: .ts, attempt: 0, failureIsBan: false)
            == .open(.ts)
    )
}

@Test func forcedFormatNeverFallsBack() {
    #expect(
        IPTVFormatFallback.decide(preference: .ts, remembered: .hls, attempt: 0, failureIsBan: false)
            == .open(.ts)
    )
    #expect(
        IPTVFormatFallback.decide(preference: .ts, remembered: nil, attempt: 1, failureIsBan: false)
            == .stop
    )
    #expect(
        IPTVFormatFallback.decide(preference: .hls, remembered: nil, attempt: 0, failureIsBan: false)
            == .open(.hls)
    )
    #expect(
        IPTVFormatFallback.decide(preference: .hls, remembered: .ts, attempt: 1, failureIsBan: false)
            == .stop
    )
}
