import XCTest
import NetUtils

// Apps that use this library sort interfaces with a conformance they declare themselves, written like this one:
// equality by `id`, order by `address`. If the library ever declared `Equatable` or `Comparable`, this would still
// compile, but generic code like `sorted()` would use the library's implementation instead of the one below.
// `testClientDeclaredOrdering` fails in that case, unless the library happens to give the same results.
// This is what existing apps do, not a recommendation: `==` and `<` should use the same properties.
extension NetUtils.Interface: Swift.Comparable {
    public static func == (lhs: NetUtils.Interface, rhs: NetUtils.Interface) -> Bool {
        return lhs.id == rhs.id
    }

    public static func < (lhs: NetUtils.Interface, rhs: NetUtils.Interface) -> Bool {
        return lhs.address ?? "" < rhs.address ?? ""
    }
}

/// Uses the public API the way existing clients do, without `@testable`. A change that breaks them fails to compile.
class SourceCompatibilityTests: XCTestCase {

    func testPublicInitializerAndProperties() {
        let interface = Interface(name: "en0", family: .ipv4, address: "192.0.2.10", netmask: "255.255.255.0",
                                  running: true, up: true, loopback: false, multicastSupported: true,
                                  broadcastAddress: "192.0.2.255")

        XCTAssertEqual(interface.name, "en0")
        XCTAssertEqual(interface.family, Interface.Family.ipv4)
        XCTAssertEqual(interface.address, "192.0.2.10")
        XCTAssertEqual(interface.netmask, "255.255.255.0")
        XCTAssertEqual(interface.broadcastAddress, "192.0.2.255")
        XCTAssertTrue(interface.isRunning)
        XCTAssertTrue(interface.isUp)
        XCTAssertFalse(interface.isLoopback)
        XCTAssertTrue(interface.supportsMulticast)
        XCTAssertEqual(interface.addressBytes ?? [], [192, 0, 2, 10])
        XCTAssertEqual(interface.description, "en0")
    }

    /// Without a type or labels, this only compiles as long as clients see a single initializer.
    func testUnappliedInitializer() {
        let make = Interface.init
        let interface = make("en0", .ipv4, "192.0.2.10", nil, true, true, false, true, nil)

        XCTAssertEqual(interface.name, "en0")
    }

    /// Subclasses call the initializer of 4.3.0, which they can only do as long as it is a designated one.
    func testSubclassCanCallExistingInitializer() {
        class Subclass: Interface {
            init(address: String) {
                super.init(name: "en0", family: .ipv4, address: address, netmask: nil, running: true, up: true,
                           loopback: false, multicastSupported: true, broadcastAddress: nil)
            }
        }

        XCTAssertEqual(Subclass(address: "192.0.2.10").address, "192.0.2.10")
    }

    func testPropertiesAddedIn440() {
        let interface = Interface(name: "en0", family: .ipv6, address: "fe80::1", netmask: "ffff:ffff:ffff:ffff::",
                                  running: true, up: true, loopback: false, multicastSupported: true,
                                  broadcastAddress: nil)
        let index: UInt32? = interface.index
        let destinationAddress: String? = interface.destinationAddress
        let prefixLength: Int? = interface.prefixLength
        let scopedAddress: String? = interface.scopedAddress

        XCTAssertNil(index)
        XCTAssertNil(destinationAddress)
        XCTAssertFalse(interface.isPointToPoint)
        XCTAssertEqual(prefixLength, 64)
        XCTAssertTrue(interface.isLinkLocal)
        XCTAssertEqual(scopedAddress, "fe80::1%en0")
        XCTAssertEqual(interface.stableID, "en0/IPv6/fe80::1")
    }

    /// Clients cannot set these two, also not through a key path.
    func testIndexAndDestinationAddressAreReadOnly() {
        let index: AnyKeyPath = \Interface.index
        let destinationAddress: AnyKeyPath = \Interface.destinationAddress

        XCTAssertFalse(index is WritableKeyPath<Interface, UInt32?>)
        XCTAssertFalse(destinationAddress is WritableKeyPath<Interface, String?>)
        XCTAssertTrue((\Interface.id as AnyKeyPath) is WritableKeyPath<Interface, UUID>)
    }

