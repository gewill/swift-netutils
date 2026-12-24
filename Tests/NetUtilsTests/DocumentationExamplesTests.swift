import XCTest
import NetUtils
#if canImport(SwiftUI)
import SwiftUI
#endif

/// The examples of the documentation, so that they are compiled. `testEveryExampleIsCompiled` checks that each Swift
/// example in the documentation is also in one of the test files.
class DocumentationExamplesTests: XCTestCase {

    // MARK: Listing and filtering

    func testOverview() {
        // The overview prints real addresses, which should not end up in the log of a test. So it only gets compiled.
        func overview() {
            for interface in Interface.allInterfaces() where interface.isUp && !interface.isLoopback {
                print(interface.name, interface.family.toString(), interface.address ?? "-")
            }
        }
        _ = overview
    }

    func testFilters() {
        let usable = Interface.allInterfaces().filter { interface in
            interface.isUp && interface.isRunning && !interface.isLoopback
        }
        let tunnels = usable.filter { $0.isPointToPoint }
        let others = usable.filter { !$0.isPointToPoint }
        let ipv4 = Interface.allInterfaces().filter { $0.family == .ipv4 }

        XCTAssertEqual(tunnels.count + others.count, usable.count)
        XCTAssertFalse(ipv4.contains { $0.family == .ipv6 })
    }

    func testGrouping() {
        let addressesByIndex = Dictionary(grouping: Interface.allInterfaces(), by: \.index)

        for (_, addresses) in addressesByIndex {
            XCTAssertEqual(Set(addresses.map { $0.isLoopback }).count, 1)
        }
    }

    // MARK: Values

    func testSortingByBytes() {
        let interfaces = ["192.0.2.10", "192.0.2.9"].map {
            Interface.createTestDummy("en0", family: .ipv4, address: $0, multicastSupported: true, broadcastAddress: nil)
        }
        let sorted = interfaces.sorted { first, second in
            (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
        }

        XCTAssertEqual(sorted.map { $0.address }, ["192.0.2.9", "192.0.2.10"])
        XCTAssertLessThan("192.0.2.10", "192.0.2.9")
    }

    func testPrefixNotation() {
        let interface = Interface(name: "en0", family: .ipv4, address: "192.0.2.10", netmask: "255.255.255.0",
                                  running: true, up: true, loopback: false, multicastSupported: true,
                                  broadcastAddress: "192.0.2.255")
        var lines: [String] = []
        func print(_ line: String) { lines.append(line) }

        if let address = interface.address, let prefixLength = interface.prefixLength {
            print("\(address)/\(prefixLength)")
        }

        XCTAssertEqual(lines, ["192.0.2.10/24"])
    }

    func testFindingAddedAddresses() {
        func dummy(_ address: String) -> Interface {
            return Interface.createTestDummy("en0", family: .ipv4, address: address, multicastSupported: true, broadcastAddress: nil)
        }
        let old = [dummy("192.0.2.10")]
        let new = [dummy("192.0.2.10"), dummy("192.0.2.20")]

        let before = Set(old.map { $0.stableID })
        let added = new.filter { !before.contains($0.stableID) }

        XCTAssertEqual(added.map { $0.address }, ["192.0.2.20"])
    }

    // MARK: Testing

    func firstUsableIPv4Address(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
        return interfaces.first { interface in
            interface.family == .ipv4 && interface.isUp && interface.isRunning
                && !interface.isLoopback && !interface.isLinkLocal
        }?.address
    }

    func testCreatingInterfaces() {
        let wifi = Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.10",
                                             multicastSupported: true, broadcastAddress: "192.0.2.255")
        let disabled = Interface(name: "en1", family: .ipv4, address: "198.51.100.10", netmask: "255.255.255.0",
                                 running: false, up: false, loopback: false, multicastSupported: true,
                                 broadcastAddress: "198.51.100.255")

        XCTAssertEqual(firstUsableIPv4Address(in: [disabled, wifi]), "192.0.2.10")
        XCTAssertNil(firstUsableIPv4Address(in: [disabled]))
    }

    func testValuesOfTestDummy() {
        let dummy = Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.10", multicastSupported: true, broadcastAddress: nil)

        XCTAssertTrue(dummy.isUp && dummy.isRunning)
        XCTAssertFalse(dummy.isLoopback || dummy.isPointToPoint)
        XCTAssertNil(dummy.netmask)
        XCTAssertNil(dummy.prefixLength)
        XCTAssertNil(dummy.destinationAddress)
        XCTAssertNil(dummy.index)
    }

