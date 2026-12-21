import Foundation
import SystemVitalsCore

/// Reads Apple Silicon temperature sensors through the private IOHID event system (the route Stats uses).
/// Every function is looked up with `dlsym`: if a macOS update removes one, readings are simply empty
/// and the app shows "—" instead of crashing at launch.
final class TemperatureReader {
    private typealias CreateClient = @convention(c) (CFAllocator?) -> Unmanaged<AnyObject>?
    private typealias SetMatching = @convention(c) (AnyObject, CFDictionary) -> Int32
    private typealias CopyServices = @convention(c) (AnyObject) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (AnyObject, CFString) -> Unmanaged<AnyObject>?
    private typealias CopyEvent = @convention(c) (AnyObject, Int64, Int32, Int64) -> Unmanaged<AnyObject>?
    private typealias FloatValue = @convention(c) (AnyObject, Int32) -> Double

    private struct Functions {
        let copyServices: CopyServices
        let copyProperty: CopyProperty
        let copyEvent: CopyEvent
        let floatValue: FloatValue
    }

    /// IOHID constants: vendor sensor page, temperature usage, temperature event type and its field.
    private static let sensorPage = 0xff00
    private static let temperatureUsage = 5
    private static let temperatureEvent: Int64 = 15
    private static let temperatureField: Int32 = 15 << 16

    private let functions: Functions?
    private let client: AnyObject?

    init() {
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW),
            let create: CreateClient = Self.symbol(handle, "IOHIDEventSystemClientCreate"),
            let setMatching: SetMatching = Self.symbol(handle, "IOHIDEventSystemClientSetMatching"),
            let copyServices: CopyServices = Self.symbol(handle, "IOHIDEventSystemClientCopyServices"),
            let copyProperty: CopyProperty = Self.symbol(handle, "IOHIDServiceClientCopyProperty"),
            let copyEvent: CopyEvent = Self.symbol(handle, "IOHIDServiceClientCopyEvent"),
            let floatValue: FloatValue = Self.symbol(handle, "IOHIDEventGetFloatValue"),
            let client = create(kCFAllocatorDefault)?.takeRetainedValue()
        else {
            functions = nil
            client = nil
            return
        }
        let matching = ["PrimaryUsagePage": Self.sensorPage, "PrimaryUsage": Self.temperatureUsage]
        _ = setMatching(client, matching as CFDictionary)
        self.client = client
        functions = Functions(
            copyServices: copyServices, copyProperty: copyProperty, copyEvent: copyEvent, floatValue: floatValue)
    }

    func readings() -> [SensorReading] {
        guard let functions, let client,
            let services = functions.copyServices(client)?.takeRetainedValue() as? [AnyObject]
        else { return [] }
        return services.compactMap { service in
            guard let event = functions.copyEvent(service, Self.temperatureEvent, 0, 0)?.takeRetainedValue()
            else { return nil }
            let name = functions.copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String
            return SensorReading(name: name ?? "", celsius: functions.floatValue(event, Self.temperatureField))
        }
    }

    private static func symbol<T>(_ handle: UnsafeMutableRawPointer, _ name: String) -> T? {
        dlsym(handle, name).map { unsafeBitCast($0, to: T.self) }
    }
}
