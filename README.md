# NetUtils for Swift

English | [简体中文](README.zh-CN.md)

[![CI](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml/badge.svg)](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)
[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fgewill%2Fswift-netutils%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/gewill/swift-netutils)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fgewill%2Fswift-netutils%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/gewill/swift-netutils)

NetUtils lists the network interfaces of a device with their addresses and
state. It is a small Swift wrapper around the BSD function `getifaddrs`, for iOS,
tvOS, macOS, Mac Catalyst and Linux.

```swift
import NetUtils

for interface in Interface.allInterfaces() where interface.isUp && !interface.isLoopback {
    print(interface.name, interface.family.toString(), interface.address ?? "-")
}
```

```
en0 IPv6 fe80::1
en0 IPv4 192.0.2.10
utun0 IPv6 2001:db8::1
```

> This repository continues [svdo/swift-netutils][upstream], which is archived.
> The module name, API and MIT license are the same, see
> [Moving From svdo/swift-netutils](#moving-from-svdoswift-netutils).

- [Requirements](#requirements)
- [Installation](#installation)
- [Usage](#usage)
- [Properties](#properties)
- [Good to Know](#good-to-know)
- [Documentation](#documentation)
- [Moving From svdo/swift-netutils](#moving-from-svdoswift-netutils)

## Requirements

| Platform | Minimum version | Checked for every change of the code |
|---|---|---|
| iOS | 15 | Built |
| tvOS | 15 | Built |
| macOS | 12 | Built and tested |
| Mac Catalyst | 15 | Built |
| Linux with glibc | - | Built and tested |

You need Swift 5.9 or later. The package has no dependencies.

## Installation

In Xcode, choose File > Add Package Dependencies and enter the URL of this
repository. In a `Package.swift` file, add the package and its product:

```swift
dependencies: [
    .package(url: "https://github.com/gewill/swift-netutils", from: "4.4.1")
],
targets: [
    .target(name: "MyApp", dependencies: [
        .product(name: "NetUtils", package: "swift-netutils")
    ])
]
```

## Usage

`Interface.allInterfaces()` returns one `Interface` for each address. An
interface with one IPv4 address and two IPv6 addresses is in the result three
times.

### Find an Address to Show

Interfaces that are down and loopback interfaces are included, so filter the
result. This finds an IPv4 address that is a good candidate to show to a user:

```swift
func firstIPv4Candidate(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
    return interfaces
        .filter { $0.family == .ipv4 && $0.isUp && $0.isRunning }
        .filter { !$0.isLoopback && !$0.isPointToPoint && !$0.isLinkLocal }
        .compactMap { $0.address }
        .first
}
```

The second filter also leaves out point-to-point interfaces, such as the tunnel
of a VPN. The cellular connection of a phone can be one of them too, so remove
that condition if you want these addresses as well. Several addresses can still
match, so let the user choose if it matters which one you get.

### Describe the Network

```swift
if let address = interface.address, let prefixLength = interface.prefixLength {
    print("\(address)/\(prefixLength)")
}
```

For `192.0.2.10` with the netmask `255.255.255.0`, this prints `192.0.2.10/24`.

### Show the Interfaces in SwiftUI

`id` is new for every instance. Use `stableID`, so that rows keep their identity
when you refresh the list:

```swift
ForEach(interfaces, id: \.stableID) { interface in
    Text(interface.scopedAddress ?? "-")
}
```

### Sort by Address

Compare the bytes, because `192.0.2.10` comes before `192.0.2.9` as text:

```swift
let sorted = interfaces.sorted { first, second in
    (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
}
```

## Properties

| Property | Value |
|---|---|
| **Interface** | |
| `name` | The name, for example `en0` |
| `index` | The number that the system uses for the interface, `nil` if it cannot be looked up |
| **State** | |
| `isUp` | Whether the interface is enabled |
| `isRunning` | Whether its resources are allocated. This does not mean that it is connected |
| `isLoopback` | Whether it only reaches the device itself |
| `isPointToPoint` | Whether it is a point-to-point interface, like a tunnel |
| `supportsMulticast` | Whether it supports multicast |
| **Address** | |
| `family` | `.ipv4` or `.ipv6` |
| `address` | The address as text, without a zone: `fe80::1` and not `fe80::1%en0` |
| `scopedAddress` | The address, with a zone if it is an IPv6 link-local address: `fe80::1%en0` |
| `addressBytes` | The address as 4 or 16 bytes |
| `isLinkLocal` | Whether the address is in `169.254.0.0/16` or `fe80::/10` |
| **Network** | |
| `netmask` | The netmask, for example `255.255.255.0` |
| `prefixLength` | The length of the netmask, for example 24; `nil` if the netmask is missing, not valid or not contiguous |
| `broadcastAddress` | The broadcast address of an IPv4 network; on Linux, it can be equal to `address` or be the address of a peer |
| `destinationAddress` | The address of the other end of a point-to-point interface; can be equal to `address` |
| **Identity** | |
| `id` | New for every instance |
| `stableID` | Made of the name, family and address, so it is the same after a refresh |

## Good to Know

- **An address does not mean a connection.** `isUp` and `isRunning` do not tell
  you whether a server can be reached. On macOS, `isRunning` is also true for
  interfaces without a link.
- **The order is not defined.** Sort the result if you need a fixed order.
- **`Interface` is not `Equatable`, `Hashable` or `Comparable`**, because it
  depends on your app when two interfaces are equal. It is not `Sendable`
  either, so copy the values that you need in another task.
- **Addresses can be personal data.** Think about whether you need them before
  you write them to a log. `stableID` contains the address too, and so does the
  text that you get when you print an array of interfaces.
- **Linux is a bit different.** For example, an address can have a label like
  `eth0:1`, which is its `name` then.

## Documentation

The [documentation of the latest release](https://swiftpackageindex.com/gewill/swift-netutils/documentation/netutils)
is on the Swift Package Index. Since version 4.4.1, every public symbol is
documented, and there are articles about choosing an address, SwiftUI lists,
tests, platform differences and migration.

To read the documentation of the version you use, open your project in Xcode and
choose Product > Build Documentation.

[CHANGELOG](CHANGELOG) lists the changes of every release.

## Moving From svdo/swift-netutils

Replace the package URL with `https://github.com/gewill/swift-netutils`. The last
release of the original is 4.2.1, and releases from 4.3.0 on are made here. No
public API of 4.2.1 was removed or has a different signature.

If another package that you depend on still uses the original URL, Swift Package
Manager warns about a conflicting identity. It cannot resolve the packages if
that package does not allow the version that you ask for. Update that package
first.

What is different:

- `allInterfaces()` does not crash anymore if the system returns an entry without
  an address, or if an address cannot be converted to text.
- On Linux, `broadcastAddress` is the broadcast address of the interface, and not
  the address of the interface itself. If no broadcast address is configured, it
  is still equal to that, or it is the address of a peer if the address has one.
- `Interface` has more properties. If your own code already declares a property
  with the same name, you may have to rename it.
- The package needs Swift 5.9 and the platform versions [above](#requirements).
- Swift Package Manager is the only way to install the library. There is no
  podspec, and Carthage is not supported.

The maintainer of this repository uses the library on Apple platforms. The Linux
support comes from the original.

## Background

When this library was written, Swift code could not import the APIs around
network interfaces, because they were not available as a module. The original
author describes the solution [in a blog post][blog-post]. Current SDKs have
these modules, so the library does not need a module map of its own anymore.

## License

NetUtils was written by Stefan van den Oord and is released under the
[MIT license](LICENSE.txt), copyright (c) 2015 Stefan van den Oord.

[upstream]: https://github.com/svdo/swift-netutils
[blog-post]: https://medium.com/@stefanvdoord/using-system-headers-in-swift-8731e972adfe
