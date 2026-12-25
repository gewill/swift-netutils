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

    func testIPv4ConversionFailureGivesNil() {
        let fixture = IfaddrsFixture()
        // getnameinfo fails for an address without a family.
        var address = sockaddr()

        XCTAssertNil(Interface.extractAddress_ipv4(&address))
        XCTAssertEqual(Interface.extractAddress_ipv4(fixture.ipv4("192.0.2.10")), "192.0.2.10")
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

    /// Every entry has a single flag, so a property that reads the flag of another property fails here.
    func testEachFlagAlone() {
        let flags: [Flags] = [IFF_UP, IFF_RUNNING, IFF_LOOPBACK, IFF_MULTICAST, IFF_BROADCAST, IFF_POINTOPOINT]
        let fixture = IfaddrsFixture()
        for flag in flags {
            fixture.add("en0", flags: [flag], address: fixture.ipv4("192.0.2.10"), destination: fixture.ipv4("192.0.2.20"))
        }

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.isUp }, [true, false, false, false, false, false])
        XCTAssertEqual(interfaces.map { $0.isRunning }, [false, true, false, false, false, false])
        XCTAssertEqual(interfaces.map { $0.isLoopback }, [false, false, true, false, false, false])
        XCTAssertEqual(interfaces.map { $0.supportsMulticast }, [false, false, false, true, false, false])
        XCTAssertEqual(interfaces.map { $0.broadcastAddress }, [nil, nil, nil, nil, "192.0.2.20", nil])
        XCTAssertEqual(interfaces.map { $0.isPointToPoint }, [false, false, false, false, false, true])
        XCTAssertEqual(interfaces.map { $0.destinationAddress }, [nil, nil, nil, nil, nil, "192.0.2.20"])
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

    /// For `ip addr add 192.0.2.10 peer 192.0.2.20 dev eth0`, glibc has the peer in the field of the broadcast address,
    /// if the address has no broadcast address. This list imitates that. The library cannot tell a peer and a broadcast
    /// address apart, so it passes the value on, and this test pins that.
    func testPeerOfBroadcastInterfaceIsReportedAsBroadcastAddress() {
        let fixture = IfaddrsFixture()
        fixture.add("eth0", flags: [IFF_UP, IFF_BROADCAST], address: fixture.ipv4("192.0.2.10"),
                    netmask: fixture.ipv4("255.255.255.255"), destination: fixture.ipv4("192.0.2.20"))

        let interface = Interface.interfaces(in: fixture.list).first

        XCTAssertEqual(interface?.broadcastAddress, "192.0.2.20")
        XCTAssertNil(interface?.destinationAddress)
        XCTAssertEqual(interface?.isPointToPoint, false)
    }

    func testIPv6EntryOfBroadcastInterfaceHasNoBroadcastAddress() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", flags: [IFF_UP, IFF_BROADCAST], address: fixture.ipv6("2001:db8::1"),
                    netmask: fixture.ipv6("ffff:ffff:ffff:ffff::"), destination: nil)
        // glibc reports the peer of `ip addr add 2001:db8::1 peer 2001:db8::2 dev eth0` like this.
        fixture.add("en0", flags: [IFF_UP, IFF_BROADCAST], address: fixture.ipv6("2001:db8::1"),
                    destination: fixture.ipv6("2001:db8::2"))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.address }, ["2001:db8::1", "2001:db8::1"])
        XCTAssertEqual(interfaces.map { $0.broadcastAddress }, [nil, nil])
        XCTAssertEqual(interfaces.map { $0.destinationAddress }, [nil, nil])
    }

    func testDestinationAddressNeedsPointToPointFlag() {
        let fixture = IfaddrsFixture()
        fixture.add("utun0", flags: [IFF_UP, IFF_POINTOPOINT], address: fixture.ipv4("198.51.100.1"),
                    destination: fixture.ipv4("198.51.100.2"))
        fixture.add("utun0", flags: [IFF_UP, IFF_POINTOPOINT], address: fixture.ipv6("2001:db8::1"),
                    destination: fixture.ipv6("2001:db8::2"))
        fixture.add("utun1", flags: [IFF_UP, IFF_POINTOPOINT], address: fixture.ipv6("fe80::1"), destination: nil)
        fixture.add("en0", flags: [IFF_UP, IFF_BROADCAST], address: fixture.ipv4("192.0.2.10"),
                    destination: fixture.ipv4("192.0.2.255"))
        // Darwin fills in ifa_dstaddr for the loopback interface, which has neither flag.
        fixture.add("lo0", flags: [IFF_UP, IFF_LOOPBACK], address: fixture.ipv4("127.0.0.1"),
                    destination: fixture.ipv4("127.0.0.1"))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.isPointToPoint }, [true, true, true, false, false])
        XCTAssertEqual(interfaces.map { $0.destinationAddress }, ["198.51.100.2", "2001:db8::2", nil, nil, nil])
        XCTAssertEqual(interfaces.map { $0.broadcastAddress }, [nil, nil, nil, "192.0.2.255", nil])
    }

    func testIndexIsLookedUpByName() throws {
        #if os(Linux)
            let loopback = "lo"
        #else
            let loopback = "lo0"
        #endif
        let expected = if_nametoindex(loopback)
        try XCTSkipIf(expected == 0, "this machine has no \(loopback)")
        let fixture = IfaddrsFixture()
        fixture.add(loopback, address: fixture.ipv4("127.0.0.1"))
        fixture.add(loopback, address: fixture.ipv6("::1"))
        fixture.add("nonexistent0", address: fixture.ipv4("192.0.2.10"))

        XCTAssertEqual(Interface.interfaces(in: fixture.list).map { $0.index }, [expected, expected, nil])
    }

    /// The names do not exist, so `if_nametoindex` cannot be the source of these values.
    func testIndexComesFromLinkEntryOfTheList() {
        let fixture = IfaddrsFixture()
        fixture.add("nonexistent0", address: fixture.link(index: 4242))
        fixture.add("nonexistent0", address: fixture.ipv4("192.0.2.10"))
        fixture.add("nonexistent0", address: fixture.ipv6("2001:db8::1"))
        fixture.add("nonexistent1", address: fixture.ipv4("192.0.2.11"))
        // The systems list the link-level entry of an interface first, but the result does not depend on that.
        fixture.add("nonexistent2", address: fixture.ipv4("192.0.2.12"))
        fixture.add("nonexistent2", address: fixture.link(index: 7))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.name }, ["nonexistent0", "nonexistent0", "nonexistent1", "nonexistent2"])
        XCTAssertEqual(interfaces.map { $0.index }, [4242, 4242, nil, 7])
    }

    /// On Linux, the link-level entry of an interface without a link-level address has no address, for example the one
    /// of a `tun` device.
    func testLinkEntryWithoutNumberOrAddressLeavesTheLookupByName() throws {
        #if os(Linux)
            let loopback = "lo"
        #else
            let loopback = "lo0"
        #endif
        let expected = if_nametoindex(loopback)
        try XCTSkipIf(expected == 0, "this machine has no \(loopback)")
        let withoutNumber = IfaddrsFixture()
        withoutNumber.add(loopback, address: withoutNumber.link(index: 0))
        withoutNumber.add(loopback, address: withoutNumber.ipv4("127.0.0.1"))
        let withoutAddress = IfaddrsFixture()
        withoutAddress.add(loopback, address: nil)
        withoutAddress.add(loopback, address: withoutAddress.ipv4("127.0.0.1"))

        XCTAssertEqual(Interface.interfaces(in: withoutNumber.list).map { $0.index }, [expected])
        XCTAssertEqual(Interface.interfaces(in: withoutAddress.list).map { $0.index }, [expected])
    }

    func testPropertiesDerivedFromAddressAndNetmask() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", address: fixture.ipv4("192.0.2.10"), netmask: fixture.ipv4("255.255.255.0"))
        fixture.add("en0", address: fixture.ipv6("fe80::1", scopeID: 4), netmask: fixture.ipv6("ffff:ffff:ffff:ffff::"))
        fixture.add("en0", address: fixture.ipv6("2001:db8::1"), netmask: nil)

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.prefixLength }, [24, 64, nil])
        XCTAssertEqual(interfaces.map { $0.isLinkLocal }, [false, true, false])
        XCTAssertEqual(interfaces.map { $0.address }, ["192.0.2.10", "fe80::1", "2001:db8::1"])
        XCTAssertEqual(interfaces.map { $0.scopedAddress }, ["192.0.2.10", "fe80::1%en0", "2001:db8::1"])
    }

    func testStableIDIsTheSameForEveryRead() {
        let fixture = IfaddrsFixture()
        fixture.add("en0", address: fixture.ipv4("192.0.2.10"))
        fixture.add("en0", address: fixture.ipv6("fe80::1"))
        fixture.add("en1", address: fixture.ipv6("fe80::1"))

        let first = Interface.interfaces(in: fixture.list)
        let second = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(first.map { $0.stableID }, second.map { $0.stableID })
        XCTAssertEqual(Set(first.map { $0.stableID }).count, 3)
        XCTAssertTrue(Set(first.map { $0.id }).isDisjoint(with: second.map { $0.id }))
    }

    #if os(Linux)
    /// An IPv4 address can have a label, which `getifaddrs` reports as the name.
    func testIndexOfAddressWithLabel() throws {
        let expected = if_nametoindex("lo")
        try XCTSkipIf(expected == 0, "this machine has no lo")
        let fixture = IfaddrsFixture()
        fixture.add("lo", address: fixture.ipv4("127.0.0.1"))
        fixture.add("lo:x", address: fixture.ipv4("127.0.0.1"))

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.name }, ["lo", "lo:x"])
        XCTAssertEqual(interfaces.map { $0.index }, [expected, expected])
        XCTAssertNotEqual(interfaces[0].stableID, interfaces[1].stableID)
    }
    #endif

    #if !os(Linux)
    func testIPv4NetmaskWithShortenedLength() {
        let fixture = IfaddrsFixture()
        for netmask in ["255.0.0.0", "255.255.0.0", "255.255.255.0", "255.255.255.252"] {
            fixture.add("en0", address: fixture.ipv4("192.0.2.10"), netmask: fixture.darwinIPv4Netmask(netmask))
        }

        let interfaces = Interface.interfaces(in: fixture.list)

        XCTAssertEqual(interfaces.map { $0.netmask }, ["255.0.0.0", "255.255.0.0", "255.255.255.0", "255.255.255.252"])
        XCTAssertEqual(interfaces.map { $0.prefixLength }, [8, 16, 24, 30])
    }

    /// The library may only read as much of an address as its `sa_len` tells. The test above does not notice if it reads
    /// more, see `darwinIPv4Netmask`.
    func testSocketLengthIsTheLengthInTheAddress() {
        let fixture = IfaddrsFixture()
        let netmasks = ["255.0.0.0", "255.255.0.0", "255.255.255.0", "255.255.255.252"].map(fixture.darwinIPv4Netmask)

        XCTAssertEqual(netmasks.map { socketLength4($0) }, [5, 6, 7, 8])
        XCTAssertEqual(socketLength4(fixture.ipv4("192.0.2.10")), 16)
    }
    #endif
}
