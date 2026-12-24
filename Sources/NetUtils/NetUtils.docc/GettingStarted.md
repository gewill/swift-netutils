# Getting Started

Add the package, list the network interfaces, and keep only the ones that you need.

## Overview

NetUtils is a Swift package without dependencies.

### Add the Package

In Xcode, choose File > Add Package Dependencies and enter `https://github.com/gewill/swift-netutils`. In a
`Package.swift` file, add the package and the product:

```swift
dependencies: [
    .package(url: "https://github.com/gewill/swift-netutils", from: "4.4.0")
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

| Property | Question that it answers |
|---|---|
| ``Interface/isUp`` | Is the interface enabled? |
| ``Interface/isRunning`` | Has the system allocated the resources to operate it? |
| ``Interface/isLoopback`` | Does it only connect the system to itself? |
| ``Interface/isPointToPoint`` | Does it connect to exactly one other end, like a tunnel? |
| ``Interface/supportsMulticast`` | Can it send one packet to a group of receivers? |

The interfaces that remain are candidates. None of these properties tells you whether the interface is connected, or
whether a certain server can be reached. To find that out, connect to the server.

### Separate Point-to-Point Interfaces

Some interfaces connect to exactly one other end, for example the `utun` interfaces that macOS uses for tunnels. You can
show them separately, or leave them out:

```swift
let pointToPoint = candidates.filter { $0.isPointToPoint }
let others = candidates.filter { !$0.isPointToPoint }
```

### Get the Current State Again

The result does not change when the network does, and the library does not notify you about changes. Call
``Interface/allInterfaces()`` again when you need the current state, for example when your app becomes active or when the
user refreshes a list.

On Apple platforms, `NWPathMonitor` of the Network framework can tell you when to do that. It reports changes of the
network path, which is not the same as every change of an address.

### Handle an Empty Result

The result is empty if the system function `getifaddrs` fails. The library does not report the error. A system that
works normally has at least a loopback interface, so an empty result is a sign that something is wrong.
