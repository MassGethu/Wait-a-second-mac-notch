import AudioToolbox
import CoreAudio
import Foundation

struct AudioOutput: Equatable {
    var routeID: AudioDeviceID?
    var name: String?
    var level: Float?
    var isMuted: Bool?
    var canSetVolume = false
    var canSetMute = false
}

/// CoreAudio reports capabilities per output, including devices whose level is fixed by hardware.
@MainActor
final class AudioController {
    var onChange: (AudioOutput) -> Void = { _ in }
    private(set) var state = AudioOutput()
    var volume: Float { state.level ?? 0 }
    var muted: Bool { state.isMuted == true }

    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var device = AudioDeviceID(kAudioObjectUnknown)
    private var listeners: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private var volumeProperty: AudioObjectPropertyAddress?
    private var muteProperty: AudioObjectPropertyAddress?

    func start() {
        guard listeners.isEmpty else { return }
        listen(on: system, at: Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)) { [weak self] in
            self?.attachToDefaultDevice()
        }
        attachToDefaultDevice()
    }

    func stop() {
        removeListeners(on: device)
        removeListeners(on: system)
        device = kAudioObjectUnknown
    }

    private func attachToDefaultDevice() {
        removeListeners(on: device)
        device = read(AudioDeviceID(kAudioObjectUnknown), on: system,
                      at: Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)) ?? kAudioObjectUnknown
        volumeProperty = nil
        muteProperty = nil
        if device != kAudioObjectUnknown {
            for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar,
                             kAudioDevicePropertyMute] {
                var property = Self.address(selector)
                if AudioObjectHasProperty(device, &property) {
                    listen(on: device, at: property) { [weak self] in self?.refresh() }
                }
            }
            listen(on: device, at: Self.address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)) { [weak self] in
                self?.refresh()
            }
        }
        refresh()
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func read<T>(_ initial: T, on object: AudioObjectID, at address: AudioObjectPropertyAddress) -> T? {
        var address = address
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let result = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, pointer)
        }
        return result == noErr ? value : nil
    }

    private func settable(_ property: AudioObjectPropertyAddress) -> Bool {
        var address = property
        var canSet = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(device, &address, &canSet) == noErr && canSet.boolValue
    }

    private func refresh() {
        var output = AudioOutput()
        volumeProperty = nil
        muteProperty = nil
        if device != kAudioObjectUnknown {
            output.routeID = device
            let name = read(nil as Unmanaged<CFString>?, on: device,
                            at: Self.address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)) ?? nil
            output.name = name?.takeRetainedValue() as String?
            for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar] {
                let address = Self.address(selector)
                guard let level = read(Float32(0), on: device, at: address), level.isFinite else { continue }
                if output.level == nil || settable(address) {
                    output.level = min(1, max(0, level))
                    output.canSetVolume = settable(address)
                    volumeProperty = address
                }
                if output.canSetVolume { break }
            }
            let mute = Self.address(kAudioDevicePropertyMute)
            if let value = read(UInt32(0), on: device, at: mute) {
                output.isMuted = value != 0
                output.canSetMute = settable(mute)
                muteProperty = mute
            }
        }
        guard state != output else { return }
        state = output
        onChange(output)
    }

    private func listen(on object: AudioObjectID, at property: AudioObjectPropertyAddress, changed: @escaping @MainActor () -> Void) {
        var address = property
        let block: AudioObjectPropertyListenerBlock = { _, _ in MainActor.assumeIsolated { changed() } }
        if AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr {
            listeners.append((object, address, block))
        }
    }

    private func removeListeners(on object: AudioObjectID) {
        listeners.removeAll { listener in
            guard listener.0 == object else { return false }
            var address = listener.1
            AudioObjectRemovePropertyListenerBlock(object, &address, .main, listener.2)
            return true
        }
    }

    @discardableResult func setVolume(_ level: Float) -> Bool {
        guard level.isFinite, state.canSetVolume, var address = volumeProperty else { return false }
        var value = min(max(level, 0), 1)
        guard AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr else {
            refresh()
            return false
        }
        if muted, value > 0 { _ = setMuted(false) }
        refresh()
        return true
    }

    @discardableResult func toggleMute() -> Bool { setMuted(!muted) }

    private func setMuted(_ on: Bool) -> Bool {
        guard state.canSetMute, var address = muteProperty else { return false }
        var value = UInt32(on ? 1 : 0)
        let result = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        refresh()
        return result == noErr
    }
}
