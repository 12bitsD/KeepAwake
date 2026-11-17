import AppKit
import CoreGraphics
import Darwin
import Foundation
import IOKit

typealias IOAVServiceRef = CFTypeRef

@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(
    _ allocator: CFAllocator?,
    _ service: io_service_t
) -> Unmanaged<CFTypeRef>?

@_silgen_name("IOAVServiceReadI2C")
private func IOAVServiceReadI2C(
    _ service: CFTypeRef,
    _ chipAddress: UInt32,
    _ offset: UInt32,
    _ outputBuffer: UnsafeMutableRawPointer,
    _ outputBufferSize: UInt32
) -> IOReturn

@_silgen_name("IOAVServiceWriteI2C")
private func IOAVServiceWriteI2C(
    _ service: CFTypeRef,
    _ chipAddress: UInt32,
    _ offset: UInt32,
    _ inputBuffer: UnsafeMutableRawPointer,
    _ inputBufferSize: UInt32
) -> IOReturn

struct DisplayBrightnessValue: Codable {
    let normalized: Double
    let rawValue: UInt32
    let maxValue: UInt32
}

enum DisplayServices {
    private typealias GetFunction = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFunction = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen(
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
        RTLD_LAZY
    )
    private static let getBrightness: GetFunction? = symbol("DisplayServicesGetBrightness", as: GetFunction.self)
    private static let setBrightness: SetFunction? = symbol("DisplayServicesSetBrightness", as: SetFunction.self)

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let address = dlsym(handle, name) else { return nil }
        return unsafeBitCast(address, to: T.self)
    }

    static func read(displayID: CGDirectDisplayID) -> DisplayBrightnessValue? {
        guard let getBrightness else { return nil }
        var brightness: Float = 0
        guard getBrightness(displayID, &brightness) == 0, brightness.isFinite else { return nil }
        let normalized = min(max(Double(brightness), 0), 1)
        return DisplayBrightnessValue(
            normalized: normalized,
            rawValue: UInt32((normalized * 1_000_000).rounded()),
            maxValue: 1_000_000
        )
    }

    static func set(displayID: CGDirectDisplayID, normalized: Double) -> Bool {
        guard let setBrightness else { return false }
        let value = Float(min(max(normalized, 0), 1))
        return setBrightness(displayID, value) == 0
    }
}

final class DDCLink {
    private let service: IOAVServiceRef

    init(service: IOAVServiceRef) {
        self.service = service
    }

    func readBrightness() -> DisplayBrightnessValue? {
        for attempt in 0..<4 {
            if attempt > 0 {
                usleep(20_000)
            }
            guard writePacket([0x01, 0x10]) else { continue }
            usleep(50_000)

            var reply = [UInt8](repeating: 0, count: 12)
            let succeeded = reply.withUnsafeMutableBytes { buffer in
                IOAVServiceReadI2C(service, 0x37, 0, buffer.baseAddress!, UInt32(buffer.count))
            } == KERN_SUCCESS
            guard succeeded,
                  reply[0] == 0x6e,
                  reply[2] == 0x02,
                  reply[3] == 0x00,
                  reply[4] == 0x10,
                  checksum(seed: 0x50, bytes: Array(reply.prefix(10))) == reply[10]
            else { continue }

            let maximum = UInt16(reply[6]) << 8 | UInt16(reply[7])
            let current = UInt16(reply[8]) << 8 | UInt16(reply[9])
            guard maximum > 0 else { continue }
            let value = DisplayBrightnessValue(
                normalized: min(max(Double(current) / Double(maximum), 0), 1),
                rawValue: UInt32(current),
                maxValue: UInt32(maximum)
            )
            usleep(50_000)
            return value
        }
        return nil
    }

    func setBrightness(rawValue: UInt32) -> Bool {
        let value = UInt16(min(rawValue, UInt32(UInt16.max)))
        for attempt in 0..<3 {
            if attempt > 0 {
                usleep(20_000)
            }
            if writePacket([0x03, 0x10, UInt8(value >> 8), UInt8(value & 0xff)]) {
                usleep(20_000)
                return true
            }
        }
        return false
    }

    private func writePacket(_ payload: [UInt8]) -> Bool {
        usleep(10_000)
        var packet = [UInt8(0x80 | payload.count)] + payload + [0]
        packet[packet.count - 1] = checksum(seed: 0x6e ^ 0x51, bytes: Array(packet.dropLast()))
        let status = packet.withUnsafeMutableBytes { buffer in
            IOAVServiceWriteI2C(service, 0x37, 0x51, buffer.baseAddress!, UInt32(buffer.count))
        }
        return status == KERN_SUCCESS
    }

