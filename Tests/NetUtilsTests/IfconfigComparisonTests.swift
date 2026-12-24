#if os(macOS)
import XCTest
import NetUtils

/// Compares `Interface.allInterfaces()` with what `ifconfig` prints. `ifconfig` formats the kernel's answer with
/// its own code, so agreement on netmasks, flags and other addresses does not depend on the parsing in this library.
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
        let index: UInt32?
        let isPointToPoint: Bool
        let destination: [UInt8]?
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
            if interface.index == nil || interface.index != row.index {
                differences.append("\(label): index \(interface.index.map(String.init) ?? "nil"), ifconfig \(row.index.map(String.init) ?? "none")")
            }
            if interface.isPointToPoint != row.isPointToPoint {
                differences.append("\(label): isPointToPoint \(interface.isPointToPoint), ifconfig \(row.isPointToPoint)")
            }
            let destination = interface.destinationAddress.flatMap { self.bytes(interface.family == .ipv4 ? AF_INET : AF_INET6, $0) }
            if destination != row.destination || (destination == nil) != (interface.destinationAddress == nil) {
                differences.append("\(label): destination address differs from ifconfig")
            }
            if interface.prefixLength != row.prefixLength {
                differences.append("\(label): prefix length \(interface.prefixLength.map(String.init) ?? "nil"), ifconfig \(row.prefixLength.map(String.init) ?? "none")")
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
        process.arguments = ["-av"] // -v adds the index
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()

        var rows: [String: Row] = [:]
        var name = ""
        var index: UInt32?
        var isPointToPoint = false
        for line in output.split(separator: "\n") {
            let words = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let first = words.first, let firstCharacter = line.first else { continue }
            func word(after keyword: String) -> String? {
                guard let index = words.firstIndex(of: keyword), index + 1 < words.count else { return nil }
                return words[index + 1]
            }
            if firstCharacter != " " && firstCharacter != "\t" {
                name = String(first.dropLast())
                index = word(after: "index").flatMap { UInt32($0) }
                isPointToPoint = line.contains("POINTOPOINT")
                continue
            }
            guard words.count > 1 else { continue }
            if first == "inet", let bytes = self.bytes(AF_INET, words[1]) {
                let mask = word(after: "netmask").flatMap { UInt32($0.dropFirst(2), radix: 16) }
                let netmask = mask.map {
                    "\($0 >> 24).\(($0 >> 16) & 0xFF).\(($0 >> 8) & 0xFF).\($0 & 0xFF)"
                }
                // The mask is contiguous if all of its ones are leading ones.
                let prefixLength = mask.flatMap { (~$0).leadingZeroBitCount == $0.nonzeroBitCount ? $0.nonzeroBitCount : nil }
                rows[key(name, bytes)] = Row(netmask: netmask, prefixLength: prefixLength,
                                             broadcast: word(after: "broadcast"), index: index, isPointToPoint: isPointToPoint,
                                             destination: word(after: "-->").flatMap { self.bytes(AF_INET, $0) })
            }
            else if first == "inet6", let bytes = self.bytes(AF_INET6, String(words[1].prefix { $0 != "%" })) {
                rows[key(name, bytes)] = Row(netmask: nil, prefixLength: word(after: "prefixlen").flatMap { Int($0) }, broadcast: nil,
                                             index: index, isPointToPoint: isPointToPoint,
                                             destination: word(after: "-->").flatMap { self.bytes(AF_INET6, String($0.prefix { $0 != "%" })) })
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
}
#endif
