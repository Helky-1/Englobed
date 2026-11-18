import AetherEngineFeatures
import SwiftUI

extension SettingsView {
    @ViewBuilder var audioSettings: some View {
        // The web app's Audio and Subtitles pages: the account's languages and track choice.
        section(nil, note: L("Kept on this Apple TV.")) {
            row(L("Audio language"), value: listLabel(prefs.languages(list: "AudioLanguages", one: "AudioLanguagePreference"), none: L("The file's default"))) {
                chooseLanguage(L("Audio language"), list: "AudioLanguages", one: "AudioLanguagePreference", original: true)
            }
            if let types = prefs.audioTypes {
                row(L("Audio types"), value: types.map(\.label).joined(separator: " › ")) {
                    rank(L("Audio types"), types.map { ($0.label, $0.rawValue) }) { prefs.configure(["AudioTypes": $0]) }
                }
                note(L("When a version has more than one kind of audio track, the first of these it has plays."))
            }
            configToggle(L("Remember picks per show"), key: "RememberAudioSelections", on: prefs.rememberAudio)
            note(L("An audio track you pick while watching a show sets the language for its other episodes. Picking what the settings above would play forgets it."))
        }
        // Only a build with the height channel components has anything to set here.
        // The web app's Output and Sound cards, kept on this Apple TV.
        section(L("Sound"), note: L("Kept on this Apple TV.")) {
            row(L("Channels"), value: channelName(prefs.audioChannels)) {
                chooser = Chooser(title: L("Channels"), options: ["auto", "stereo", "5.1", "7.1"].map { (channelName($0), $0) },
                                  current: prefs.audioChannels) { prefs.audioChannels = $0 }
            }
            note(L("What your speakers or receiver take. Surround sound with more is mixed down, with its dialogue kept in."))
            row(L("Dialogue boost"), value: boostName(prefs.dialogueBoost)) {
                chooser = Chooser(title: L("Dialogue boost"), options: [0, 3, 6, 9, 12].map { (boostName($0), String($0)) },
                                  current: String(prefs.dialogueBoost)) { prefs.dialogueBoost = Int($0) ?? 0 }
            }
            note(L("Raises the centre channel, where surround sound puts dialogue. Not for sound passed through."))
            row(L("Night mode"), value: prefs.nightMode ? L("On") : L("Off")) { prefs.nightMode.toggle() }
            note(L("Evens out loud and quiet scenes, for listening at a low volume. Not for sound passed through."))
            row(L("Delay: %@", delayName(prefs.audioDelayMs)), value: "") {
                chooser = Chooser(title: L("Delay: %@", delayName(prefs.audioDelayMs)),
                                  options: stride(from: -1000, through: 1000, by: 50).map { (delayName($0), String($0)) },
                                  current: String(prefs.audioDelayMs)) { prefs.audioDelayMs = Int($0) ?? 0 }
            }
            note(L("Below zero plays the sound earlier, as for wireless headphones that lag behind the picture."))
        }
        if AetherEngine.OptionalComponent.trueHDObjectAudio.isBuiltIn || AetherEngine.OptionalComponent.dtsxObjectAudio.isBuiltIn {
            section(L("Atmos and DTS:X"), note: L("TrueHD Atmos and DTS:X play with their height channels, rendered for your speakers and sent to your receiver as Dolby MAT. Needs tvOS 26. DTS:X needs 7.1.4 or 9.1.6.")) {
                row(L("Atmos and DTS:X speakers"), value: speakerName(prefs.speakerChoice)) {
                    var options: [(label: String, value: String)] = [(label: L("Off: play the 7.1 channels"), value: "off")]
                    for layout in SpatialSpeakerLayout.allCases {
                        options.append((label: speakerName(layout.rawValue), value: layout.rawValue))
                    }
                    chooser = Chooser(title: L("Atmos and DTS:X speakers"), options: options, current: prefs.speakerChoice) {
                        prefs.speakerChoice = $0
                    }
                }
            }
        }
    }

    private func channelName(_ value: String) -> String {
        ["stereo": L("Stereo"), "5.1": L("5.1 surround"), "7.1": L("7.1 surround")][value] ?? L("Automatic")
    }

    private func boostName(_ db: Int) -> String { db == 0 ? L("Off") : L("+%@ dB", String(db)) }

    private func delayName(_ ms: Int) -> String {
        ms == 0 ? L("In sync") : ms > 0 ? L("+%@ ms", String(ms)) : L("−%@ ms", String(-ms))
    }

    private func speakerName(_ value: String) -> String {
        value == "off" ? L("Off") : value == SpatialSpeakerLayout.l714.rawValue ? L("%@ (most Atmos setups)", value) : value
    }
}