    private func checksum(seed: UInt8, bytes: [UInt8]) -> UInt8 {
        bytes.reduce(seed) { $0 ^ $1 }
    }
}

enum GammaController {
    private struct Table {
        let red: [CGGammaValue]
        let green: [CGGammaValue]
        let blue: [CGGammaValue]
        let count: UInt32
    }

    private static var baselines: [CGDirectDisplayID: Table] = [:]

    static func setMinimum(displayID: CGDirectDisplayID) -> Bool {
        if baselines[displayID] == nil {
            var red = [CGGammaValue](repeating: 0, count: 256)
            var green = [CGGammaValue](repeating: 0, count: 256)
            var blue = [CGGammaValue](repeating: 0, count: 256)
            var count: UInt32 = 0
            guard CGGetDisplayTransferByTable(displayID, 256, &red, &green, &blue, &count) == .success,
                  count > 0
            else { return false }
            baselines[displayID] = Table(red: red, green: green, blue: blue, count: count)
        }

        var black = [CGGammaValue](repeating: 0, count: 256)
        let succeeded = CGSetDisplayTransferByTable(displayID, 256, &black, &black, &black) == .success
        return succeeded
    }

    static func restore(displayID: CGDirectDisplayID) -> Bool {
        guard let table = baselines[displayID] else { return true }
        var red = table.red
        var green = table.green
        var blue = table.blue
        let succeeded = CGSetDisplayTransferByTable(
            displayID,
            table.count,
            &red,
            &green,
            &blue
        ) == .success
        if succeeded {
            baselines.removeValue(forKey: displayID)
        }
        return succeeded
    }
}

enum DisplayBrightnessBackend {
    case displayServices(CGDirectDisplayID)
    case ddc(DDCLink)
    case gamma(CGDirectDisplayID)

    func read() -> DisplayBrightnessValue? {
        switch self {
        case .displayServices(let displayID):
            DisplayServices.read(displayID: displayID)
        case .ddc(let link):
            link.readBrightness()
        case .gamma:
            nil
        }
    }

    func setMinimum() -> Bool {
        switch self {
        case .displayServices(let displayID):
            DisplayServices.set(displayID: displayID, normalized: 0)
        case .ddc(let link):
            link.setBrightness(rawValue: 0)
        case .gamma(let displayID):
            GammaController.setMinimum(displayID: displayID)
        }
    }

    func restore(_ value: DisplayBrightnessValue) -> Bool {
        switch self {
        case .displayServices(let displayID):
            DisplayServices.set(displayID: displayID, normalized: value.normalized)
        case .ddc(let link):
            link.setBrightness(rawValue: value.rawValue)
        case .gamma(let displayID):
            GammaController.restore(displayID: displayID)
        }
    }
}

struct ManagedDisplay {
    let id: CGDirectDisplayID
    let persistentID: String
    let name: String
    let backend: DisplayBrightnessBackend
}

struct DisplayDiscoveryResult {
    let displays: [ManagedDisplay]
    let unsupportedNames: [String]
}

private struct DisplayProductIdentity: Hashable {
    let vendor: UInt32
    let model: UInt32
    let serial: UInt32
}

enum DisplayDiscovery {
    static func discover(names: [CGDirectDisplayID: String]) -> DisplayDiscoveryResult {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == CGError.success, count > 0 else {
            return DisplayDiscoveryResult(displays: [], unsupportedNames: [])
        }

        var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displayIDs, &count) == CGError.success else {
            return DisplayDiscoveryResult(displays: [], unsupportedNames: [])
        }

        let productTokens = framebufferTokensByProduct()
        let avServices = avServicesByToken()
        var displays: [ManagedDisplay] = []
        let unsupportedNames: [String] = []

        for id in displayIDs.prefix(Int(count)) {
            if CGDisplayIsInMirrorSet(id) != 0, CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay {
                continue
            }

            let isBuiltin = CGDisplayIsBuiltin(id) != 0
            let identity = DisplayProductIdentity(
                vendor: CGDisplayVendorNumber(id),
                model: CGDisplayModelNumber(id),
                serial: CGDisplaySerialNumber(id)
            )
            let name = names[id] ?? (isBuiltin ? "内置显示器" : String(format: "外接显示器 %04X-%04X", identity.vendor, identity.model))
            let token = uniqueToken(for: identity, in: productTokens)
            let persistentID = persistentIdentifier(id: id, identity: identity, token: token, isBuiltin: isBuiltin)

            if isBuiltin || identity.vendor == 0x0610,
               DisplayServices.read(displayID: id) != nil {
                displays.append(ManagedDisplay(
                    id: id,
                    persistentID: persistentID,
                    name: name,
                    backend: .displayServices(id)
                ))
                continue
            }

            if !isBuiltin,
               let token,
               let service = avServices[token] {
                let link = DDCLink(service: service)
                if link.readBrightness() != nil {
                    displays.append(ManagedDisplay(
                        id: id,
                        persistentID: persistentID,
                        name: name,
                        backend: .ddc(link)
                    ))
                    continue
                }
            }

            displays.append(ManagedDisplay(
                id: id,
                persistentID: persistentID,
                name: name,
                backend: .gamma(id)
            ))
        }

