# Choosing an Interface and an Address

Find the addresses that belong together, and pick the one that suits your purpose.

## Overview

``Interface/allInterfaces()`` returns one instance for each address. The state, such as ``Interface/isUp``, belongs to
the interface and is the same in all of its instances. The address, the netmask and the broadcast address differ.

### Group the Addresses of an Interface

All addresses of an interface have the same ``Interface/index``:

```swift
let addressesByIndex = Dictionary(grouping: Interface.allInterfaces(), by: \.index)
```

Grouping by ``Interface/name`` gives the same result on Apple platforms. On Linux, an IPv4 address can have a label that
is reported as its name, see <doc:PlatformDifferences>.

### Pick a Kind of Address

Use ``Interface/family`` to select IPv4 or IPv6, and ``Interface/isLinkLocal`` to leave out addresses that are only valid
on one link. This finds an IPv4 address that other devices in the network can use:

```swift
func firstUsableIPv4Address(in interfaces: [Interface] = Interface.allInterfaces()) -> String? {
    return interfaces.first { interface in
        interface.family == .ipv4 && interface.isUp && interface.isRunning
            && !interface.isLoopback && !interface.isLinkLocal
    }?.address
}
```

A device can have several addresses that match, for example one for Wi-Fi and one for a tunnel, and the order of the
result is not defined. If it matters which one you get, let the user choose.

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

An interface supports broadcast or is point-to-point. That determines whether ``Interface/broadcastAddress`` or
``Interface/destinationAddress`` can have a value:

| Interface | `broadcastAddress` | `destinationAddress` |
|---|---|---|
| Supports broadcast, IPv4 address | The address that reaches all devices of the network | `nil` |
| Supports broadcast, IPv6 address | `nil`, IPv6 has no broadcast | `nil` |
| Point-to-point | `nil` | The other end, `nil` if the system does not report it |
| Loopback | `nil` | `nil` |

The address of the other end can be equal to ``Interface/address``. The interface does not tell you a separate address
for the other end in that case.
