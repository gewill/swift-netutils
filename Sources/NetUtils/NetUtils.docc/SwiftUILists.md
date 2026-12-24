# Showing Interfaces in a SwiftUI List

Keep the rows of a list stable when you refresh it, and show the interfaces in an order that makes sense.

## Overview

``Interface`` is `Identifiable`, so SwiftUI accepts an array of interfaces in a `List` or `ForEach`. For a list that you
refresh, use ``Interface/stableID`` as the identity instead.

### Give Rows a Stable Identity

``Interface/id`` is new for every instance. If you use it, every row has another identity after each call of
``Interface/allInterfaces()``. SwiftUI then replaces all rows, even if nothing changed, and state such as the selection
gets lost. With ``Interface/stableID``, a row keeps its identity as long as the interface has the address:

```swift
struct InterfaceList: View {
    @State private var interfaces: [Interface] = []

    var body: some View {
        List(interfaces, id: \.stableID) { interface in
            VStack(alignment: .leading) {
                Text(interface.name)
                Text(interface.scopedAddress ?? "-").font(.footnote)
            }
        }
        .onAppear { interfaces = Interface.allInterfaces() }
        .refreshable { interfaces = Interface.allInterfaces() }
    }
}
```

### Find Out What Changed

``Interface/stableID`` also helps to compare two results:

```swift
let before = Set(old.map { $0.stableID })
let added = new.filter { !before.contains($0.stableID) }
```

The value only covers the name, family and address. An interface that goes down but keeps its address has the same
value, so compare ``Interface/isUp`` and the other properties yourself if you need to know that.

### Sort the Interfaces

The order of ``Interface/allInterfaces()`` is not defined. Sort the result to keep the rows at the same place. If you
sort by address, compare the bytes, because `192.0.2.10` comes before `192.0.2.9` as text:

```swift
let sorted = interfaces.sorted { first, second in
    (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
}
```

### Declare Your Own Conformance

If you need the same order in many places, you can make the class `Comparable` in your app:

```swift
extension NetUtils.Interface: Swift.Comparable {
    public static func == (lhs: NetUtils.Interface, rhs: NetUtils.Interface) -> Bool {
        return lhs.id == rhs.id
    }

    public static func < (lhs: NetUtils.Interface, rhs: NetUtils.Interface) -> Bool {
        return lhs.address ?? "" < rhs.address ?? ""
    }
}
```

Swift 6 warns about a conformance of a type from one module to a protocol from another. The module names in the first
line tell the compiler that this is intended. Do this in an app and not in a library, because two modules that declare
the same conformance get in each other's way.

NetUtils does not declare `Equatable`, `Hashable` or `Comparable` itself. If it did, generic code such as `sorted()`
would use its implementation instead of the one in your app, without an error.

### Use the Values in Another Task

``Interface`` is not `Sendable`. To pass the values to another task or actor, copy what you need into a value type:

```swift
struct AddressRow: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let address: String

    init(_ interface: Interface) {
        id = interface.stableID
        name = interface.name
        address = interface.scopedAddress ?? "-"
    }
}
```

Such a type is also a good model for the rows of a list. It is `Hashable`, so SwiftUI and your own code can compare two
values.
