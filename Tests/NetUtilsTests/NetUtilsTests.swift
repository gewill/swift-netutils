//  Copyright (c) 2015 Stefan van den Oord. All rights reserved.

import XCTest
import NetUtils
#if os(Linux)
    import Glibc
#else
    import Darwin
#endif

class NetUtilsTests: XCTestCase {

    func testAllInterfaces() throws {
        #if os(Linux)
            let loopback = "lo"
        #else
            let loopback = "lo0"
        #endif
        // This asks the system and not the library, so a result without the loopback address is still a failure.
        try XCTSkipUnless(entriesOfTheSystem().contains("\(loopback) IPv4"), "this machine has no IPv4 loopback address")
        let interfaces = Interface.allInterfaces()
        dumpInterfaces(interfaces: interfaces)
        XCTAssertTrue(interfaces.contains { $0.isLoopback && $0.address == "127.0.0.1" })
    }

    /// A machine without a network only has loopback addresses. `testOneResultForEveryAddressOfTheSystem` checks that the
    /// library does not lose an address, so nothing is missed if this test is skipped.
    func testNonLoopbackIPV4Interfaces() throws {
        let interfaces = Interface.allInterfaces()
        let filtered = interfaces.filter { ($0.family == .ipv4 && !$0.isLoopback) }
        dumpInterfaces(interfaces: filtered)
        try XCTSkipIf(filtered.isEmpty, "this machine has no IPv4 address except for loopback")
        for interface in filtered {
            XCTAssertEqual(interface.addressBytes?.count, 4, interface.name)
        }
    }

    /// The index comes from the list of the system. It has to be the number that the system has for the name.
    func testIndexIsTheNumberOfTheName() throws {
        try XCTSkipIf(entriesOfTheSystem().isEmpty, "this machine has no addresses")
        // The interfaces can change between the two calls, so a difference only counts if it stays.
        var differences: [String] = []
        for _ in 0..<3 {
            let interfaces = Interface.allInterfaces()
            XCTAssertFalse(interfaces.isEmpty)
            differences = interfaces.filter { interface in
                let expected = if_nametoindex(interface.name)
                return interface.index != (expected == 0 ? nil : expected)
            }.map { $0.name }
            if differences.isEmpty { break }
        }

        XCTAssertEqual(differences, [])
    }

    /// The public function has one result for each IPv4 and IPv6 entry of the system, in the same order. Without this,
    /// nothing notices on Linux if it loses an entry. Whether this test notices entries that are merged depends on the
    /// machine, because that needs an interface with several addresses of a family. The tests with hand-made lists
    /// cover that case.
    func testOneResultForEveryAddressOfTheSystem() throws {
        // The interfaces can change between the two calls, so a difference only counts if it stays.
        var expected: [String] = []
        var actual: [String] = []
        for _ in 0..<3 {
            actual = Interface.allInterfaces().map { "\($0.name) \($0.family.toString())" }
            expected = entriesOfTheSystem()
            if actual == expected { break }
        }

        try XCTSkipIf(expected.isEmpty && actual.isEmpty, "this machine has no addresses")
        XCTAssertEqual(actual, expected)
    }

    /// The name and the family of every entry of `getifaddrs` with an IPv4 or IPv6 address. They contain no address, so
    /// that the message of a failure can be shared.
    private func entriesOfTheSystem() -> [String] {
        var list: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var entries: [String] = []
        var current = list
        while let entry = current {
            if let name = entry.pointee.ifa_name, let address = entry.pointee.ifa_addr {
                if address.pointee.sa_family == sa_family_t(AF_INET) {
                    entries.append("\(String(cString: name)) IPv4")
                } else if address.pointee.sa_family == sa_family_t(AF_INET6) {
                    entries.append("\(String(cString: name)) IPv6")
                }
            }
            current = entry.pointee.ifa_next
        }
        return entries
    }

    func testCreateDummyInterface() {
        let i = Interface.createTestDummy("dummyInterface", family: .ipv4, address: "192.0.2.10", multicastSupported: false, broadcastAddress: "192.0.2.255")
        XCTAssertEqual(i.name, "dummyInterface")
        XCTAssertEqual(i.family, Interface.Family.ipv4)
        XCTAssertEqual(i.address, "192.0.2.10")
        XCTAssertFalse(i.supportsMulticast)
        XCTAssertEqual(i.broadcastAddress, "192.0.2.255")
    }
    
    func testInet4AddressAsByteArray() {
        let i = Interface.createTestDummy("lo0", family: .ipv4, address: "127.0.0.1", multicastSupported: false, broadcastAddress: nil)
        let bytes:[UInt8] = i.addressBytes!
        XCTAssertEqual(bytes.count, 4)
        XCTAssertEqual(bytes[0], 0x7F)
        XCTAssertEqual(bytes[1], 0)
        XCTAssertEqual(bytes[2], 0)
        XCTAssertEqual(bytes[3], 1)
    }
    
    func testInet6AddressAsByteArray() {
        let i = Interface.createTestDummy("lo0", family: .ipv6, address: "fe80::dead:beaf", multicastSupported: false, broadcastAddress: nil)
        let addressbytes:[UInt8]? = i.addressBytes
        XCTAssert(addressbytes != nil)
        if let bytes = addressbytes {
            XCTAssertEqual(bytes.count, 16)
            XCTAssertEqual(bytes[0], 0xFE)
            XCTAssertEqual(bytes[1], 0x80)
            XCTAssertEqual(bytes[2], 0x00)
            XCTAssertEqual(bytes[3], 0x00)
            XCTAssertEqual(bytes[4], 0x00)
            XCTAssertEqual(bytes[5], 0x00)
            XCTAssertEqual(bytes[6], 0x00)
            XCTAssertEqual(bytes[7], 0x00)
            XCTAssertEqual(bytes[8], 0x00)
            XCTAssertEqual(bytes[9], 0x00)
            XCTAssertEqual(bytes[10], 0x00)
            XCTAssertEqual(bytes[11], 0x00)
            XCTAssertEqual(bytes[12], 0xDE)
            XCTAssertEqual(bytes[13], 0xAD)
            XCTAssertEqual(bytes[14], 0xBE)
            XCTAssertEqual(bytes[15], 0xAF)
        }
    }

    /// Prints which values are present rather than the values themselves, so that test logs can be shared
    /// without giving away the addresses of the machine that ran them.
    func dumpInterfaces(interfaces:[Interface]) {
        for i in interfaces {
            let running = i.isRunning ? "running" : "not running"
            let up = i.isUp ? "up" : "down"
            let loopback = i.isLoopback ? ", loopback" : ""
            print("\(i.name) (\(running), \(up)\(loopback))")
            print("    Family: \(i.family.toString())")
            print("    Address: \(i.address == nil ? "no" : "yes")")
            print("    Netmask: \(i.netmask == nil ? "no" : "yes")")
            print("    broadcast: \(i.broadcastAddress == nil ? "no" : "yes")")
            let mc = i.supportsMulticast ? "yes" : "no"
            print("    multicast: \(mc)")
        }
    }
}
