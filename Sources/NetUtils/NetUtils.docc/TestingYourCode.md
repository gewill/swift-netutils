# Testing Your Code

Test code that uses interfaces without depending on the network of the machine.

## Overview

The result of ``Interface/allInterfaces()`` is different on every machine, and it changes over time. Do not expect
certain names or addresses in a test. Pass the interfaces to your code instead, and create them yourself in the test.

### Pass In the Interfaces

Give your function a parameter for the interfaces. With a default value, the rest of your app does not notice:

```swift
func firstUsableIPv4Address(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
    return interfaces.first { interface in
        interface.family == .ipv4 && interface.isUp && interface.isRunning
            && !interface.isLoopback && !interface.isLinkLocal
    }?.address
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
XCTAssertEqual(firstUsableIPv4Address(in: [disabled, wifi]), "192.0.2.10")
XCTAssertNil(firstUsableIPv4Address(in: [disabled]))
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

To test how your code handles a tunnel, override the property in a subclass:

```swift
class TunnelInterface: Interface {
    override var isPointToPoint: Bool { return true }
}
```

You cannot override ``Interface/destinationAddress`` and ``Interface/index`` in this way, because they are constants. If
your code depends on them, let it work with a type of your own that you create from an ``Interface``.
