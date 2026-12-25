# Platform Differences

Learn where Apple platforms and Linux behave differently, and which platforms are tested.

## Overview

The library uses the same system functions everywhere, but the systems do not report everything in the same way.

### Supported Platforms

| Platform | Minimum version | Checked for every change of the code |
|---|---|---|
| macOS | 12 | Built and tested |
| iOS | 15 | Built |
| Mac Catalyst | 15 | Built |
| tvOS | 15 | Built |
| Linux with glibc | - | Built and tested with Swift 5.9, 5.10 and 6.4 |

The package manifest does not declare watchOS and visionOS, and they are not checked. Other platforms are not
supported. The source code imports either Darwin or Glibc, so it does not compile without one of them.

The package needs Swift 5.9 or later, and it builds in the Swift 5 language mode.

### Names of an Interface on Linux

On Linux, an IPv4 address can have a label, such as `eth0:1` for an address of `eth0`. The system reports the label
instead of the interface name, and so does ``Interface/name``. An address of the same interface without a label has the name
`eth0`. ``Interface/index`` is the same for all of them, if the label has this form: the interface name, a colon and more
text.

The system also accepts other labels. ``Interface/index`` is `nil` for an address with such a label. There is one
exception: if the label is the name of another interface, alone or with a colon and more text behind it, the value is the
index of that other interface.

The label is also part of ``Interface/stableID``, so that value changes if the label changes.

The loopback interface is called `lo` on Linux and `lo0` on Apple platforms. Use ``Interface/isLoopback`` to recognize it.

### Running Interfaces

``Interface/isRunning`` is the flag `IFF_RUNNING`. Both systems describe it as "resources allocated", but it does not
mean the same in practice:

- On Linux, it follows the operational state of the interface. It is false, for example, for a virtual cable (`veth`) that
  is up while its other end is down.
- On macOS, it is also true for interfaces without a link, which `ifconfig` lists as `status: inactive`.

So do not use it to find out whether a cable is connected or Wi-Fi is joined.

### Broadcast Addresses

Linux allows an IPv4 address without a broadcast address on an interface that supports broadcast. The address itself is
reported in that case, so ``Interface/broadcastAddress`` is equal to ``Interface/address``.

Such an address can have an address for the other end instead, a peer, as in
`ip addr add 192.0.2.10 peer 192.0.2.20 dev eth0`. Then the peer is reported, and ``Interface/broadcastAddress`` is the
address of the peer. ``Interface/destinationAddress`` is `nil`, because the interface is not point-to-point. A comparison
with ``Interface/address`` does not find this case. If you need a broadcast address that you can rely on, compute it from
``Interface/address`` and ``Interface/netmask``. A network with a ``Interface/prefixLength`` of 31 or 32 has none.

Before version 4.4.0, the value was the address itself for every address of such an interface on Linux, also for IPv6
and for an address with a peer. That was a mistake in the library.

### The Same Address Several Times

On Linux, an interface can have the same IPv4 address several times with a different netmask. A tunnel can also have it
several times with a different other end. You get an instance for each of them, all with the same ``Interface/stableID``.
If you need to tell them apart, add the ``Interface/netmask`` and the ``Interface/destinationAddress``:

```swift
let key = [interface.stableID, interface.netmask ?? "-", interface.destinationAddress ?? "-"]
```

### Zones

``Interface/address`` never contains a zone in the result of ``Interface/allInterfaces()``, on any platform. There is only
a difference for an interface that you create yourself with an address like `fe80::1%en0`:

- On Apple platforms, ``Interface/isLinkLocal`` is true. If the system has an interface with this name,
  ``Interface/addressBytes`` contains its index in the third and fourth byte, which are zero in the address itself.
- On Linux, the address is not accepted. ``Interface/isLinkLocal`` is false, and ``Interface/addressBytes`` is `nil`.

To avoid this, create the interface with the address `fe80::1` and use ``Interface/scopedAddress``.