    /// The article about SwiftUI tells clients to copy values into a type of their own to use them in another task.
    /// In the Swift 6 language mode, this type only compiles as long as the family is `Sendable`.
    struct FamilyRow: Sendable {
        let name: String
        let family: Interface.Family
    }

    func testFamilyIsSendable() {
        func isSendable<T>(_ type: T.Type) -> Bool { return false }
        func isSendable<T: Sendable>(_ type: T.Type) -> Bool { return true }

        XCTAssertTrue(isSendable(Interface.Family.self))
        XCTAssertEqual(FamilyRow(name: "en0", family: .ipv6).family, .ipv6)
    }

    /// Clients can override every property that is declared `open`. This does not compile if one of them becomes `public`.
    func testEveryOpenPropertyCanBeOverridden() {
        class Subclass: Interface {
            override var addressBytes: [UInt8]? { return [1] }
            override var prefixLength: Int? { return 1 }
            override var isLinkLocal: Bool { return true }
            override var scopedAddress: String? { return "scoped" }
            override var stableID: String { return "stable" }
            override var isRunning: Bool { return false }
            override var isUp: Bool { return false }
            override var isLoopback: Bool { return true }
            override var isPointToPoint: Bool { return true }
            override var supportsMulticast: Bool { return false }
            override var destinationAddress: String? { return "destination" }
            override var index: UInt32? { return 7 }
            override var description: String { return "description" }
            override var debugDescription: String { return "debug" }
        }
        // As an `Interface`, so that the values show that the properties of the subclass are used.
        let interface: Interface = Subclass(name: "en0", family: .ipv4, address: "192.0.2.10", netmask: "255.255.255.0",
                                            running: true, up: true, loopback: false, multicastSupported: true,
                                            broadcastAddress: nil)

        XCTAssertEqual(interface.addressBytes ?? [], [1])
        XCTAssertEqual(interface.prefixLength, 1)
        XCTAssertTrue(interface.isLinkLocal)
        XCTAssertEqual(interface.scopedAddress, "scoped")
        XCTAssertEqual(interface.stableID, "stable")
        XCTAssertFalse(interface.isRunning)
        XCTAssertFalse(interface.isUp)
        XCTAssertTrue(interface.isLoopback)
        XCTAssertTrue(interface.isPointToPoint)
        XCTAssertFalse(interface.supportsMulticast)
        XCTAssertEqual(interface.destinationAddress, "destination")
        XCTAssertEqual(interface.index, 7)
        XCTAssertEqual(interface.description, "description")
        XCTAssertEqual(interface.debugDescription, "debug")
    }

    /// The initializer has no parameters for these two. A subclass can give every instance its own values, and code that
    /// groups by `index` uses them. A key path has to find the property of the subclass, too.
    func testSubclassWithOwnIndexAndDestinationAddress() {
        class Tunnel: Interface {
            var ownIndex: UInt32?
            var ownDestinationAddress: String?
            override var index: UInt32? { return ownIndex }
            override var destinationAddress: String? { return ownDestinationAddress }
        }
        func tunnel(_ name: String, index: UInt32, destinationAddress: String) -> Interface {
            let tunnel = Tunnel(name: name, family: .ipv4, address: "198.51.100.1", netmask: nil, running: true, up: true,
                                loopback: false, multicastSupported: true, broadcastAddress: nil)
            tunnel.ownIndex = index
            tunnel.ownDestinationAddress = destinationAddress
            return tunnel
        }
        let interfaces = [
            tunnel("utun0", index: 7, destinationAddress: "198.51.100.2"),
            tunnel("utun0", index: 7, destinationAddress: "198.51.100.3"),
            tunnel("utun1", index: 8, destinationAddress: "198.51.100.4"),
        ]

        XCTAssertEqual(interfaces.map { $0.destinationAddress }, ["198.51.100.2", "198.51.100.3", "198.51.100.4"])
        XCTAssertEqual(Dictionary(grouping: interfaces, by: \.index).mapValues { $0.count }, [7: 2, 8: 1])
        XCTAssertEqual(interfaces[0].stableID, interfaces[1].stableID)
    }

