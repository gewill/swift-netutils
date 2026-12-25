import XCTest
@testable import NetUtils

/// Tests the properties that are derived from the name, address and netmask, with interfaces made by hand.
class InterfacePropertiesTests: XCTestCase {

    private func interface(name: String = "en0", _ family: Interface.Family, address: String?, netmask: String? = nil) -> Interface {
        return Interface(name: name, family: family, address: address, netmask: netmask, running: true, up: true,
                         loopback: false, multicastSupported: true, broadcastAddress: nil)
    }

    // MARK: prefixLength

    func testPrefixLengthOfIPv4Netmask() {
        let expected = [
            "0.0.0.0": 0, "128.0.0.0": 1, "255.0.0.0": 8, "255.255.240.0": 20, "255.255.255.0": 24,
            "255.255.255.254": 31, "255.255.255.255": 32,
        ]
        for (netmask, length) in expected {
            XCTAssertEqual(interface(.ipv4, address: "192.0.2.10", netmask: netmask).prefixLength, length, netmask)
        }
    }

    func testPrefixLengthOfIPv6Netmask() {
        let expected = [
            "::": 0, "fe00::": 7, "ffff:ffff:ffff::": 48, "ffff:ffff:ffff:ffff::": 64,
            "ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe": 127, "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff": 128,
        ]
        for (netmask, length) in expected {
            XCTAssertEqual(interface(.ipv6, address: "2001:db8::1", netmask: netmask).prefixLength, length, netmask)
        }
    }

    func testPrefixLengthIsNilWithoutUsableNetmask() {
        XCTAssertNil(interface(.ipv4, address: "192.0.2.10").prefixLength)
        XCTAssertNil(interface(.ipv6, address: "2001:db8::1").prefixLength)
        for netmask in ["255.0.255.0", "0.255.255.255", "255.255.255.1", "255.255.253.0", "", "ffff::"] {
            XCTAssertNil(interface(.ipv4, address: "192.0.2.10", netmask: netmask).prefixLength, netmask)
        }
        for netmask in ["ffff:0:ffff::", "::1", "ffff:fffd::", "255.255.255.0"] {
            XCTAssertNil(interface(.ipv6, address: "2001:db8::1", netmask: netmask).prefixLength, netmask)
        }
        XCTAssertNil(interface(.other, address: nil, netmask: "255.255.255.0").prefixLength)
    }

    // MARK: isLinkLocal and scopedAddress

    func testLinkLocalIPv4() {
        for address in ["169.254.0.0", "169.254.1.1", "169.254.255.255"] {
            XCTAssertTrue(interface(.ipv4, address: address).isLinkLocal, address)
        }
        for address in ["169.253.255.255", "169.255.0.0", "192.0.2.10", "127.0.0.1"] {
            XCTAssertFalse(interface(.ipv4, address: address).isLinkLocal, address)
        }
    }

    func testLinkLocalIPv6() {
        for address in ["fe80::", "fe80::1", "febf:ffff::1"] {
            XCTAssertTrue(interface(.ipv6, address: address).isLinkLocal, address)
        }
        for address in ["fe7f:ffff::1", "fec0::1", "ff02::1", "ff80::1", "2001:db8::1", "::1"] {
            XCTAssertFalse(interface(.ipv6, address: address).isLinkLocal, address)
        }
    }

    /// Only `inet_pton` of Apple platforms accepts a zone, as the article about the platforms says.
    func testLinkLocalIPv6WithZone() {
        #if os(Linux)
        for zone in ["lo", "nonexistent0"] {
            let interface = self.interface(.ipv6, address: "fe80::1%\(zone)")
            XCTAssertFalse(interface.isLinkLocal, zone)
            XCTAssertNil(interface.addressBytes, zone)
        }
        #else
        for zone in ["lo0", "nonexistent0"] {
            let interface = self.interface(.ipv6, address: "fe80::1%\(zone)")
            XCTAssertTrue(interface.isLinkLocal, zone)
            // The third and fourth byte are the index of the interface, or zero if there is no interface with this name.
            let index = if_nametoindex(zone)
            let start = [0xfe, 0x80, UInt8(truncatingIfNeeded: index >> 8), UInt8(truncatingIfNeeded: index)]
            XCTAssertEqual(interface.addressBytes, start + [UInt8](repeating: 0, count: 11) + [1], zone)
        }
        XCTAssertNotEqual(if_nametoindex("lo0"), 0)
        #endif
    }

