# Choosing an Interface and an Address

Find the addresses that belong together, and pick the one that suits your purpose.

## Overview

``Interface/allInterfaces()`` returns one instance for each address. The state, such as ``Interface/isUp``, belongs to
the interface and is the same in all of its instances. The address, the netmask and the broadcast address belong to the
single address.

### Group the Addresses of an Interface

All addresses of an interface have the same ``Interface/index``. It is `nil` if the system reports no number for the name
of an instance, which can happen on Linux, for example for an address with a label. Leave those instances out, because
they can be of different interfaces:

```swift
let interfaces = Interface.allInterfaces().filter { $0.index != nil }
let addressesByIndex = Dictionary(grouping: interfaces, by: \.index)
```

Grouping by ``Interface/name`` gives the same result on Apple platforms. On Linux, an IPv4 address can have a label that
is reported as its name. An unusual label can also give it the index of another interface, see <doc:PlatformDifferences>.

### Pick a Kind of Address

Use ``Interface/family`` to select IPv4 or IPv6, and ``Interface/isLinkLocal`` to leave out addresses that are only valid
on one link. This finds an IPv4 address that is a good candidate to show to a user:

```swift
func firstIPv4Candidate(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
    return interfaces
        .filter { $0.family == .ipv4 && $0.isUp && $0.isRunning }
        .filter { !$0.isLoopback && !$0.isPointToPoint && !$0.isLinkLocal }
        .compactMap { $0.address }
        .first
}
```

The second filter also leaves out point-to-point interfaces. These are tunnels, such as the ones of a VPN, and PPP
connections. The cellular connection of a phone can be one of them too, so the function can return `nil` on a device
that has no other connection. Remove that condition if you want these addresses as well.

This does not prove that other devices can reach the address. On macOS, for example, an interface without a link can also
be running, see <doc:PlatformDifferences>. A device can also have several addresses that match, for example the address of
a virtual bridge, and the order of the result is not defined. If it matters which one you get, let the user choose.

The result also does not tell the state of an IPv6 address. It can contain addresses that are still being checked for
duplicates or failed that check, deprecated addresses, and temporary addresses that change over time.

### Connect to a Link-Local Address

An IPv6 address in `fe80::/10` is only valid on one link, and the same address can exist on several interfaces of the
system. The address alone is therefore not enough to connect to it. There are two ways to name the interface as well:

- As text, use ``Interface/scopedAddress``. It adds the interface name as the zone: `fe80::1%en0`.
- As a number, use ``Interface/index``, for example as `sin6_scope_id` of a `sockaddr_in6`.

The zone only has a meaning on this device. Leave it out when you send the address to another device, which has its own
interface names.

IPv4 has link-local addresses too, in `169.254.0.0/16`. ``Interface/isLinkLocal`` is also true for them, but they have
no zone, so ``Interface/scopedAddress`` is the same as ``Interface/address``.

### Describe the Network

``Interface/prefixLength`` turns the netmask into the short notation. Together with the address it describes the network
that the interface is connected to:

```swift
if let address = interface.address, let prefixLength = interface.prefixLength {
    print("\(address)/\(prefixLength)")
}
```

For `192.0.2.10` with the netmask `255.255.255.0`, this prints `192.0.2.10/24`. To calculate with the address, use
``Interface/addressBytes``.

### Know When There Is Another Address

The kind of the interface determines whether ``Interface/broadcastAddress`` or ``Interface/destinationAddress`` can have a
value in the result of ``Interface/allInterfaces()``:

| Interface | `broadcastAddress` | `destinationAddress` |
|---|---|---|
| Supports broadcast, IPv4 address | The broadcast address of the network, `nil` if the system does not report it | `nil` |
| Supports broadcast, IPv6 address | `nil`, IPv6 has no broadcast | `nil` |
| Point-to-point | `nil` | The other end, `nil` if the system does not report it |
| Loopback | `nil` | `nil` |

Both can be equal to ``Interface/address``, so compare them before you use them. On Linux, for example, this happens in
these cases:

- ``Interface/broadcastAddress``, if an IPv4 address is configured without a broadcast address.
- ``Interface/destinationAddress``, if an IPv4 address is added to a tunnel without an address for the other end. For an
  IPv6 address, the value is `nil` in that case.

On Linux, ``Interface/broadcastAddress`` can also be the address of a peer, see <doc:PlatformDifferences>.
