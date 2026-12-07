import Foundation
import Testing
@testable import IPTVKit

@Test func playFailureCodeFromHTTPMessage() {
    #expect(IPTVPlayFailureDisplay.codeLabel(from: "HTTP 404 Not Found") == "HTTP 404")
    #expect(IPTVPlayFailureDisplay.codeLabel(from: "status code: 503") == "HTTP 503")
}

@Test func playFailureCodeFromAVFoundationMessage() {
    let message = #"Error Domain=AVFoundationErrorDomain Code=-11828 "Cannot Open""#
    #expect(IPTVPlayFailureDisplay.codeLabel(from: message) == "Code -11828")
}

@Test func playFailureCodeFromIPTVError() {
    #expect(IPTVPlayFailureDisplay.codeLabel(from: .httpStatus(404)) == "HTTP 404")
    #expect(IPTVPlayFailureDisplay.codeLabel(from: .circuitOpen) == "CIRCUIT_OPEN")
}

@Test func playFailureComposeAppendsCodeOnce() {
    let composed = IPTVPlayFailureDisplay.compose(
        friendly: "Cette chaîne n'a pas démarré.",
        technical: "HTTP 403 Forbidden"
    )
    #expect(composed == "Cette chaîne n'a pas démarré.\nHTTP 403")
    #expect(IPTVPlayFailureDisplay.compose(friendly: composed, technical: "HTTP 403") == composed)
}

@Test func playFailureSplitSeparatesCodeLine() {
    let parts = IPTVPlayFailureDisplay.split("Trop de requêtes.\nHTTP 429")
    #expect(parts.detail == "Trop de requêtes.")
    #expect(parts.code == "HTTP 429")
}