    func testLinkLocalWithoutUsableAddress() {
        XCTAssertFalse(interface(.ipv4, address: nil).isLinkLocal)
        XCTAssertFalse(interface(.ipv6, address: nil).isLinkLocal)
        XCTAssertFalse(interface(.ipv6, address: "169.254.1.1").isLinkLocal)
        XCTAssertFalse(interface(.other, address: "fe80::1").isLinkLocal)
    }

    func testScopedAddress() {
        XCTAssertEqual(interface(name: "en5", .ipv6, address: "fe80::1").scopedAddress, "fe80::1%en5")
        XCTAssertEqual(interface(.ipv6, address: "2001:db8::1").scopedAddress, "2001:db8::1")
        XCTAssertEqual(interface(.ipv4, address: "192.0.2.10").scopedAddress, "192.0.2.10")
        XCTAssertEqual(interface(.ipv4, address: "169.254.1.1").scopedAddress, "169.254.1.1")
        XCTAssertNil(interface(.ipv6, address: nil).scopedAddress)
    }

    func testScopedAddressDoesNotRepeatAZone() {
        XCTAssertEqual(interface(.ipv6, address: "fe80::1%en0").scopedAddress, "fe80::1%en0")
    }

    // MARK: stableID

    func testStableIDDependsOnNameFamilyAndAddressOnly() {
        let reference = interface(.ipv6, address: "fe80::1", netmask: "ffff:ffff:ffff:ffff::")

        XCTAssertEqual(interface(.ipv6, address: "fe80::1").stableID, reference.stableID)
        let others = [
            interface(name: "en1", .ipv6, address: "fe80::1"),
            interface(.ipv6, address: "fe80::2"),
            interface(.ipv6, address: nil),
            interface(.ipv6, address: ""),
            interface(.ipv4, address: nil),
            interface(.ipv4, address: "192.0.2.10"),
        ]
        XCTAssertEqual(Set((others + [reference]).map { $0.stableID }).count, others.count + 1)
    }

    // MARK: initializers

    func testExistingInitializerLeavesNewPropertiesEmpty() {
        let interface = self.interface(.ipv4, address: "127.0.0.1")

        XCTAssertFalse(interface.isPointToPoint)
        XCTAssertNil(interface.destinationAddress)
        XCTAssertNil(interface.index)
    }

    func testInitializerWithNewProperties() {
        let interface = Interface(name: "utun0", family: .ipv4, address: "198.51.100.1", netmask: "255.255.255.255",
                                  running: true, up: true, loopback: false, multicastSupported: true,
                                  broadcastAddress: nil, pointToPoint: true, destinationAddress: "198.51.100.2", index: 7)

        XCTAssertTrue(interface.isPointToPoint)
        XCTAssertEqual(interface.destinationAddress, "198.51.100.2")
        XCTAssertEqual(interface.index, 7)
        XCTAssertEqual(interface.prefixLength, 32)
    }

    // MARK: debugDescription

    func testDebugDescription() {
        func description(running: Bool, up: Bool) -> String {
            return Interface(name: "en0", family: .ipv4, address: "192.0.2.10", netmask: nil, running: running, up: up,
                             loopback: false, multicastSupported: true, broadcastAddress: nil).debugDescription
        }

        XCTAssertEqual(description(running: true, up: true), "Interface name:en0 family:ipv4 ip:192.0.2.10 (up) (running)")
        XCTAssertEqual(description(running: false, up: false), "Interface name:en0 family:ipv4 ip:192.0.2.10 (down) (not running)")
        XCTAssertEqual(interface(.ipv4, address: nil).debugDescription, "Interface name:en0 family:ipv4 (up) (running)")
    }

    /// The example of the article about the platforms. It is here because only the library can set a destination address.
    func testKeyOfRepeatedAddress() {
        func key(netmask: String, destinationAddress: String?) -> [String] {
            let interface = Interface(name: "tunl1", family: .ipv4, address: "192.0.2.10", netmask: netmask, running: true, up: true,
                                      loopback: false, multicastSupported: false, broadcastAddress: nil,
                                      pointToPoint: true, destinationAddress: destinationAddress, index: 7)
            let key = [interface.stableID, interface.netmask ?? "-", interface.destinationAddress ?? "-"]
            return key
        }

        let keys = [
            key(netmask: "255.255.255.0", destinationAddress: nil),
            key(netmask: "255.255.255.128", destinationAddress: nil),
            key(netmask: "255.255.255.255", destinationAddress: "198.51.100.1"),
            key(netmask: "255.255.255.255", destinationAddress: "198.51.100.2"),
        ]
        XCTAssertEqual(Set(keys).count, 4)
        XCTAssertEqual(Set(keys.map { $0[0] }).count, 1)
    }
}
