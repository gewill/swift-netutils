import XCTest
import NetUtils

// Apps can declare a convenience initializer for `Interface` in an extension, like this one. It is private so that
// `Interface.init` in SourceCompatibilityTests still refers to a single initializer.
private extension Interface {
    convenience init(loopbackNamed name: String) {
        self.init(name: name, family: .ipv4, address: "127.0.0.1", netmask: "255.0.0.0", running: true, up: true,
                  loopback: true, multicastSupported: false, broadcastAddress: nil)
    }
}

/// A subclass in another module only inherits convenience initializers as long as it can see every designated
/// initializer of `Interface`. Version 4.4.0 had a second one that was not public, so this file did not compile.
/// There is no `@testable` here, like in the code of a client.
class SubclassInitializerTests: XCTestCase {

    func testSubclassWithoutInitializersInheritsAll() {
        class Subclass: Interface {
            override var isPointToPoint: Bool { return true }
        }

        let fromExtension = Subclass(loopbackNamed: "lo0")
        let fromLibrary = Subclass(name: "utun0", family: .ipv4, address: "198.51.100.1", netmask: nil, running: true,
                                   up: true, loopback: false, multicastSupported: true, broadcastAddress: nil)

        XCTAssertEqual(fromExtension.name, "lo0")
        XCTAssertTrue(fromExtension.isLoopback)
        XCTAssertTrue(fromExtension.isPointToPoint)
        XCTAssertEqual(fromLibrary.name, "utun0")
    }

    func testSubclassThatOverridesTheInitializerInheritsConvenienceInitializers() {
        class Subclass: Interface {
            var created = false

            override init(name: String, family: Family, address: String?, netmask: String?, running: Bool, up: Bool,
                          loopback: Bool, multicastSupported: Bool, broadcastAddress: String?) {
                super.init(name: name, family: family, address: address, netmask: netmask, running: running, up: up,
                           loopback: loopback, multicastSupported: multicastSupported, broadcastAddress: broadcastAddress)
                created = true
            }
        }

        let interface = Subclass(loopbackNamed: "lo0")

        XCTAssertTrue(interface.created)
        XCTAssertEqual(interface.address, "127.0.0.1")
        XCTAssertNil(interface.index)
        XCTAssertNil(interface.destinationAddress)
    }
}
