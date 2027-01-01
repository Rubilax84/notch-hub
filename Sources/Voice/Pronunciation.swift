import Foundation

/// How English words sound, in the signs of the International Phonetic Alphabet, by espeak-ng. Used by one thread at a time: the library keeps
/// what it works on in places of its own.
struct Pronunciation {
    // speak_lib.h of espeak-ng 1.52
    private typealias Initialize = @convention(c) (_ output: Int32, _ buffer: Int32, _ data: UnsafePointer<CChar>, _ options: Int32) -> Int32
    private typealias SetVoice = @convention(c) (UnsafePointer<CChar>) -> Int32
    private typealias TextToPhonemes = @convention(c) (UnsafeMutablePointer<UnsafeRawPointer?>, _ text: Int32, _ phonemes: Int32) -> UnsafePointer<CChar>?
    private static let synchronous: Int32 = 2, doNotExit: Int32 = 0x8000
    private static let isUTF8: Int32 = 1, isIPA: Int32 = 2

    private let phonemes: TextToPhonemes

    /// `data` is the folder that holds `espeak-ng-data`.
    init(_ library: Library, data: URL) throws(Library.Missing) {
        phonemes = try library.function("espeak_TextToPhonemes", as: TextToPhonemes.self)
        let initialize = try library.function("espeak_Initialize", as: Initialize.self)
        let setVoice = try library.function("espeak_SetVoiceByName", as: SetVoice.self)
        // Without the option it would end the program when something is missing.
        guard initialize(Self.synchronous, 0, data.path(percentEncoded: false), Self.doNotExit) > 0, setVoice("gmw/en-US") == 0 else { throw Library.Missing() }
    }

    func sounds(of text: String) -> String { Punctuation.pronounced(text, by: words) }

    /// Without punctuation. The library takes one clause at a time and moves the pointer behind it.
    private func words(_ text: String) -> String {
        text.withCString { start in
            var rest: UnsafeRawPointer? = UnsafeRawPointer(start), clauses: [String] = []
            while rest != nil { if let clause = phonemes(&rest, Self.isUTF8, Self.isIPA) { clauses.append(String(cString: clause)) } }
            return clauses.joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
    }
}
