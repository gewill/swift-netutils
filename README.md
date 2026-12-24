# NetUtils for Swift

[![CI](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml/badge.svg)](https://github.com/gewill/swift-netutils/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.txt)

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
- The package manifest uses Swift tools version 5.9 and declares its platforms:
  iOS 15, Mac Catalyst 15, macOS 12 and tvOS 15.
- The code for Swift 3 and 4, the Xcode project, the generated documentation and
  the sample apps are gone. Swift Package Manager is the supported way to use
  the library; Carthage is not supported anymore.

There are no changes to the public API or to the values it returns. See
[CHANGELOG](CHANGELOG) for the details of every release.

## Installation

Add the package in Xcode with the URL of this repository, or in
`Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/gewill/swift-netutils", from: "4.3.0")
]
```

Then add the product `NetUtils` to your target and `import NetUtils`.

The library is built and tested on iOS, tvOS, Mac Catalyst and macOS. The Linux
support of upstream is kept and its tests run on every change, but it is not
used by the maintainer of this fork.

`NetUtils.podspec.json` is kept for projects that refer to this repository from
a Podfile with `:git`. The fork does not publish to the CocoaPods trunk; the pod
named `NetUtils` there is upstream 4.2.1.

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

`Interface` is `Identifiable`. It is neither `Equatable` nor `Comparable`, so
that you can define the order that suits your app.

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
