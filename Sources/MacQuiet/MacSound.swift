import Announcing
import AudioToolbox
import CoreAudio
import Darwin

/// What the Mac hears and is heard through now.
struct MacSound {
    /// A program that records.
    struct Recorder: Equatable {
        let process: pid_t
        let bundle: String?
    }

    /// `nil` where nobody tells: many displays have no volume of their own.
    struct Output: Equatable {
        var isMuted: Bool?
        var volume: Float?
    }

    /// It waits for "Siri", all day long and for nobody to talk.
    static let listeners: Set<String> = ["com.apple.CoreSpeech", "com.apple.corespeechd"]

    let recorders: [Recorder]
    /// `nil` when there is none.
    let output: Output?

    init(recorders: [Recorder], output: Output?) { (self.recorders, self.output) = (recorders, output) }

    /// Asked by program and not by device: a headset is used as a whole, also by whoever only plays. Needs no permission, and hears nothing.
    init() {
        let programs: [AudioObjectID] = Audio.all(kAudioHardwarePropertyProcessObjectList, of: AudioObjectID(kAudioObjectSystemObject))
        recorders = programs.compactMap { program in
            guard Audio.value(kAudioProcessPropertyIsRunningInput, of: program, UInt32(0)) == 1, let process = Audio.value(kAudioProcessPropertyPID, of: program, pid_t(0)) else { return nil }
            return Recorder(process: process, bundle: Audio.text(kAudioProcessPropertyBundleID, of: program))
        }
        let chosen = Audio.value(kAudioHardwarePropertyDefaultOutputDevice, of: AudioObjectID(kAudioObjectSystemObject), AudioObjectID(kAudioObjectUnknown))
        output = chosen.flatMap { $0 == kAudioObjectUnknown ? nil : $0 }.map { device in
            Output(
                isMuted: Audio.value(kAudioDevicePropertyMute, of: device, UInt32(0), scope: kAudioObjectPropertyScopeOutput).map { $0 != 0 },
                volume: Audio.value(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, of: device, Float32(0), scope: kAudioObjectPropertyScopeOutput)
            )
        }
    }

    var reasons: Set<Quiet.Reason> { reasons(isOurs: Self.isOurs) }

    /// `isOurs` tells whether the hub has started it, or is it.
    func reasons(isOurs: (pid_t) -> Bool) -> Set<Quiet.Reason> {
        var reasons: Set<Quiet.Reason> = []
        if recorders.contains(where: { !isOurs($0.process) && !($0.bundle.map(Self.listeners.contains) ?? false) }) { reasons.insert(.call) }
        if output == nil || output?.isMuted == true || output?.volume == 0 { reasons.insert(.noSound) }
        return reasons
    }

    private static func isOurs(_ process: pid_t) -> Bool {
        var facts = proc_bsdshortinfo()
        let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        return process == getpid() || proc_pidinfo(process, PROC_PIDT_SHORTBSDINFO, 0, &facts, size) == size && facts.pbsi_ppid == UInt32(getpid())
    }
}

/// Questions to Core Audio. What it cannot answer is `nil`, or nothing.
private enum Audio {
    static func value<Value: BitwiseCopyable>(_ what: AudioObjectPropertySelector, of object: AudioObjectID, _ empty: Value, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> Value? {
        var address = address(what, scope), value = empty, size = UInt32(MemoryLayout<Value>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    static func text(_ what: AudioObjectPropertySelector, of object: AudioObjectID) -> String? {
        var address = address(what), text: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &text) == noErr else { return nil }
        return text?.takeRetainedValue() as String?
    }

    static func all(_ what: AudioObjectPropertySelector, of object: AudioObjectID) -> [AudioObjectID] {
        var address = address(what), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var all = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &all) == noErr else { return [] }
        return Array(all.prefix(Int(size) / MemoryLayout<AudioObjectID>.size)) // one may have gone meanwhile
    }

    private static func address(_ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
