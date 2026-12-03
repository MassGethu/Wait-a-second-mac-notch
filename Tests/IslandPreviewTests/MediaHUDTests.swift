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
