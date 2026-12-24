# ``NetUtils``

List the network interfaces of the system with their addresses and state.

## Overview

NetUtils is a wrapper around the BSD API `getifaddrs`. Call ``Interface/allInterfaces()`` and use the
properties of the interfaces that you need:

```swift
import NetUtils

for interface in Interface.allInterfaces() where interface.isUp && !interface.isLoopback {
    print(interface.name, interface.family.toString(), interface.address ?? "-")
}
```

### One Instance for Each Address

An interface that has several addresses, for example one IPv4 address and a few IPv6 addresses, is returned as
several ``Interface`` instances with the same ``Interface/name``. To get everything that belongs to one interface,
group by name:

```swift
let addressesByName = Dictionary(grouping: Interface.allInterfaces(), by: \.name)
```

### Link-Local Addresses

An IPv6 link-local address such as `fe80::1` can exist on several interfaces, so you also need to know the
interface to connect to it. ``Interface/address`` never includes that information in the result of
``Interface/allInterfaces()``. Use ``Interface/scopedAddress`` to get `fe80::1%en0`.

### Refreshing a List

The result is a snapshot, so call ``Interface/allInterfaces()`` again to see changes. ``Interface/id`` is different
every time. Use ``Interface/stableID`` to recognize the same address of the same interface, for example in SwiftUI:

```swift
ForEach(interfaces, id: \.stableID) { interface in
    Text(interface.scopedAddress ?? "-")
}
```

## Topics

### Network Interfaces

- ``Interface``
