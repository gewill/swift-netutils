import XCTest
@testable import NetUtils
#if os(Linux)
    import Glibc
#else
    import Darwin
#endif

/// Tests the conversion of `getifaddrs` entries with lists built by `IfaddrsFixture`.
class IfaddrsParsingTests: XCTestCase {

    func testEntryWithoutAddressIsSkipped() {
        let fixture = IfaddrsFixture()
        fixture.add("lo0", flags: [IFF_UP, IFF_RUNNING, IFF_LOOPBACK], address: fixture.ipv4("127.0.0.1"))
        fixture.add("utun0", address: nil)
        fixture.add("en0", address: fixture.ipv6("2001:db8::1"))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.name }, ["lo0", "en0"])
    }

    func testListOfOnlyEntriesWithoutAddressIsEmpty() {
        let fixture = IfaddrsFixture()
        fixture.add("utun0", address: nil)
        fixture.add("utun1", address: nil, netmask: fixture.ipv4("255.255.255.0"))

        XCTAssertTrue(Interface.interfaces(in: fixture.list).isEmpty)
    }

    func testEmptyListIsEmpty() {
        XCTAssertTrue(Interface.interfaces(in: nil).isEmpty)
    }

    func testEntryOfOtherFamilyIsSkipped() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", address: fixture.unsupportedFamily())
        fixture.add("en0", address: fixture.ipv4("192.0.2.10"))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.count, 1)
        XCTAssertEqual(interfaces.first?.family, .ipv4)
    }

    func testEveryAddressOfAnInterfaceIsReturnedSeparately() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", address: fixture.ipv4("192.0.2.10"))
        fixture.add("en0", address: fixture.ipv6("fe80::1"))
        fixture.add("en0", address: fixture.ipv6("2001:db8::1"))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.name }, ["en0", "en0", "en0"])
        XCTAssertEqual(interfaces.map { $0.family }, [.ipv4, .ipv6, .ipv6])
        XCTAssertEqual(interfaces.map { $0.address }, ["192.0.2.10", "fe80::1", "2001:db8::1"])
        XCTAssertEqual(Set(interfaces.map { $0.id }).count, 3)
    }

    func testIPv6AddressHasNoScopeSuffix() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", address: fixture.ipv6("fe80::1", scopeID: 4), netmask: fixture.ipv6("ffff:ffff:ffff:ffff::"))

        let interface = Interface.interfaces(in: fixture.list).first

        XCTAssertEqual(interface?.address, "fe80::1")
        XCTAssertEqual(interface?.netmask, "ffff:ffff:ffff:ffff::")
        XCTAssertNil(interface?.broadcastAddress)
    }

    func testIPv6ConversionFailureGivesNil() {
        let fixture = IfaddrsFixture()
        let address = fixture.ipv6("2001:db8::1")

        // inet_ntop fails with ENOSPC, the string does not fit.
        XCTAssertNil(Interface.extractAddress_ipv6(address, bufferLength: 4))
        XCTAssertEqual(Interface.extractAddress_ipv6(address), "2001:db8::1")
    }

    func testFlags() {
        let fixture = IfaddrsFixture()
        fixture.add("lo0", flags: [IFF_UP, IFF_RUNNING, IFF_LOOPBACK, IFF_MULTICAST], address: fixture.ipv4("127.0.0.1"))
        fixture.add("en1", flags: [], address: fixture.ipv4("192.0.2.10"))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.count, 2)
        guard interfaces.count == 2 else { return }
        XCTAssertTrue(interfaces[0].isUp)
        XCTAssertTrue(interfaces[0].isRunning)
        XCTAssertTrue(interfaces[0].isLoopback)
        XCTAssertTrue(interfaces[0].supportsMulticast)
        XCTAssertFalse(interfaces[1].isUp)
        XCTAssertFalse(interfaces[1].isRunning)
        XCTAssertFalse(interfaces[1].isLoopback)
        XCTAssertFalse(interfaces[1].supportsMulticast)
    }

    func testBroadcastAddressNeedsBroadcastFlag() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", flags: [IFF_UP, IFF_BROADCAST], address: fixture.ipv4("192.0.2.10"),
                    netmask: fixture.ipv4("255.255.255.0"), destination: fixture.ipv4("192.0.2.255"))
        fixture.add("utun0", flags: [IFF_UP, IFF_POINTOPOINT], address: fixture.ipv4("198.51.100.1"),
                    netmask: fixture.ipv4("255.255.255.255"), destination: fixture.ipv4("198.51.100.2"))
        fixture.add("en1", flags: [IFF_UP, IFF_BROADCAST], address: fixture.ipv4("203.0.113.10"),
                    netmask: fixture.ipv4("255.255.255.0"), destination: nil)

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.broadcastAddress }, ["192.0.2.255", nil, nil])
        XCTAssertEqual(interfaces.map { $0.netmask }, ["255.255.255.0", "255.255.255.255", "255.255.255.0"])
    }

    func testIPv6EntryOfBroadcastInterfaceHasNoBroadcastAddress() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", flags: [IFF_UP, IFF_BROADCAST], address: fixture.ipv6("2001:db8::1"),
                    netmask: fixture.ipv6("ffff:ffff:ffff:ffff::"), destination: nil)

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.address }, ["2001:db8::1"])
        XCTAssertEqual(interfaces.map { $0.broadcastAddress }, [nil])
    }

    #if !os(Linux)
    func testIPv4NetmaskWithShortenedLength() {
        let fixture = IfaddrsFixture()
        for netmask in ["255.0.0.0", "255.255.0.0", "255.255.255.0", "255.255.255.252"] {
            fixture.add("en0", address: fixture.ipv4("192.0.2.10"), netmask: fixture.darwinIPv4Netmask(netmask))
        }

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.netmask }, ["255.0.0.0", "255.255.0.0", "255.255.255.0", "255.255.255.252"])
    }
    #endif
}
