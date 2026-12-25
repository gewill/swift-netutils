import XCTest
import NetUtils
#if canImport(SwiftUI)
import SwiftUI
#endif
#if os(Linux)
import Glibc
#else
import Darwin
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
        let candidates = Interface.allInterfaces().filter { interface in
            interface.isUp && interface.isRunning && !interface.isLoopback
        }
        let pointToPoint = candidates.filter { $0.isPointToPoint }
        let others = candidates.filter { !$0.isPointToPoint }
        let ipv4 = Interface.allInterfaces().filter { $0.family == .ipv4 }

        XCTAssertEqual(pointToPoint.count + others.count, candidates.count)
        XCTAssertFalse(ipv4.contains { $0.family == .ipv6 })
    }

    func testGrouping() throws {
        try XCTSkipIf(Interface.allInterfaces().isEmpty, "this machine has no addresses")
        let interfaces = Interface.allInterfaces().filter { $0.index != nil }
        let addressesByIndex = Dictionary(grouping: interfaces, by: \.index)

        XCTAssertFalse(addressesByIndex.isEmpty)
        XCTAssertEqual(addressesByIndex.values.reduce(0) { $0 + $1.count }, interfaces.count)
        for (index, addresses) in addressesByIndex {
            for interface in addresses { XCTAssertEqual(interface.index, index) }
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
        XCTAssertEqual(interfaces.sortedByAddress().map { $0.address }, ["192.0.2.9", "192.0.2.10"])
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

    func firstIPv4Candidate(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
        return interfaces
            .filter { $0.family == .ipv4 && $0.isUp && $0.isRunning }
            .filter { !$0.isLoopback && !$0.isPointToPoint && !$0.isLinkLocal }
            .compactMap { $0.address }
            .first
    }

    func testCreatingInterfaces() {
        let wifi = Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.10",
                                             multicastSupported: true, broadcastAddress: "192.0.2.255")
        let disabled = Interface(name: "en1", family: .ipv4, address: "198.51.100.10", netmask: "255.255.255.0",
                                 running: false, up: false, loopback: false, multicastSupported: true,
                                 broadcastAddress: "198.51.100.255")

        XCTAssertEqual(firstIPv4Candidate(in: [disabled, wifi]), "192.0.2.10")
        XCTAssertNil(firstIPv4Candidate(in: [disabled]))
    }

    /// Each interface before the last one has exactly one reason why the example does not return its address.
    func testCandidateChecksEveryCondition() {
        func interface(_ address: String?, family: Interface.Family = .ipv4, running: Bool = true, up: Bool = true, loopback: Bool = false) -> Interface {
            return Interface(name: "en0", family: family, address: address, netmask: nil, running: running, up: up,
                             loopback: loopback, multicastSupported: true, broadcastAddress: nil)
        }
        class Tunnel: Interface {
            override var isPointToPoint: Bool { return true }
        }
        let interfaces = [
            interface(nil),
            interface("2001:db8::1", family: .ipv6),
            interface("192.0.2.1", running: false),
            interface("192.0.2.2", up: false),
            interface("127.0.0.1", loopback: true),
            Tunnel(name: "utun0", family: .ipv4, address: "192.0.2.3", netmask: nil, running: true, up: true,
                   loopback: false, multicastSupported: true, broadcastAddress: nil),
            interface("169.254.0.1"),
            interface("192.0.2.10"),
        ]

        XCTAssertEqual(firstIPv4Candidate(in: interfaces), "192.0.2.10")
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

    func testOverridingPropertiesOfTunnel() {
        class TunnelInterface: Interface {
            override var isPointToPoint: Bool { return true }
            override var destinationAddress: String? { return "198.51.100.2" }
            override var index: UInt32? { return 7 }
        }
        let tunnel = TunnelInterface(name: "utun0", family: .ipv4, address: "198.51.100.1", netmask: nil, running: true,
                                     up: true, loopback: false, multicastSupported: true, broadcastAddress: nil)

        XCTAssertTrue(tunnel.isPointToPoint)
        XCTAssertEqual(tunnel.destinationAddress, "198.51.100.2")
        XCTAssertEqual(tunnel.index, 7)
    }

    func testZoneOfOwnInterface() {
        let interface = Interface.createTestDummy("en0", family: .ipv6, address: "fe80::1%en0", multicastSupported: true, broadcastAddress: nil)

        XCTAssertEqual(interface.scopedAddress, "fe80::1%en0")
        #if !os(Linux)
        // inet_pton of Darwin puts the index of the interface in the third and fourth byte.
        let loopback = Interface.createTestDummy("lo0", family: .ipv6, address: "fe80::1%lo0", multicastSupported: true, broadcastAddress: nil)
        let index = if_nametoindex("lo0")
        XCTAssertNotEqual(index, 0)
        XCTAssertTrue(loopback.isLinkLocal)
        XCTAssertEqual(loopback.addressBytes ?? [], [0xFE, 0x80, UInt8(index >> 8 & 0xFF), UInt8(index & 0xFF)] + [UInt8](repeating: 0, count: 11) + [1])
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

    struct InterfaceRows: View {
        let interfaces: [Interface]

        var body: some View {
            ForEach(interfaces, id: \.stableID) { interface in
                Text(interface.scopedAddress ?? "-")
            }
        }
    }
    #endif

    // MARK: Completeness

    func testEveryExampleIsCompiled() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        // The tests can also run in an app on a device, which does not have the files of the package.
        try XCTSkipUnless(FileManager.default.fileExists(atPath: tests.path), "the files of the package are not on this device")
        let package = tests.deletingLastPathComponent().deletingLastPathComponent()
        let sources = package.appendingPathComponent("Sources/NetUtils")
        let compiled = try text(ofFilesIn: tests, withExtension: "swift").map { normalized(withoutComments($0)) }
        let documentation = try text(ofFilesIn: sources, withExtension: "swift")
            + text(ofFilesIn: sources.appendingPathComponent("NetUtils.docc"), withExtension: "md")
            + text(ofFilesIn: package, withExtension: "md")

        var count = 0
        for example in documentation.flatMap(swiftExamples) {
            // Parts of a Package.swift file cannot be compiled here.
            if example.hasPrefix("dependencies: [") || example.hasPrefix(".package(url:") { continue }
            count += 1
            let lines = example.components(separatedBy: "\n")
            let imports = lines.filter { $0.hasPrefix("import ") }
            let code = lines.filter { !$0.hasPrefix("import ") }.joined(separator: "\n")
            // Whole lines only, and nothing left open, because a part of the code in a test does not have to compile.
            let isCompiled = compiled.contains { file in
                "\n\(file)\n".contains("\n\(code)\n") && imports.allSatisfy(file.components(separatedBy: "\n").contains)
            }
            XCTAssertTrue(isCompiled, "Not in a test file:\n\(example)")
            for (open, close) in [("{", "}"), ("(", ")"), ("[", "]")] {
                XCTAssertEqual(code.components(separatedBy: open).count, code.components(separatedBy: close).count,
                               "Not complete:\n\(example)")
            }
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
            if let marker = ["///", "*"].first(where: { content == $0 || content.hasPrefix($0 + " ") }) {
                content = content.dropFirst(marker.count).trimmingCharacters(in: .whitespaces)
            }
            if content == "```swift" {
                lines = []
            } else if content == "```" {
                if let lines = lines { examples.append(normalized(lines.joined(separator: "\n"))) }
                lines = nil
            } else {
                lines?.append(content)
            }
        }
        XCTAssertNil(lines, "A code block has no end")
        return examples
    }

    /// Leaves out comments, and code inside `#if`, which may not be compiled. The only condition that counts as compiled is
    /// `canImport(SwiftUI)`, which is true in the tests on macOS. A line comment behind code stays, so an example with one
    /// has to be the same.
    private func withoutComments(_ code: String) -> String {
        var conditions: [Bool] = []
        return withoutBlockComments(code).components(separatedBy: "\n").filter { line in
            let content = line.trimmingCharacters(in: .whitespaces)
            if content.hasPrefix("#if") {
                conditions.append(content == "#if canImport(SwiftUI)")
            } else if content.hasPrefix("#else") {
                conditions[conditions.count - 1] = false
            } else if content.hasPrefix("#endif") {
                conditions.removeLast()
            }
            return !conditions.contains(false) && !content.hasPrefix("//")
        }.joined(separator: "\n")
    }

    /// Block comments can start and end in the middle of a line, and they can be nested.
    private func withoutBlockComments(_ code: String) -> String {
        var depth = 0
        return code.components(separatedBy: "\n").map { line in
            var result = ""
            var rest = Substring(line)
            var isInString = false
            while let character = rest.first {
                if depth == 0 && !isInString && rest.hasPrefix("//") {
                    return result + rest
                } else if !isInString && rest.hasPrefix("/*") {
                    depth += 1
                    rest = rest.dropFirst(2)
                } else if depth > 0 {
                    let isEnd = rest.hasPrefix("*/")
                    if isEnd { depth -= 1 }
                    rest = rest.dropFirst(isEnd ? 2 : 1)
                } else {
                    // The character after a backslash belongs to it, so an escaped quote does not end a string.
                    let length = character == "\\" ? 2 : 1
                    if character == "\"" { isInString.toggle() }
                    result += rest.prefix(length)
                    rest = rest.dropFirst(length)
                }
            }
            return result
        }.joined(separator: "\n")
    }

    /// Without indentation and empty lines, which are different in a test file.
    private func normalized(_ code: String) -> String {
        return code.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

extension Array where Element == Interface {
    func sortedByAddress() -> [Interface] {
        return sorted { first, second in
            (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
        }
    }
}