        return DisplayDiscoveryResult(displays: displays, unsupportedNames: unsupportedNames)
    }

    private static func persistentIdentifier(
        id: CGDirectDisplayID,
        identity: DisplayProductIdentity,
        token: String?,
        isBuiltin: Bool
    ) -> String {
        if isBuiltin {
            return "builtin-\(id)"
        }
        return String(
            format: "ext-%04X-%04X-%08X-%@",
            identity.vendor,
            identity.model,
            identity.serial,
            token ?? "unknown"
        )
    }

    private static func uniqueToken(
        for identity: DisplayProductIdentity,
        in table: [DisplayProductIdentity: [String]]
    ) -> String? {
        guard let tokens = table[identity], tokens.count == 1 else { return nil }
        return tokens[0]
    }

    private static func framebufferTokensByProduct() -> [DisplayProductIdentity: [String]] {
        var table: [DisplayProductIdentity: [String]] = [:]
        for className in ["AppleCLCD2", "IOMobileFramebufferShim"] {
            for service in matchingServices(className: className) {
                defer { IOObjectRelease(service) }
                guard let attributes = IORegistryEntryCreateCFProperty(
                    service,
                    "DisplayAttributes" as CFString,
                    kCFAllocatorDefault,
                    0
                )?.takeRetainedValue() as? [String: Any],
                      let product = attributes["ProductAttributes"] as? [String: Any]
                else { continue }
                let matchedName = IORegistryEntryCreateCFProperty(
                    service,
                    "IONameMatched" as CFString,
                    kCFAllocatorDefault,
                    0
                )?.takeRetainedValue() as? String
                guard let token = matchedName.flatMap(framebufferToken) ?? framebufferToken(from: registryPath(service)) else {
                    continue
                }

                let identity = DisplayProductIdentity(
                    vendor: number(product["LegacyManufacturerID"]) ?? number(product["ManufacturerID"]) ?? 0,
                    model: number(product["ProductID"]) ?? 0,
                    serial: number(product["SerialNumber"]) ?? 0
                )
                table[identity, default: []].append(token)
            }
        }
        return table
    }

    private static func avServicesByToken() -> [String: IOAVServiceRef] {
        var table: [String: IOAVServiceRef] = [:]
        for service in matchingServices(className: "DCPAVServiceProxy") {
            defer { IOObjectRelease(service) }
            guard let location = IORegistryEntryCreateCFProperty(
                service,
                "Location" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? String,
                  location == "External",
                  let token = framebufferToken(from: registryPath(service)),
                  let avService = IOAVServiceCreateWithService(kCFAllocatorDefault, service)?.takeRetainedValue()
            else { continue }
            table[token] = avService
        }
        return table
    }

    private static func matchingServices(className: String) -> [io_service_t] {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching(className),
            &iterator
        ) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var services: [io_service_t] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            services.append(service)
        }
        return services
    }

    private static func registryPath(_ entry: io_registry_entry_t) -> String {
        var buffer = [CChar](repeating: 0, count: 4096)
        guard IORegistryEntryGetPath(entry, kIOServicePlane, &buffer) == KERN_SUCCESS else { return "" }
        return String(cString: buffer)
    }

    private static func framebufferToken(from path: String) -> String? {
        for component in path.split(separator: "/") {
            let name = component.split(separator: "@").first.map(String.init) ?? String(component)
            let base = name.split(separator: ":").first.map(String.init)?.split(separator: ",").first.map(String.init) ?? name
            if base.hasPrefix("dispext") || base == "disp0" ||
                (base.hasPrefix("disp") && base.count > 4 && base.dropFirst(4).allSatisfy(\.isNumber)) {
                return base
            }
        }
        return nil
    }

    private static func number(_ value: Any?) -> UInt32? {
        if let number = value as? NSNumber {
            return number.uint32Value
        }
        if let string = value as? String {
            return UInt32(string)
        }
        return nil
    }
}
