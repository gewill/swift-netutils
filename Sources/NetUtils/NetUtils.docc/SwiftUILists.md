# Showing Interfaces in a SwiftUI List

Keep the rows of a list stable when you refresh it, and show the interfaces in an order that makes sense.

## Overview

``Interface`` is `Identifiable`, so SwiftUI accepts an array of interfaces in a `List` or `ForEach`. For a list that you
refresh, use ``Interface/stableID`` as the identity instead.

### Give Rows a Stable Identity

``Interface/id`` is new for every instance. If you use it, every row has another identity after each call of
``Interface/allInterfaces()``. SwiftUI then replaces all rows, even if nothing changed, and state such as the selection
gets lost. With ``Interface/stableID``, a row keeps its identity as long as the name, the family and the address are the
same:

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

SwiftUI offers the gesture to pull down the list for a refresh on iOS and iPadOS. Where the list has no such gesture,
for example on macOS and tvOS, add a button that assigns the result of ``Interface/allInterfaces()`` again.

### Find Out What Changed

``Interface/stableID`` also helps to compare two results:

```swift
let before = Set(old.map { $0.stableID })
let added = new.filter { !before.contains($0.stableID) }
```

The value only covers the name, family and address. An interface that goes down but keeps its address has the same
value, so compare ``Interface/isUp`` and the other properties yourself if you need to know that.

On Linux, this example misses an entry if the interface already had the same address with a different netmask or a
different other end. It also reports an address as added if only its label changed, because the label is part of the name.
See <doc:PlatformDifferences>.

### Sort the Interfaces

The order of ``Interface/allInterfaces()`` is not defined. Sort the result to keep the rows at the same place. If you
sort by address, compare the bytes, because `192.0.2.10` comes before `192.0.2.9` as text:

```swift
let sorted = interfaces.sorted { first, second in
    (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
}
```

This mixes IPv4 and IPv6 addresses, so filter by ``Interface/family`` first if you want to separate them. Several
interfaces can have the same address, such as `fe80::1`. Compare the ``Interface/name`` as well if their order matters.

If you need this order in many places, put it in an extension:

```swift
extension Array where Element == Interface {
    func sortedByAddress() -> [Interface] {
        return sorted { first, second in
            (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
        }
    }
}
```

### Think Twice Before You Add a Conformance

NetUtils does not declare `Equatable`, `Hashable` or `Comparable` for ``Interface``, so you can do that in your app. A
function like the one above is usually the better choice. If you do need `Comparable`, mind two things:

- Use the same properties for `==` and `<`. For any two values, exactly one of `a == b`, `a < b` and `b < a` has to be
  true. Comparing ``Interface/id`` in `==` and ``Interface/address`` in `<` breaks this rule, because two instances with
  the same address have a different `id`.
- Write the module names, as in `extension NetUtils.Interface: Swift.Comparable`. Otherwise the Swift 6 compiler warns about
  a conformance of a type from one module to a protocol from another.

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

Such a type is also a good model for the rows of a list, because it only contains what a row shows. Two values are equal
if all of their properties are.

If your module isolates its code to the main actor by default, as the target of a new app in Xcode does, declare the type
as `nonisolated struct AddressRow`. Otherwise the compiler reports it when you create or compare the values outside the
main actor: as a warning in the Swift 5 language mode, and as an error in the Swift 6 language mode.
