import Foundation
import Testing
@testable import WaitaSecondIsland

@Test @MainActor func mediaKeysPairConsumedDownWithRelease() {
    let interceptor = MediaKeyInterceptor()
    var adjusted: [MediaKeyInterceptor.Key] = []
    interceptor.onKey = { adjusted.append($0); return true }

    #expect(!interceptor.consume(.volumeUp, phase: .up))
    #expect(!interceptor.consume(.volumeUp, phase: .down(isRepeat: true, unmodified: true)))
    #expect(interceptor.consume(.volumeUp, phase: .down(isRepeat: false, unmodified: true)))
    #expect(interceptor.consume(.volumeUp, phase: .down(isRepeat: true, unmodified: true)))
    #expect(!interceptor.consume(.volumeDown, phase: .up))
    #expect(interceptor.consume(.volumeUp, phase: .up))
    #expect(!interceptor.consume(.volumeUp, phase: .up))
    #expect(adjusted == [.volumeUp, .volumeUp])
}

@Test @MainActor func mediaKeysLeaveModifiedAndInterruptedPressesToMacOS() {
    let interceptor = MediaKeyInterceptor()
    var canAdjust = true
    var adjustments = 0
    interceptor.onKey = { _ in
        guard canAdjust else { return false }
        adjustments += 1
        return true
    }

    #expect(!interceptor.consume(.brightnessUp, phase: .down(isRepeat: false, unmodified: false)))
    #expect(!interceptor.consume(.brightnessUp, phase: .down(isRepeat: true, unmodified: true)))
    #expect(!interceptor.consume(.brightnessUp, phase: .up))

    #expect(interceptor.consume(.brightnessUp, phase: .down(isRepeat: false, unmodified: true)))
    canAdjust = false
    #expect(!interceptor.consume(.brightnessUp, phase: .down(isRepeat: true, unmodified: true)))
    canAdjust = true
    #expect(!interceptor.consume(.brightnessUp, phase: .down(isRepeat: true, unmodified: true)))
    #expect(!interceptor.consume(.brightnessUp, phase: .up))
    #expect(adjustments == 1)
}

@Test @MainActor func mediaHUDKeepsSettingsCurrentWithoutInterruptingPanels() {
    let model = IslandModel()
    model.updateAudioOutput(AudioOutput(routeID: 1, level: 0.25, isMuted: false), showsFeedback: true)
    model.updateAudioOutput(AudioOutput(routeID: 2, level: 0.75, isMuted: false), showsFeedback: true)
    #expect(model.hud == nil)

    model.updateAudioOutput(AudioOutput(routeID: 2, level: 0.5, isMuted: false), showsFeedback: false)
    #expect(model.hud == nil)
    #expect(model.volume == 0.5)

    model.keyboardOpen = true
    model.updateBrightness(0.5, showsFeedback: true)
    #expect(model.hud == nil)
    model.updateBrightness(nil, showsFeedback: false)
    #expect(model.brightness == nil)
    model.keyboardOpen = false

    model.presentationSuppressed = true
    #expect(!model.canShowSystemLevel(at: .now))
    model.updateAudioOutput(AudioOutput(routeID: 2, level: 0.5, isMuted: true), showsFeedback: true)
    #expect(model.muted)
    #expect(model.hud == nil)
    model.presentationSuppressed = false

    model.updateAudioOutput(AudioOutput(routeID: 2, level: 1, isMuted: false), showsFeedback: true)
    #expect(model.hud == .volume(1, muted: false))
    model.updateBrightness(0.25, showsFeedback: true)
    #expect(model.hud == .brightness(0.25))
    model.flash(.agentInput("Build"))
    model.updateBrightness(0.75, showsFeedback: true)
    #expect(model.hud == .agentInput("Build"))
    #expect(model.brightness == 0.75)
}