    func testOverridingPointToPoint() {
        class TunnelInterface: Interface {
            override var isPointToPoint: Bool { return true }
        }
        let tunnel = TunnelInterface(name: "utun0", family: .ipv4, address: "198.51.100.1", netmask: nil, running: true,
                                     up: true, loopback: false, multicastSupported: true, broadcastAddress: nil)

        XCTAssertTrue(tunnel.isPointToPoint)
    }

    func testZoneOfOwnInterface() {
        let interface = Interface.createTestDummy("en0", family: .ipv6, address: "fe80::1%en0", multicastSupported: true, broadcastAddress: nil)

        XCTAssertEqual(interface.scopedAddress, "fe80::1%en0")
        #if !os(Linux)
        // inet_pton of Darwin puts the index of the interface in the address. The index of lo0 fits in one byte.
        let loopback = Interface.createTestDummy("lo0", family: .ipv6, address: "fe80::1%lo0", multicastSupported: true, broadcastAddress: nil)
        let index = UInt8(truncatingIfNeeded: if_nametoindex("lo0"))
        XCTAssertTrue(loopback.isLinkLocal)
        XCTAssertEqual(loopback.addressBytes ?? [], [0xFE, 0x80, 0, index] + [UInt8](repeating: 0, count: 11) + [1])
        #else
        XCTAssertFalse(interface.isLinkLocal)
        XCTAssertNil(interface.addressBytes)
        #endif
    }

    // MARK: Using values elsewhere

    struct AddressRow: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let address: String

        init(_ interface: Interface) {
            id = interface.stableID
            name = interface.name
            address = interface.scopedAddress ?? "-"
        }
    }

    func testAddressRow() {
        let first = Interface.createTestDummy("en0", family: .ipv6, address: "fe80::1", multicastSupported: true, broadcastAddress: nil)
        let second = Interface.createTestDummy("en0", family: .ipv6, address: "fe80::1", multicastSupported: true, broadcastAddress: nil)

        XCTAssertEqual(AddressRow(first), AddressRow(second))
        XCTAssertEqual(AddressRow(first).address, "fe80::1%en0")
    }

    #if canImport(SwiftUI)
    struct InterfaceList: View {
        @State private var interfaces: [Interface] = []

        var body: some View {
            List(interfaces, id: \.stableID) { interface in
                VStack(alignment: .leading) {
                    Text(interface.name)
                    Text(interface.scopedAddress ?? "-").font(.footnote)
                }
            }
            .onAppear { interfaces = Interface.allInterfaces() }
            .refreshable { interfaces = Interface.allInterfaces() }
        }
    }
    #endif

    // MARK: Completeness

    func testEveryExampleIsCompiled() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let sources = tests.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/NetUtils")
        let compiled = try text(ofFilesIn: tests, withExtension: "swift").map(normalized).joined(separator: "\n")
        let documentation = try text(ofFilesIn: sources, withExtension: "swift")
            + text(ofFilesIn: sources.appendingPathComponent("NetUtils.docc"), withExtension: "md")

        var count = 0
        for example in documentation.flatMap(swiftExamples) where !example.contains(".package(url:") {
            count += 1
            XCTAssertTrue(compiled.contains(example), "Not in a test file:\n\(example)")
        }
        XCTAssertGreaterThan(count, 0)
    }

    private func text(ofFilesIn directory: URL, withExtension fileExtension: String) throws -> [String] {
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == fileExtension }
            .map { try String(contentsOf: $0, encoding: .utf8) }
    }

    /// The code blocks marked as Swift, both in Markdown files and in documentation comments.
    private func swiftExamples(in text: String) -> [String] {
        var examples: [String] = []
        var lines: [String]?
        for line in text.components(separatedBy: "\n") {
            var content = line.trimmingCharacters(in: .whitespaces)
            if content == "*" || content.hasPrefix("* ") { content = String(content.dropFirst(2)) }
            content = content.trimmingCharacters(in: .whitespaces)
            if content == "```swift" {
                lines = []
            } else if content == "```" {
                if let lines = lines { examples.append(normalized(lines.joined(separator: "\n"))) }
                lines = nil
            } else {
                lines?.append(content)
            }
        }
        return examples
    }

    /// Without indentation, empty lines and imports, which are different in a test file.
    private func normalized(_ code: String) -> String {
        return code.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("import ") }
            .joined(separator: "\n")
    }
}