    /// `id` is a variable. This does not compile if it becomes a constant.
    func testIdCanBeAssigned() {
        let interface = Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.10", multicastSupported: true, broadcastAddress: nil)
        let id = UUID()

        interface.id = id

        XCTAssertEqual(interface.id, id)
    }

    /// With the type written out, this only compiles as long as the function has exactly these parameters. One more with
    /// a default value would not break a call, but it breaks code like this.
    func testTestDummyAsFunctionValue() {
        let make: (String, Interface.Family, String, Bool, String?) -> Interface = Interface.createTestDummy
        let interface = make("en0", .ipv6, "2001:db8::1", false, nil)

        XCTAssertEqual(interface.name, "en0")
        XCTAssertEqual(interface.family, .ipv6)
        XCTAssertFalse(interface.supportsMulticast)
    }

    /// A `switch` without `default` only compiles as long as the family has exactly these cases.
    func testFamilyHasThreeCases() {
        func number(of family: Interface.Family) -> Int {
            switch family {
            case .ipv4: return 4
            case .ipv6: return 6
            case .other: return 0
            }
        }

        XCTAssertEqual([Interface.Family.ipv4, .ipv6, .other].map(number), [4, 6, 0])
    }

    /// Clients decide about these conformances themselves.
    func testInterfaceIsNeitherHashableNorSendable() {
        func isSendable<T>(_ type: T.Type) -> Bool { return false }
        func isSendable<T: Sendable>(_ type: T.Type) -> Bool { return true }
        let interface: Any = Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.10", multicastSupported: true, broadcastAddress: nil)

        XCTAssertFalse(interface is any Hashable)
        XCTAssertTrue(isSendable(String.self))
        // Swift 5.9 calls the function for `Sendable` types also for a type that is not `Sendable`, so it cannot check this.
        #if compiler(>=5.10)
        XCTAssertFalse(isSendable(Interface.self))
        #endif
    }

    func testFamilies() {
        let families: [Interface.Family] = [.ipv4, .ipv6, .other]

        XCTAssertEqual(families.map { $0.toString() }, ["IPv4", "IPv6", "other"])
        XCTAssertEqual(families.map { $0.rawValue }, [0, 1, 2])
    }

    func testIdentifiable() {
        func identifier<T: Identifiable>(of value: T) -> T.ID { return value.id }
        let first = Interface.createTestDummy("en0", family: .ipv6, address: "2001:db8::1", multicastSupported: true, broadcastAddress: nil)
        let second = Interface.createTestDummy("en0", family: .ipv6, address: "2001:db8::1", multicastSupported: true, broadcastAddress: nil)

        let firstIdentifier: UUID = identifier(of: first)
        XCTAssertEqual(firstIdentifier, first.id)
        XCTAssertNotEqual(first.id, second.id)
    }

    func testClientDeclaredOrdering() {
        // By name the order would be the other way around.
        let interfaces = [
            Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.20", multicastSupported: true, broadcastAddress: nil),
            Interface.createTestDummy("en1", family: .ipv4, address: "192.0.2.10", multicastSupported: true, broadcastAddress: nil),
        ]
        let sameAddress = Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.20", multicastSupported: true, broadcastAddress: nil)

        XCTAssertEqual(interfaces.sorted().map { $0.name }, ["en1", "en0"])
        XCTAssertEqual(interfaces[0], interfaces[0])
        XCTAssertNotEqual(interfaces[0], sameAddress)
    }

    func testAllInterfacesReturnsSupportedFamiliesOnly() {
        for interface in Interface.allInterfaces() {
            XCTAssertNotEqual(interface.family, .other)
            XCTAssertFalse(interface.address?.contains("%") ?? false, "\(interface.name) has a scope suffix")
        }
    }
}
