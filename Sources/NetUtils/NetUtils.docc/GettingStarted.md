# Getting Started

Add the package, list the network interfaces, and keep only the ones that you need.

## Overview

NetUtils is a Swift package without dependencies.

### Add the Package

In Xcode, choose File > Add Package Dependencies and enter `https://github.com/gewill/swift-netutils`. In a
`Package.swift` file, add the package and the product:

```swift
dependencies: [
    .package(url: "https://github.com/gewill/swift-netutils", from: "4.5.0")
],
targets: [
    .target(name: "YourTarget", dependencies: [
        .product(name: "NetUtils", package: "swift-netutils")
    ])
]
```

### List the Interfaces

``Interface/allInterfaces()`` returns everything that has an IPv4 or IPv6 address. That includes interfaces that you
rarely want to show, such as the loopback interface. Check three properties to leave out interfaces that you cannot use
to reach other devices:

```swift
let candidates = Interface.allInterfaces().filter { interface in
    interface.isUp && interface.isRunning && !interface.isLoopback
}
```

These are all the properties about the state and the kind of an interface:

| Property | Question that it answers |
|---|---|
| ``Interface/isUp`` | Is the interface enabled? |
| ``Interface/isRunning`` | Has the system allocated the resources to operate it? |
| ``Interface/isLoopback`` | Does it only connect the system to itself? |
| ``Interface/isPointToPoint`` | Is it a point-to-point interface, like a tunnel? |
| ``Interface/supportsMulticast`` | Can it send one packet to a group of receivers? |

The interfaces that remain are candidates. None of these properties tells you whether the interface is connected, or
whether a certain server can be reached. To find that out, connect to the server.

### Separate Point-to-Point Interfaces

Some interfaces are not for a network with many devices, for example the `utun` interfaces that macOS uses for tunnels.
You can show them separately, or leave them out:

```swift
let pointToPoint = candidates.filter { $0.isPointToPoint }
let others = candidates.filter { !$0.isPointToPoint }
```

### Get the Current State Again

The result does not change when the network does, and the library does not notify you about changes. Call
``Interface/allInterfaces()`` again when you need the current state, for example when your app becomes active or when the
user refreshes a list.

On Apple platforms, you can for example use `NWPathMonitor` of the Network framework to find out when to do that. It
monitors the network path and not the addresses, so do not expect that it reports every change of an address.

### Get the Type of an Interface

The library does not report whether an interface is Wi-Fi, wired Ethernet or cellular. Do not derive that from the name:
Wi-Fi is not `en0` on every device.

On Apple platforms, the Network framework knows the type. The current path of an `NWPathMonitor` has a list of
`availableInterfaces`. Each of them has a `type`, and its `index` is equal to the ``Interface/index`` of the same
interface.

That list only has the interfaces that are available to the path, so you do not find a type for every interface. For
example, the loopback interface is not in the path of `NWPathMonitor()`. The same interface can be in the list more than
once. A tunnel can be in it too, with the type `other`.

The Network framework is not available on Linux.

### Handle an Empty Result

The result is empty if the system function `getifaddrs` fails, and if there is no IPv4 or IPv6 address at all. The library
does not report the error, so you cannot tell the two cases apart.
