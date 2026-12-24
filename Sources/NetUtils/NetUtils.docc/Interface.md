# ``NetUtils/Interface``

## Topics

### Listing Interfaces

- ``allInterfaces()``

### Identifying an Interface

- ``name``
- ``index``
- ``stableID``
- ``id``
- <doc:SwiftUILists>

### Addresses

- ``family-swift.property``
- ``Family-swift.enum``
- ``address``
- ``scopedAddress``
- ``addressBytes``
- ``isLinkLocal``
- ``netmask``
- ``prefixLength``
- ``broadcastAddress``
- ``destinationAddress``

### State and Capabilities

- ``isUp``
- ``isRunning``
- ``isLoopback``
- ``isPointToPoint``
- ``supportsMulticast``

### Creating Interfaces for Tests

- ``init(name:family:address:netmask:running:up:loopback:multicastSupported:broadcastAddress:)``
- ``createTestDummy(_:family:address:multicastSupported:broadcastAddress:)``
- <doc:TestingYourCode>

### Describing an Interface

- ``description``
- ``debugDescription``
