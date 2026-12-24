# ``NetUtils``

List the network interfaces of the system with their addresses and state.

## Overview

NetUtils is a wrapper around the BSD API `getifaddrs`. It has one class, ``Interface``. Call
``Interface/allInterfaces()`` and use the properties of the interfaces that you need:

```swift
import NetUtils

for interface in Interface.allInterfaces() where interface.isUp && !interface.isLoopback {
    print(interface.name, interface.family.toString(), interface.address ?? "-")
}
```

Three things are good to know before you start:

- There is one ``Interface`` instance for each address, so an interface can be in the result several times. See
  <doc:ChoosingAddresses>.
- ``Interface/address`` has no zone. For an IPv6 link-local address, ``Interface/scopedAddress`` adds it.
- The result is a snapshot, and ``Interface/id`` is different every time. Use ``Interface/stableID`` to recognize an
  address after a refresh. See <doc:SwiftUILists>.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:ChoosingAddresses>
- ``Interface``

### Using Interfaces in an App

- <doc:SwiftUILists>
- <doc:TestingYourCode>

### Platforms and Versions

- <doc:PlatformDifferences>
- <doc:MigratingFromUpstream>
