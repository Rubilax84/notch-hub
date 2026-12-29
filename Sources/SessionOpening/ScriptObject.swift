import CoreServices
import Foundation

/// An object of a scriptable app, as events name it: "every tab of every window".
struct ScriptObject {
    typealias Code = UInt32

    let descriptor: NSAppleEventDescriptor

    /// One that the app has told of.
    init?(_ descriptor: NSAppleEventDescriptor) {
        guard descriptor.descriptorType == typeObjectSpecifier else { return nil }
        self.descriptor = descriptor
    }

    private init(_ kind: Code, form: Int, data: NSAppleEventDescriptor, of owner: ScriptObject?) {
        let parts = NSAppleEventDescriptor.record()
        parts.setDescriptor(NSAppleEventDescriptor(typeCode: kind), forKeyword: AEKeyword(keyAEDesiredClass))
        parts.setDescriptor(NSAppleEventDescriptor(enumCode: Code(form)), forKeyword: AEKeyword(keyAEKeyForm))
        parts.setDescriptor(data, forKeyword: AEKeyword(keyAEKeyData))
        parts.setDescriptor(owner?.descriptor ?? .null(), forKeyword: AEKeyword(keyAEContainer))
        descriptor = parts.coerce(toDescriptorType: typeObjectSpecifier)!
    }

    /// Without an owner those of the app itself.
    static func every(_ kind: Code, of owner: ScriptObject? = nil) -> ScriptObject {
        var all = Code(kAEAll)
        let data = NSAppleEventDescriptor(descriptorType: DescType(typeAbsoluteOrdinal), bytes: &all, length: 4)!
        return ScriptObject(kind, form: formAbsolutePosition, data: data, of: owner)
    }

    func property(_ code: Code) -> ScriptObject {
        ScriptObject(Code(cProperty), form: formPropertyID, data: NSAppleEventDescriptor(typeCode: code), of: self)
    }

    var kind: Code? { descriptor.forKeyword(AEKeyword(keyAEDesiredClass))?.typeCodeValue }
    var owner: ScriptObject? { descriptor.forKeyword(AEKeyword(keyAEContainer)).flatMap(ScriptObject.init) }
}
