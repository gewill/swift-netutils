# Migrating From svdo/swift-netutils

Replace the archived original package with this one.

## Overview

This package continues [svdo/swift-netutils](https://github.com/svdo/swift-netutils), which is archived. The last release
there is 4.2.1. The first release here is 4.3.0, with the same module name and the same license.

### Replace the Package

Change the URL and the version of the dependency:

```swift
.package(url: "https://github.com/gewill/swift-netutils", from: "4.4.0")
```

The product is still called `NetUtils`, and the package is still called `swift-netutils`. You do not have to change your
targets or any `import NetUtils`.

Another package that you depend on can still use the URL of the original repository. Swift Package Manager then warns
about a conflicting identity, because both packages are called `swift-netutils`. If the version requirement of that
package excludes the version that you ask for, for example because it only allows 4.2, the packages cannot be resolved.
Update that package first.

Swift Package Manager is the only way to install the library. There is no podspec, and Carthage is not supported.

### Check the Requirements

The manifest of 4.2.1 did not declare any platforms. This package requires iOS 15, Mac Catalyst 15, macOS 12 or tvOS 15,
and Swift 5.9.

### What Is Different

No public API of 4.2.1 was removed or has a different signature. These results are different:

| Version | Situation | 4.2.1 | Now |
|---|---|---|---|
| 4.3.0 | `getifaddrs` returns an entry without an address | Crash | The entry is skipped |
| 4.3.0 | `inet_ntop` fails | Crash | The address or netmask is `nil` |
| 4.4.0 | ``Interface/broadcastAddress`` on Linux | The address of the interface | The broadcast address, `nil` for IPv6; see <doc:PlatformDifferences> if none is configured |
| 4.4.0 | ``Interface/debugDescription`` of an interface that is not running | No space before `(not running)` | A space |

If your code works around one of these problems, you can remove the workaround, with one exception. On Linux,
``Interface/broadcastAddress`` is still equal to ``Interface/address`` if no broadcast address is configured. Keep the code
that compares the two. If such an address has a peer, the value is the address of the peer since version 4.4.0, and that
comparison does not find it, see <doc:PlatformDifferences>.

### What Is New

Version 4.4.0 added these properties:

- ``Interface/isPointToPoint`` and ``Interface/destinationAddress`` for tunnels.
- ``Interface/index`` to find the addresses that belong together.
- ``Interface/prefixLength``, computed from the netmask.
- ``Interface/isLinkLocal`` and ``Interface/scopedAddress`` for link-local addresses.
- ``Interface/stableID`` to recognize an address after a refresh.

Your code can already have a property with one of these names. What you have to do depends on where it is:

- In a subclass of ``Interface``: rename it, because the subclass does not compile anymore.
- In an `extension`, in the same module as the code that uses it: nothing. Your code keeps using your property.
- In an `extension` in another module than the code that uses it: rename it if the compiler reports an ambiguous use.
- In an `extension` of a protocol that you let ``Interface`` conform to: rename it. Code that reads the property of an
  ``Interface`` gets the value of the library now, and the compiler does not report that.
