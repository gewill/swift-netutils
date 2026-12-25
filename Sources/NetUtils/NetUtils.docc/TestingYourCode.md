# Testing Your Code

Test code that uses interfaces without depending on the network of the machine.

## Overview

The result of ``Interface/allInterfaces()`` depends on the machine, and it can change over time. Do not expect
certain names or addresses in a test. Pass the interfaces to your code instead, and create them yourself in the test.

### Pass In the Interfaces

Give your function a parameter for the interfaces. With a default value, the rest of your app does not notice:

```swift
func firstIPv4Candidate(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
    return interfaces
        .filter { $0.family == .ipv4 && $0.isUp && $0.isRunning }
        .filter { !$0.isLoopback && !$0.isPointToPoint && !$0.isLinkLocal }
        .compactMap { $0.address }
        .first
}
```

### Create Interfaces

``Interface/createTestDummy(_:family:address:multicastSupported:broadcastAddress:)`` creates an interface that is up and
running. It needs the fewest arguments:

```swift
let wifi = Interface.createTestDummy("en0", family: .ipv4, address: "192.0.2.10",
                                     multicastSupported: true, broadcastAddress: "192.0.2.255")
```

The initializer also lets you choose the netmask and the state:

```swift
let disabled = Interface(name: "en1", family: .ipv4, address: "198.51.100.10", netmask: "255.255.255.0",
                         running: false, up: false, loopback: false, multicastSupported: true,
                         broadcastAddress: "198.51.100.255")
```

Both together are enough to test the function above:

```swift
XCTAssertEqual(firstIPv4Candidate(in: [disabled, wifi]), "192.0.2.10")
XCTAssertNil(firstIPv4Candidate(in: [disabled]))
```

The addresses in these examples are reserved for documentation: `192.0.2.0/24`, `198.51.100.0/24` and `203.0.113.0/24`
for IPv4, and `2001:db8::/32` for IPv6. They are a good choice for tests as well, because they are not meant for real networks.

### Know the Limits

You cannot give these properties a value when you create an interface:

| Property | Value |
|---|---|
| ``Interface/isPointToPoint`` | `false` |
| ``Interface/destinationAddress`` | `nil` |
| ``Interface/index`` | `nil` |

Properties that are computed from others work as usual, such as ``Interface/prefixLength``, ``Interface/isLinkLocal`` and
``Interface/scopedAddress``.

To test how your code handles a tunnel, override the properties in a subclass:

```swift
class TunnelInterface: Interface {
    override var isPointToPoint: Bool { return true }
    override var destinationAddress: String? { return "198.51.100.2" }
    override var index: UInt32? { return 7 }
}
```

Every instance of this class has the same values. If they have to be different, add variables to the subclass and return
those. No other property is computed from these three, so nothing else changes when you override them.

If your module isolates its code to the main actor by default, as the target of a new app in Xcode does, declare the
subclass as `nonisolated class TunnelInterface`. Otherwise it does not compile, because ``Interface`` is not isolated.

Before version 4.5.0, you cannot override ``Interface/destinationAddress`` and ``Interface/index``, because they are not
open for subclasses.
