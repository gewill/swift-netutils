# NetUtils for Swift

[![CI](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml/badge.svg)](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)
[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fgewill%2Fswift-netutils%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/gewill/swift-netutils)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fgewill%2Fswift-netutils%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/gewill/swift-netutils)

> **This repository continues [svdo/swift-netutils][upstream], which is archived
> and no longer updated.** The last release there is 4.2.1. Releases from 4.3.0
> on are made here, with the same module name, API and MIT license. To move
> over, replace the package URL with `https://github.com/gewill/swift-netutils`.

Swift library that simplifies getting information about your network interfaces
and their properties. It is a wrapper around the BSD API `getifaddrs`, to make
it easy to use from Swift.

## About This Fork

The library was written by Stefan van den Oord, and this fork starts from his
4.2.1. His copyright and the [MIT license](LICENSE.txt) are kept as they are.

Differences from upstream 4.2.1:

- `Interface.allInterfaces()` no longer crashes on a `getifaddrs` entry that has
  no address (`ifa_addr` is `NULL`); such an entry is skipped.
- A failing `inet_ntop` gives an `Interface` without an address instead of a
  crash.
- On Linux, `broadcastAddress` is the broadcast address of the interface. Upstream
  returns the address of the interface itself, which you now only get if the
  interface supports broadcast but has no broadcast address.
- `Interface` has more properties, see [Usage](#usage).
- The package manifest uses Swift tools version 5.9 and declares its platforms:
  iOS 15, Mac Catalyst 15, macOS 12 and tvOS 15.
- The code for Swift 3 and 4, the Xcode project, the generated documentation and
  the sample apps are gone. Swift Package Manager is the supported way to use
  the library; there is no podspec, and Carthage is not supported anymore.

No public API of 4.2.1 was removed or has a different signature. See
[CHANGELOG](CHANGELOG) for the details of every release.

## Installation

Add the package in Xcode with the URL of this repository, or in
`Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/gewill/swift-netutils", from: "4.4.0")
]
```

Then add the product `NetUtils` to your target and `import NetUtils`.

The library is built for iOS, tvOS, Mac Catalyst and macOS, and its tests run on
macOS and Linux on every change. The Linux support comes from upstream and is
not used by the maintainer of this fork.

## Usage

This module contains only one class: `Interface`. This class represents a
network interface. It has a static method to list all interfaces, somewhat
surprisingly called `allInterfaces()`. This will return an array of `Interface`
objects, which contain properties like their IP address, family, whether they
are up and running, etc.

```swift
import NetUtils

for interface in Interface.allInterfaces() where interface.isUp && !interface.isLoopback {
    print(interface.name, interface.family.toString(), interface.address ?? "-")
}
```

Please note that both IPv4 and IPv6 interfaces are supported. An interface name
that has several addresses, for example one IPv4 address and a few IPv6
addresses, is returned as several `Interface` instances. IPv6 addresses are
returned without a zone, so `fe80::1` and not `fe80::1%en0`.

Version 4.4.0 added these properties:

| Property | Value |
|---|---|
| `isPointToPoint` | Whether the interface connects to one other end, like most VPN interfaces |
| `destinationAddress` | The address of that other end, `nil` if the system reports none; can be equal to `address` |
| `index` | The number that the system uses for the interface, `nil` if there is no interface with this name |
| `prefixLength` | The length of the `netmask`, for example 24 for `255.255.255.0`; `nil` if the netmask is missing, not valid or not contiguous |
| `isLinkLocal` | Whether the address is in `169.254.0.0/16` or `fe80::/10` |
| `scopedAddress` | The address, with a zone if it is an IPv6 link-local address: `fe80::1%en0` |
| `stableID` | Identifies the combination of interface name, family and address |

`Interface` is `Identifiable`. Its `id` is new for every instance, so it differs
between two calls of `allInterfaces()`. Use `stableID` to recognize the same
address of the same interface in both results:

```swift
ForEach(interfaces, id: \.stableID) { interface in
    Text(interface.scopedAddress ?? "-")
}
```

`Interface` is neither `Equatable` nor `Comparable`, so that you can define the
order that suits your app.

## Background Info

Some system APIs you can simply use from Swift, but others you cannot. The
difference is that some are made available as a module, and some are not. When
this library was written, the APIs around network interfaces were not exposed as
a module, which is documented [in a blog post][blog-post] by the original
author. Current SDKs expose them, and the library no longer needs a module map
of its own.

## License

This project is released under the [MIT license](LICENSE.txt), copyright (c)
2015 Stefan van den Oord.

[upstream]: https://github.com/svdo/swift-netutils
[blog-post]: https://medium.com/@stefanvdoord/using-system-headers-in-swift-8731e972adfe
