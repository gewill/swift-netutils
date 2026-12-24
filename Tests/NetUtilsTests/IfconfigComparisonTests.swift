#if os(macOS)
import XCTest
import NetUtils

/// Compares `Interface.allInterfaces()` with what `ifconfig` prints. `ifconfig` formats the kernel's answer with
/// its own code, so agreement on netmasks and broadcast addresses does not depend on the parsing in this library.
class IfconfigComparisonTests: XCTestCase {

    func testInterfacesMatchIfconfig() throws {
        // Addresses come and go while the system runs. Only a difference that stays is a failure.
        var differences: [String] = []
        for _ in 0..<3 {
            differences = try self.differences()
            if differences.isEmpty { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail(differences.joined(separator: "\n"))
    }

    private struct Row {
        let netmask: String?
        let prefixLength: Int?
        let broadcast: String?
    }

    /// Describes every difference without the addresses involved, so that a failure can be shared as it is.
    private func differences() throws -> [String] {
        let reference = try ifconfigRows()
        let interfaces = Interface.allInterfaces()
        var differences: [String] = []
        if reference.count != interfaces.count {
            differences.append("ifconfig lists \(reference.count) addresses, the library \(interfaces.count)")
        }
        for interface in interfaces {
            let label = "\(interface.name) \(interface.family.toString())"
            guard let bytes = interface.addressBytes else {
                differences.append("\(label): no usable address")
                continue
            }
            guard let row = reference[key(interface.name, bytes)] else {
                differences.append("\(label): ifconfig has no such address")
                continue
            }
            if interface.family == .ipv4 {
                if interface.netmask != row.netmask {
                    differences.append("\(label): netmask \(interface.netmask ?? "nil"), ifconfig \(row.netmask ?? "none")")
                }
                if interface.broadcastAddress != row.broadcast {
                    differences.append("\(label): broadcast address differs from ifconfig")
                }
            }
            else {
                let prefixLength = interface.netmask.flatMap { self.prefixLength(ofIPv6Netmask: $0) }
                if prefixLength != row.prefixLength {
                    differences.append("\(label): netmask \(interface.netmask ?? "nil"), ifconfig prefixlen \(row.prefixLength.map(String.init) ?? "none")")
                }
                if interface.broadcastAddress != nil {
                    differences.append("\(label): unexpected broadcast address")
                }
            }
        }
        return differences
    }

    private func ifconfigRows() throws -> [String: Row] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/ifconfig")
        process.arguments = ["-a"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()

        var rows: [String: Row] = [:]
        var name = ""
        for line in output.split(separator: "\n") {
            let words = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let first = words.first, let firstCharacter = line.first else { continue }
            if firstCharacter != " " && firstCharacter != "\t" {
                name = String(first.dropLast())
                continue
            }
            func word(after keyword: String) -> String? {
                guard let index = words.firstIndex(of: keyword), index + 1 < words.count else { return nil }
                return words[index + 1]
            }
            guard words.count > 1 else { continue }
            if first == "inet", let bytes = self.bytes(AF_INET, words[1]) {
                let netmask = word(after: "netmask").flatMap { UInt32($0.dropFirst(2), radix: 16) }.map {
                    "\($0 >> 24).\(($0 >> 16) & 0xFF).\(($0 >> 8) & 0xFF).\($0 & 0xFF)"
                }
                rows[key(name, bytes)] = Row(netmask: netmask, prefixLength: nil, broadcast: word(after: "broadcast"))
            }
            else if first == "inet6", let bytes = self.bytes(AF_INET6, String(words[1].prefix { $0 != "%" })) {
                rows[key(name, bytes)] = Row(netmask: nil, prefixLength: word(after: "prefixlen").flatMap { Int($0) }, broadcast: nil)
            }
        }
        return rows
    }

    private func key(_ name: String, _ bytes: [UInt8]) -> String {
        return name + "/" + bytes.map { String($0, radix: 16) }.joined(separator: ".")
    }

    private func bytes(_ family: Int32, _ address: String) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: family == AF_INET ? 4 : 16)
        return inet_pton(family, address, &bytes) == 1 ? bytes : nil
    }

    /// The number of leading one bits, or nil for a netmask that is not a run of ones followed by zeros.
    private func prefixLength(ofIPv6Netmask netmask: String) -> Int? {
        guard let bytes = bytes(AF_INET6, netmask) else { return nil }
        let bits = bytes.flatMap { byte in (0..<8).map { (byte >> (7 - $0)) & 1 } }
        let prefixLength = bits.prefix { $0 == 1 }.count
        return bits.dropFirst(prefixLength).contains(1) ? nil : prefixLength
    }
}
#endif
