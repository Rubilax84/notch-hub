import CoreAudio
import Foundation

/// What the Mac is heard through now.
struct OutputDevice {
    private static let all = AudioObjectID(kAudioObjectSystemObject)
    private static var chosen: AudioObjectPropertyAddress { address(kAudioHardwarePropertyDefaultOutputDevice) }

    private let id: AudioObjectID

    /// `nil` when there is none.
    init?() {
        guard let id = Self.number(Self.chosen, of: Self.all), id != kAudioObjectUnknown else { return nil }
        self.id = id
    }

    /// Headphones without a wire sleep, and swallow the first syllable while they wake.
    var isSlowToWake: Bool {
        [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(Self.number(Self.address(kAudioDevicePropertyTransportType), of: id))
    }

    /// Calls `act` when another device is chosen, for as long as what comes back is kept.
    static func whenChanged(_ act: @escaping @Sendable () -> Void) -> AnyObject { Watch(act) }

    private final class Watch {
        private let queue = DispatchQueue(label: "notch-voice.output")
        private let act: AudioObjectPropertyListenerBlock

        init(_ act: @escaping @Sendable () -> Void) {
            self.act = { _, _ in act() }
            var address = OutputDevice.chosen
            AudioObjectAddPropertyListenerBlock(OutputDevice.all, &address, queue, self.act)
        }

        deinit {
            var address = OutputDevice.chosen
            AudioObjectRemovePropertyListenerBlock(OutputDevice.all, &address, queue, act)
        }
    }

    private static func address(_ what: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func number(_ address: AudioObjectPropertyAddress, of object: AudioObjectID) -> UInt32? {
        var address = address, number: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &number) == noErr ? number : nil
    }
}
