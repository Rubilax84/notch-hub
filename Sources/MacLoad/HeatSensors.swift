import Foundation

/// The temperature sensors IOKit knows, through functions that are not in the public documentation.
/// Which one lies where is not told, and differs from chip to chip.
final class HeatSensors {
    static let library = "/System/Library/Frameworks/IOKit.framework/IOKit"
    private static let temperature: Int64 = 15

    private let functions: Functions
    private let client: CFTypeRef // the services live as long as it does
    private let services: [CFTypeRef]

    init?(library: String = HeatSensors.library) {
        guard let functions = try? Functions(library: library), let client = functions.create(kCFAllocatorDefault)?.takeRetainedValue() else { return nil }
        _ = functions.setMatching(client, ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 5] as CFDictionary)
        let all = functions.services(client)?.takeRetainedValue() as? [CFTypeRef] ?? []
        // Those in the chip, not those of the battery or the disk.
        let inside = all.filter { (functions.property($0, "Product" as CFString)?.takeRetainedValue() as? String)?.contains("tdie") == true }
        guard !inside.isEmpty else { return nil }
        self.functions = functions
        self.client = client
        services = inside
    }

    func temperatures() -> [Double] {
        services.compactMap { service in
            guard let event = functions.event(service, Self.temperature, 0, 0)?.takeRetainedValue() else { return nil }
            return functions.value(event, Int32(Self.temperature << 16))
        }
    }

    private struct Functions {
        let create: @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
        let setMatching: @convention(c) (CFTypeRef, CFDictionary) -> Int32
        let services: @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
        let property: @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
        let event: @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
        let value: @convention(c) (CFTypeRef, Int32) -> Double

        /// All of them or none.
        init(library: String) throws {
            let library = try PrivateLibrary(library)
            create = try library.function("IOHIDEventSystemClientCreate")
            setMatching = try library.function("IOHIDEventSystemClientSetMatching")
            services = try library.function("IOHIDEventSystemClientCopyServices")
            property = try library.function("IOHIDServiceClientCopyProperty")
            event = try library.function("IOHIDServiceClientCopyEvent")
            value = try library.function("IOHIDEventGetFloatValue")
        }
    }
}
