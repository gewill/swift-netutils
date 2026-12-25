//  Copyright (c) 2015 Stefan van den Oord. All rights reserved.

import Foundation
#if os(Linux)
    import Glibc
    /// The type that the `IFF_` constants have in Swift on this platform.
    typealias Flags = Int
    /// glibc keeps `ifa_broadaddr` and `ifa_dstaddr` in the union `ifa_ifu`; both members are the same pointer.
    func broadcastOrDestinationAddress(_ data: ifaddrs) -> UnsafeMutablePointer<sockaddr>? { return data.ifa_ifu.ifu_dstaddr }
    /// The size of an IPv4 socket address. A `sockaddr` has no length field on Linux.
    func socketLength4(_ addr: UnsafePointer<sockaddr>) -> UInt32 { return UInt32(MemoryLayout<sockaddr>.size) }
#else
    import Darwin
    /// The type that the `IFF_` constants have in Swift on this platform.
    typealias Flags = Int32
    /// `ifa_broadaddr` is a macro for `ifa_dstaddr`.
    func broadcastOrDestinationAddress(_ data: ifaddrs) -> UnsafeMutablePointer<sockaddr>? { return data.ifa_dstaddr }
    /// The size of a socket address, which it contains itself on Darwin.
    func socketLength4(_ addr: UnsafePointer<sockaddr>) -> UInt32 { return socklen_t(addr.pointee.sa_len) }
#endif

/**
 * One address of a network interface, with the properties of that interface.
 *
 * A network interface is a connection between the system and a network, for example `en0` or `lo0`. It can have several
 * addresses. ``allInterfaces()`` returns one instance for each of them, so an interface with one IPv4 address and two
 * IPv6 addresses is represented by three instances with the same ``index``.
 *
 * ```swift
 * for interface in Interface.allInterfaces() where interface.isUp && !interface.isLoopback {
 *     print(interface.name, interface.family.toString(), interface.address ?? "-")
 * }
 * ```
 *
 * The values are a snapshot from the moment that ``allInterfaces()`` was called. An instance does not change when the
 * network does. Call ``allInterfaces()`` again to get the current state, and use ``stableID`` to find the same address in
 * both results.
 *
 * ### Comparing and Sorting
 *
 * `Interface` is `Identifiable`, but not `Equatable`, `Hashable` or `Comparable`. It depends on your app whether two
 * instances with the same address are equal, and in which order you want to show them. Sort with a closure, see
 * <doc:SwiftUILists>.
 *
 * `Interface` is not `Sendable` either: it can have subclasses, and ``id`` can be changed. Copy the values that you need
 * into a type of your own to use them in another task or actor.
 *
 * ### Subclassing
 *
 * You can subclass `Interface`, for example to override a property in a test, see <doc:TestingYourCode>.
 *
 * - Note: A new version can add properties to this class. If a subclass already declares a member with the same name, it
 *   does not compile anymore until you rename that member. The same can happen if you declare a property with that name
 *   in an `extension` in one module and use it in another. An `extension` in the module that uses it keeps working. If
 *   `Interface` gets a property with that name from an `extension` of a protocol, the new property of the class replaces
 *   it, and the compiler does not report that.
 */
open class Interface : CustomStringConvertible, CustomDebugStringConvertible {
    /**
     * A `UUID` that is unique for every instance.
     *
     * Two instances never have the same `id` when they are created, not even if they describe the same address of the same
     * interface. The values from two calls of ``allInterfaces()`` are therefore always different. Use ``stableID`` if you need
     * a value that stays the same, for example for the rows of a list that you refresh.
     *
     * This is the requirement of the `Identifiable` protocol. It is a variable, so you can assign another value. The library
     * itself never changes it.
     */
    public var id = UUID()

    /**
     * The kind of an address: IPv4, IPv6 or another one.
     *
     * The raw values are numbers of this library. They are not the values of the system constants `AF_INET` and `AF_INET6`.
     *
     * The type is `Sendable`, so a type of your own that you use in another task or actor can contain it.
     */
    public enum Family : Int, Sendable {
        /**
         * An IPv4 address such as `192.0.2.10`, `AF_INET` in system APIs. The raw value is 0.
         */
        case ipv4
        
        /**
         * An IPv6 address such as `2001:db8::1`, `AF_INET6` in system APIs. The raw value is 1.
         */
        case ipv6
        
        /**
         * Any other kind of address. The raw value is 2.
         *
         * ``Interface/allInterfaces()`` never returns an interface of this family, because it skips such addresses. You only
         * get it if you create an interface with this family yourself.
         *
         * The library cannot interpret the ``Interface/address`` and ``Interface/netmask`` of such an interface. Its
         * ``Interface/addressBytes`` and ``Interface/prefixLength`` are nil, ``Interface/isLinkLocal`` is false, and
         * ``Interface/scopedAddress`` is the same as ``Interface/address``.
         */
        case other
        
        /**
         * Returns the name of the address family to show to a user.
         *
         * - Returns: `IPv4`, `IPv6` or `other`. The text is not localized.
         */
        public func toString() -> String {
            switch (self) {
                case .ipv4: return "IPv4"
                case .ipv6: return "IPv6"
                default: return "other"
            }
        }
    }
    
    /**
     * Returns the network interfaces of the system, one instance for each IPv4 and IPv6 address.
     *
     * An interface that has several addresses is returned as several instances with the same ``index``. Interfaces that are
     * down and loopback interfaces are included, so you usually filter the result:
     *
     * ```swift
     * let candidates = Interface.allInterfaces().filter { interface in
     *     interface.isUp && interface.isRunning && !interface.isLoopback
     * }
     * ```
     *
     * These are not part of the result:
     *
     * - An interface that has neither an IPv4 nor an IPv6 address.
     * - Addresses of another kind, such as the link-level (MAC) address of an interface.
     *
     * An IPv6 address is part of the result whatever its state is. It can be an address that the system still checks for
     * duplicates, a deprecated one or a temporary one. The library does not report that state.
     *
     * The result is a snapshot. It does not change when the network does, so call this function again to see changes. Every
     * call creates new instances with a new ``id``.
     *
     * The addresses are in the order in which the system function `getifaddrs` lists them. Its documentation does not
     * promise any order, so sort the result if the order matters to you.
     *
     * - Returns: The interfaces, or an empty array if `getifaddrs` fails. The error is not reported.
     */
    public static func allInterfaces() -> [Interface] {
        var ifaddrsPtr : UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddrsPtr) == 0 else { return [] }
        defer { freeifaddrs(ifaddrsPtr) }
        return interfaces(in: ifaddrsPtr)
    }

    /**
     * Converts a linked list as returned by `getifaddrs` into `Interface` instances. This is separate from
     * `allInterfaces()` so that tests can pass in entries that the machine running them does not have.
     *
     * Entries without an address and entries of a family other than IPv4 or IPv6 are skipped.
     */
    static func interfaces(in list: UnsafeMutablePointer<ifaddrs>?) -> [Interface] {
        var interfaces : [Interface] = []
        let linkIndexes = Interface.linkIndexes(in: list)
        var ifaddrPtr = list
        while let entry = ifaddrPtr {
            if let interface = Interface(data: entry.pointee, linkIndexes: linkIndexes) {
                interfaces.append(interface)
            }
            ifaddrPtr = entry.pointee.ifa_next
        }
        return interfaces
    }

    /**
     * The numbers of the interfaces by name, from the link-level entries of a list as returned by `getifaddrs`.
     *
     * The list has one such entry for every interface, which `allInterfaces()` does not report. Its address contains the
     * number of the interface. Reading it here is much cheaper than `if_nametoindex`, which reads the complete list of
     * interfaces again for every call on Darwin.
     *
     * On Linux, the entry has no address if the interface has no link-level address, like a `tun` device. Such an
     * interface is not in the result, and neither is the label of an address.
     *
     * Only the bytes of the number are read, at their position in the address. An entry can be shorter than the type
     * `sockaddr_dl` on Darwin, and Swift does not import the type `sockaddr_ll` on Linux.
     */
    private static func linkIndexes(in list: UnsafeMutablePointer<ifaddrs>?) -> [String: UInt32] {
        var indexes : [String: UInt32] = [:]
        var ifaddrPtr = list
        while let entry = ifaddrPtr {
            if let name = entry.pointee.ifa_name, let address = entry.pointee.ifa_addr {
                #if os(Linux)
                    // `int sll_ifindex` of a `sockaddr_ll`, behind `sll_family` and `sll_protocol` of two bytes each.
                    if address.pointee.sa_family == sa_family_t(AF_PACKET) {
                        let index = UnsafeRawPointer(address).loadUnaligned(fromByteOffset: 4, as: Int32.self)
                        if index > 0 { indexes[String(cString: name)] = UInt32(index) }
                    }
                #else
                    // `u_short sdl_index` of a `sockaddr_dl`, behind `sdl_len` and `sdl_family` of one byte each.
                    if address.pointee.sa_family == sa_family_t(AF_LINK) {
                        let index = UnsafeRawPointer(address).loadUnaligned(fromByteOffset: 2, as: UInt16.self)
                        if index > 0 { indexes[String(cString: name)] = UInt32(index) }
                    }
                #endif
            }
            ifaddrPtr = entry.pointee.ifa_next
        }
        return indexes
    }

    /**
     * Creates an interface for a test, with only the properties that you usually need there.
     *
     * The result does not have to exist in the system. These properties always have the same value:
     *
     * - ``isUp`` and ``isRunning`` are true.
     * - ``isLoopback`` and ``isPointToPoint`` are false.
     * - ``netmask``, ``prefixLength``, ``destinationAddress`` and ``index`` are nil.
     *
     * Use ``init(name:family:address:netmask:running:up:loopback:multicastSupported:broadcastAddress:)`` to choose the
     * netmask and the state. <doc:TestingYourCode> has examples of both.
     *
     * - Parameters:
     *   - name: The ``name`` of the interface, for example `en0`.
     *   - family: The ``family`` of `address`. It is not checked against the address.
     *   - address: The ``address``, for example `192.0.2.10`. It is used as it is, also if it is not a valid address.
     *   - multicastSupported: The value of ``supportsMulticast``.
     *   - broadcastAddress: The ``broadcastAddress``, or nil if there is none.
     * - Returns: An interface with these properties.
     */
    public static func createTestDummy(_ name:String, family:Family, address:String, multicastSupported:Bool, broadcastAddress:String?) -> Interface
    {
        return Interface(name: name, family: family, address: address, netmask: nil, running: true, up: true, loopback: false, multicastSupported: multicastSupported, broadcastAddress: broadcastAddress)
    }
    
    /**
     * Creates an interface with the given properties.
     *
     * Use this in tests and SwiftUI previews. To get the interfaces of the system, call ``allInterfaces()``.
     *
     * The values are used as they are. They are not checked, and the system is not asked whether such an interface exists.
     * You cannot set all properties: ``isPointToPoint`` is always false, and ``destinationAddress`` and ``index`` are always
     * nil. Override them in a subclass if you need another value, see <doc:TestingYourCode>.
     *
     * ```swift
     * let interface = Interface(name: "en0", family: .ipv4, address: "192.0.2.10", netmask: "255.255.255.0",
     *                           running: true, up: true, loopback: false, multicastSupported: true,
     *                           broadcastAddress: "192.0.2.255")
     * ```
     *
     * - Parameters:
     *   - name: The ``name`` of the interface, for example `en0`.
     *   - family: The ``family`` of `address` and `netmask`.
     *   - address: The ``address``, or nil if there is none.
     *   - netmask: The ``netmask`` in the notation of an address, or nil if there is none. ``prefixLength`` is computed
     *     from it.
     *   - running: The value of ``isRunning``.
     *   - up: The value of ``isUp``.
     *   - loopback: The value of ``isLoopback``.
     *   - multicastSupported: The value of ``supportsMulticast``.
     *   - broadcastAddress: The ``broadcastAddress``, or nil if there is none.
     * - Returns: An interface with these properties.
     */
    public init(name:String, family:Family, address:String?, netmask:String?, running:Bool, up:Bool, loopback:Bool, multicastSupported:Bool, broadcastAddress:String?) {
        self.name = name
        self.family = family
        self.address = address
        self.netmask = netmask
        self.running = running
        self.up = up
        self.loopback = loopback
        self.multicastSupported = multicastSupported
        self.broadcastAddress = broadcastAddress
    }

    /**
     * Creates an interface with all properties.
     *
     * This is not public, because a second public initializer makes an existing `let make = Interface.init` ambiguous.
     *
     * It is a convenience initializer, and the one above has to stay the only designated initializer. A subclass in
     * another module only inherits convenience initializers if every designated initializer is public. That also applies
     * to the convenience initializers that a client declares in an extension. In version 4.4.0, this one was a
     * designated initializer, and such code of clients did not compile.
     */
    convenience init(name:String, family:Family, address:String?, netmask:String?, running:Bool, up:Bool, loopback:Bool, multicastSupported:Bool, broadcastAddress:String?, pointToPoint:Bool, destinationAddress:String?, index:UInt32?) {
        self.init(name: name, family: family, address: address, netmask: netmask, running: running, up: up, loopback: loopback, multicastSupported: multicastSupported, broadcastAddress: broadcastAddress)
        self.pointToPoint = pointToPoint
        self.destinationAddressValue = destinationAddress
        self.indexValue = index
    }

    /**
     * Creates an Interface from one `getifaddrs` entry. Fails for an entry that `allInterfaces()` does not report:
     * one without a name or an address, or with an address of a family other than IPv4 or IPv6.
     *
     * - Parameter linkIndexes: The numbers of the interfaces of the same list by name, see `linkIndexes(in:)`.
     */
    convenience init?(data:ifaddrs, linkIndexes:[String: UInt32]) {
        guard let name = data.ifa_name, let family = Interface.extractFamily(data.ifa_addr) else { return nil }
        let flags = Flags(data.ifa_flags)
        // IPv6 has no broadcast. On Linux, an IPv6 entry with a peer has the peer's address in the same field.
        let broadcastValid : Bool = family == .ipv4 && ((flags & IFF_BROADCAST) == IFF_BROADCAST)
        let pointToPoint : Bool = ((flags & IFF_POINTOPOINT) == IFF_POINTOPOINT)
        let interfaceName = String(cString: name)
        // The list does not have the number for every name. On Linux, an address with a label such as `eth0:1` has the
        // label as its name, and an interface like a `tun` device has no link-level address. The system can look up
        // these names.
        let index = linkIndexes[interfaceName] ?? if_nametoindex(name)
        self.init(name: interfaceName,
            family: family,
            address: Interface.extractAddress(data.ifa_addr),
            netmask: Interface.extractAddress(data.ifa_netmask),
            running: ((flags & IFF_RUNNING) == IFF_RUNNING),
            up: ((flags & IFF_UP) == IFF_UP),
            loopback: ((flags & IFF_LOOPBACK) == IFF_LOOPBACK),
            multicastSupported: ((flags & IFF_MULTICAST) == IFF_MULTICAST),
            broadcastAddress: broadcastValid ? Interface.extractAddress(broadcastOrDestinationAddress(data)) : nil,
            pointToPoint: pointToPoint,
            destinationAddress: pointToPoint ? Interface.extractAddress(broadcastOrDestinationAddress(data)) : nil,
            index: index == 0 ? nil : index)
    }

    /// `ifa_addr` is `NULL` for an interface that has no address of the entry's kind, see `getifaddrs(3)`.
    static func extractFamily(_ address: UnsafeMutablePointer<sockaddr>?) -> Family? {
        guard let address = address else { return nil }
        if address.pointee.sa_family == sa_family_t(AF_INET) {
            return .ipv4
        }
        else if address.pointee.sa_family == sa_family_t(AF_INET6) {
            return .ipv6
        }
        else {
            return nil
        }
    }

    /// The address as text, or nil if there is none or if it is not an IPv4 or IPv6 address.
    static func extractAddress(_ address: UnsafeMutablePointer<sockaddr>?) -> String? {
        guard let address = address else { return nil }
        if (address.pointee.sa_family == sa_family_t(AF_INET)) {
            return extractAddress_ipv4(address)
        }
        else if (address.pointee.sa_family == sa_family_t(AF_INET6)) {
            return extractAddress_ipv6(address)
        }
        else {
            return nil
        }
    }

    /// The IPv4 address in dotted notation, or nil if `getnameinfo` fails.
    static func extractAddress_ipv4(_ address:UnsafeMutablePointer<sockaddr>) -> String? {
        var hostname = [CChar](repeating: 0, count: Int(2049))
        guard getnameinfo(address, socklen_t(socketLength4(address)), &hostname,
                          socklen_t(hostname.count), nil, socklen_t(0), NI_NUMERICHOST) == 0 else { return nil }
        return hostname.withUnsafeBufferPointer { $0.baseAddress.map { String(cString: $0) } }
    }

    /// The IPv6 address without its zone, or nil if `inet_ntop` fails.
    ///
    /// - Parameter bufferLength: Size of the buffer handed to `inet_ntop`; only tests pass anything but the default.
    static func extractAddress_ipv6(_ address:UnsafeMutablePointer<sockaddr>, bufferLength:Int = Int(INET6_ADDRSTRLEN)) -> String? {
        var ip = [CChar](repeating: 0, count: bufferLength)
        return address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { addr6 in
            ip.withUnsafeMutableBufferPointer { buffer in
                // inet_ntop returns NULL when it fails, for example with ENOSPC for a buffer that is too small.
                guard let text = inet_ntop(AF_INET6, &addr6.pointee.sin6_addr, buffer.baseAddress, socklen_t(buffer.count)) else { return nil }
                return String(cString: text)
            }
        }
    }

    /**
     * The address as bytes: 4 for IPv4 and 16 for IPv6.
     *
     * The bytes are in network byte order, which is the order in which you read the address. For `192.0.2.10` the value is
     * `[192, 0, 2, 10]`, and for `2001:db8::1` the first two bytes are `0x20` and `0x01`.
     *
     * Use the bytes to sort or compare addresses. As text, `192.0.2.10` comes before `192.0.2.9`:
     *
     * ```swift
     * let sorted = interfaces.sorted { first, second in
     *     (first.addressBytes ?? []).lexicographicallyPrecedes(second.addressBytes ?? [])
     * }
     * ```
     *
     * This is nil if ``address`` is nil, if it is not a valid address of this ``family``, and if the family is
     * ``Family/other``. For the result of ``allInterfaces()``, only a missing address is possible.
     *
     * The conversion is done by the system function `inet_pton` each time that you read this property.
     *
     * - Note: The systems treat an address with a zone differently, see <doc:PlatformDifferences>. That only matters for
     *   an interface that you create yourself, because ``allInterfaces()`` returns addresses without a zone.
     */
    open var addressBytes: [UInt8]? {
        guard let addr = address else { return nil }
        return Interface.bytes(of: addr, family: family)
    }

    /// Network format representation of an address or netmask, or nil if the text is not valid for the family.
    private static func bytes(of text: String, family: Family) -> [UInt8]? {
        let af:Int32
        let len:Int
        switch family {
        case .ipv4:
            af = AF_INET
            len = 4
        case .ipv6:
            af = AF_INET6
            len = 16
        default:
            return nil
        }
        var bytes = [UInt8](repeating: 0, count: len)
        let result = inet_pton(af, text, &bytes)
        return ( result == 1 ) ? bytes : nil
    }

    /**
     * The number of bits of the address that identify the network, computed from ``netmask``.
     *
     * This is the number after the slash in a notation like `192.0.2.0/24`. It is 24 for the netmask `255.255.255.0`, and 64
     * for `ffff:ffff:ffff:ffff::`. It is between 0 and 32 for IPv4 and between 0 and 128 for IPv6.
     *
     * This is nil in these cases:
     *
     * - ``netmask`` is nil.
     * - ``netmask`` is not valid for this ``family``, or the family is ``Family/other``.
     * - ``netmask`` is not a run of ones followed by only zeros, such as `255.0.255.0`. There is no prefix length that
     *   describes such a netmask.
     */
    open var prefixLength: Int? {
        guard let netmask = netmask, let bytes = Interface.bytes(of: netmask, family: family) else { return nil }
        let length = bytes.reduce(0) { $0 + $1.nonzeroBitCount }
        // A contiguous netmask of this length has all of its ones in front.
        let contiguous = bytes.indices.allSatisfy { index in
            let ones = min(max(length - index * 8, 0), 8)
            return bytes[index] == UInt8(truncatingIfNeeded: 0xFF00 >> ones)
        }
        return contiguous ? length : nil
    }

    /**
     * Whether the address is a link-local address, which is only valid on the network link of this interface.
     *
     * This is true for an IPv4 address in `169.254.0.0/16` and for an IPv6 address in `fe80::/10`. Other devices can only use
     * such an address if they are on the same link.
     *
     * The same IPv6 link-local address can exist on several interfaces, so you also need to know the interface to connect to
     * it. In the result of ``allInterfaces()``, ``scopedAddress`` contains both.
     *
     * This is false if ``address`` is nil, if it is not a valid address of this ``family``, and if the family is
     * ``Family/other``.
     *
     * - Note: ``address`` has no zone in the result of ``allInterfaces()``. If you create an interface yourself with an
     *   address like `fe80::1%en0`, this is true on Apple platforms and false on Linux, because only `inet_pton` of Apple
     *   platforms accepts a zone.
     */
    open var isLinkLocal: Bool {
        guard let address = address, let bytes = Interface.bytes(of: address, family: family) else { return false }
        switch family {
        case .ipv4:
            return bytes[0] == 169 && bytes[1] == 254
        case .ipv6:
            return bytes[0] == 0xFE && (bytes[1] & 0xC0) == 0x80
        default:
            return false
        }
    }

    /**
     * The address, followed by the interface name if you need both to connect to it.
     *
     * For an IPv6 link-local address this is the ``address``, a percent sign and the ``name``, for example `fe80::1%en0`. The
     * part after the percent sign is called the zone. For any other address, IPv4 link-local addresses included, this is the
     * same as ``address``.
     *
     * Use this to show an address to a user, or to pass it to a function that accepts a zone, such as `getaddrinfo`. Use
     * ``address`` if you need the address alone.
     *
     * This is nil if ``address`` is nil. If the address already contains a zone, it is returned as it is, even if the zone is
     * not the ``name``. That only happens for an interface that you create yourself with such an address.
     */
    open var scopedAddress: String? {
        // On Darwin, inet_pton accepts a zone, so an address that already has one can be link-local here.
        // The search is for a Character and not for a String. That is the function of the standard library. The one
        // for a String is from Foundation. With Swift 6.4, it made a small statically linked executable for Linux about
        // 62 MB larger.
        guard let address = address, family == .ipv6, isLinkLocal, !address.contains("%" as Character) else { return self.address }
        return "\(address)%\(name)"
    }

    /**
     * A value that is the same for every instance with the same name, family and address.
     *
     * It is computed from ``name``, ``family`` and ``address``. In contrast to ``id``, it is equal in two results of
     * ``allInterfaces()`` as long as these three are equal. Use it to compare two results, or to keep the identity of a row
     * when you refresh a list:
     *
     * ```swift
     * let before = Set(old.map { $0.stableID })
     * let added = new.filter { !before.contains($0.stableID) }
     * ```
     *
     * Treat the value as opaque: only compare it, do not take it apart. The format can change in a new version, so do not
     * store it.
     *
     * - Important: The value contains the address. Be as careful with it as with the address itself, for example when you
     *   write it to a log.
     * - Note: The value is not unique in all cases. On Linux, an interface can have the same address several times with a
     *   different ``netmask`` or ``destinationAddress``, and all of them have the same value. It also changes if the ``name``
     *   changes, which on Linux includes the label of an address. See <doc:PlatformDifferences>.
     */
    open var stableID: String {
        return "\(name)/\(family.toString())" + (address.map { "/\($0)" } ?? "")
    }

    /**
     * Whether the system has allocated the resources that it needs to operate the interface.
     *
     * This is the `IFF_RUNNING` flag, which the system headers describe as "resources allocated". It is separate from
     * ``isUp``: an interface can be up without running. Check both to leave out interfaces that you cannot use.
     *
     * - Important: This does not tell you that the network can be reached. On macOS it is also true for interfaces that
     *   `ifconfig` lists as `status: inactive`. On Linux the flag follows the operational state of the interface. It is
     *   false, for example, for a virtual cable (`veth`) of which the other end is down.
     */
    open var isRunning: Bool { return running }
    
    /**
     * Whether the interface is enabled.
     *
     * This is the `IFF_UP` flag. It is a setting that an administrator can change, for example with `ifconfig en0 down`. The
     * system does not send anything through an interface that is down, but the interface can still have addresses and be part
     * of the result of ``allInterfaces()``.
     *
     * An interface that is up is not necessarily connected to anything, see ``isRunning``. A common filter to leave out
     * interfaces that you cannot use is:
     *
     * ```swift
     * let candidates = Interface.allInterfaces().filter { interface in
     *     interface.isUp && interface.isRunning && !interface.isLoopback
     * }
     * ```
     */
    open var isUp: Bool { return up }
    
    /**
     * Whether this is a loopback interface, which the system uses to talk to itself.
     *
     * This is the `IFF_LOOPBACK` flag. The loopback interface has addresses like `127.0.0.1` and `::1`. It is called `lo0` on
     * Apple platforms and `lo` on Linux, so check this property instead of the ``name``.
     *
     * Other devices cannot connect to these addresses. Leave them out if you look for an address of this device in the
     * network.
     */
    open var isLoopback: Bool { return loopback }
    
    /**
     * Whether this is a point-to-point interface, like a tunnel, instead of one for a network with many devices.
     *
     * This is the `IFF_POINTOPOINT` flag. It is set, for example, for the `utun` interfaces of macOS, which are tunnels.
     *
     * If this is true, ``destinationAddress`` can contain the address of the other end. Each address of the interface has its
     * own, and on Linux they can be different, so do not keep only one per interface.
     *
     * This is always false for an interface that you create yourself, unless you override it in a subclass.
     */
    open var isPointToPoint: Bool { return pointToPoint }

    /**
     * Whether the interface can send one packet to a group of receivers.
     *
     * This is the `IFF_MULTICAST` flag. It describes the interface, so it is the same for all of its addresses, like ``isUp``
     * and ``isRunning``.
     */
    open var supportsMulticast: Bool { return multicastSupported }

    /**
     * The name that the system uses for the interface, for example `en0` on Apple platforms or `eth0` on Linux.
     *
     * This is a technical name, not one to recognize a network by. Do not derive the kind of an
     * interface from it. Use properties like ``isLoopback`` and ``isPointToPoint`` instead.
     *
     * Several instances have the same name if the interface has several addresses. On Linux, an IPv4 address can have a label,
     * such as `eth0:1`. The name is that label then, so use ``index`` to find the addresses that belong together. That works
     * for a label of this form, see <doc:PlatformDifferences>.
     *
     * The value comes from the field `ifa_name` of `getifaddrs`.
     */
    public let name : String
    
    /**
     * Whether ``address`` is an IPv4 or an IPv6 address.
     *
     * It can also be ``Family/other`` for an interface that you create yourself. In the result of ``allInterfaces()``,
     * ``netmask`` is of the same family.
     *
     * An interface that has both kinds of addresses is returned as several instances, so filter by this property to get only
     * one kind:
     *
     * ```swift
     * let ipv4 = Interface.allInterfaces().filter { $0.family == .ipv4 }
     * ```
     *
     * The value comes from the field `sa_family` of the address in `getifaddrs`.
     */
    public let family : Family
    
    /**
     * The IP address as text, for example `192.0.2.10` or `2001:db8::1`.
     *
     * An IPv6 address is in the short notation that the system function `inet_ntop` creates.
     *
     * In the result of ``allInterfaces()``, the address never contains a zone: it is `fe80::1` and not `fe80::1%en0`. Use
     * ``scopedAddress`` to get the address with a zone if it needs one.
     *
     * ``allInterfaces()`` skips entries without an address, so this is only nil there if the system cannot convert the address
     * to text. It can also be nil for an interface that you create yourself.
     *
     * The value comes from the field `ifa_addr` of `getifaddrs`. Use ``addressBytes`` to calculate with the address.
     *
     * - Note: An IP address can be personal data. Think about whether you need it before you write it to a log or send it
     *   somewhere.
     */
    public let address : String?
    
    /**
     * The netmask in the notation of an address, for example `255.255.255.0` or `ffff:ffff:ffff:ffff::`.
     *
     * The bits that are one in the netmask are the part of ``address`` that identifies the network. They normally are the
     * first bits, and ``prefixLength`` is their number then.
     *
     * This is nil if the system reports no netmask for the address or if it cannot be converted to text, and for an
     * interface that you create without one.
     *
     * The value comes from the field `ifa_netmask` of `getifaddrs`.
     */
    public let netmask : String?
    
    /**
     * The broadcast address of an IPv4 network, for example `192.0.2.255`.
     *
     * A packet to this address is meant for all devices of the network. In the result of ``allInterfaces()``, this is nil
     * in these cases:
     *
     * - The interface does not support broadcast, for example because it is a loopback interface.
     * - The address is an IPv6 address. IPv6 has no broadcast.
     * - The system does not report a broadcast address, or it cannot be converted to text.
     *
     * For an interface that you create yourself, this is the value that you passed, whatever the other properties are.
     *
     * The value comes from the field `ifa_broadaddr` of `getifaddrs`, if the flag `IFF_BROADCAST` is set.
     *
     * - Note: On Linux, this is not always a broadcast address. An IPv4 address of an interface that supports broadcast can
     *   be configured without one. The value is equal to ``address`` then. If the address has a peer instead, as in
     *   `ip addr add 192.0.2.10 peer 192.0.2.20 dev eth0`, the value is the address of the peer. If you need a broadcast
     *   address that you can rely on, compute it from ``address`` and ``netmask``. A network with a ``prefixLength`` of 31
     *   or 32 has none.
     */
    public let broadcastAddress : String?

    /**
     * The address of the other end of a point-to-point interface, for example `198.51.100.2`.
     *
     * This is nil if ``isPointToPoint`` is false, and if the system does not report an address for the other end or it cannot
     * be converted to text. It is also nil for an interface that you create yourself, unless you override it in a subclass.
     *
     * It can be equal to ``address``. On Linux, for example, this is the case for an IPv4 address that was added to a tunnel
     * without an address for the other end. For an IPv6 address, the value is nil in that case. So there is only a separate
     * address for the other end if this is neither nil nor equal to ``address``.
     *
     * The value comes from the field `ifa_dstaddr` of `getifaddrs`. Like ``address``, it has no zone.
     */
    open var destinationAddress : String? { return destinationAddressValue }

    /**
     * The number that the system uses for the interface.
     *
     * All addresses of an interface have the same index, unless it is nil for some of them. So you can use it to find the
     * ones that belong together. Leave out the instances without an index, because they can be of different interfaces:
     *
     * ```swift
     * let interfaces = Interface.allInterfaces().filter { $0.index != nil }
     * let addressesByIndex = Dictionary(grouping: interfaces, by: \.index)
     * ```
     *
     * You also need it for system APIs that take an interface as a number, for example as `sin6_scope_id` of a
     * `sockaddr_in6`.
     *
     * This is nil if the list of the system has no number for the ``name`` and the system finds no interface with this
     * name either. That can happen on Linux: for an address with a label, and for an interface without a link-level
     * address, like a tunnel, that was removed while the list was created. It is also nil for an interface that you
     * create yourself, unless you override it in a subclass.
     *
     * On Linux, an address with an unusual label can also have the index of another interface, see
     * <doc:PlatformDifferences>.
     *
     * The value comes from the link-level address that `getifaddrs` lists for the interface, so it is from the same
     * moment as the address. If the list has none for this ``name``, the value comes from `if_nametoindex`, called at the
     * time that this instance was created.
     */
    open var index : UInt32? { return indexValue }

    // The values of the properties like `isRunning`, which a subclass can override.
    fileprivate let running : Bool
    fileprivate let up : Bool
    fileprivate let loopback : Bool
    fileprivate let multicastSupported : Bool

    // Only the initializer with all properties sets these three. They are variables with a default value so that it can
    // be a convenience initializer. A client cannot set them: the properties for them have no setter.
    fileprivate var pointToPoint : Bool = false
    fileprivate var destinationAddressValue : String? = nil
    fileprivate var indexValue : UInt32? = nil

    /**
     * The interface name, the same as ``name``.
     *
     * You get this text if you print a single interface or use it in a string. It does not contain the address, so you
     * cannot use it to tell several addresses of an interface apart.
     *
     * - Important: If you print an array, an Optional or another value that contains interfaces, Swift uses
     *   ``debugDescription`` for them. That text contains the address.
     */
    open var description: String { return name }
    
    /**
     * A text for debugging with the name, family, address and state of the interface.
     *
     * For example: `Interface name:en0 family:ipv4 ip:192.0.2.10 (up) (running)`. The address is left out if it is nil.
     *
     * Do not take the text apart, the format can change in a new version. Use the properties instead.
     *
     * - Important: The text contains the address, so be careful when you write it to a log.
     */
    open var debugDescription: String {
        var s = "Interface name:\(name) family:\(family)"
        if let ip = address {
            s += " ip:\(ip)"
        }
        s += isUp ? " (up)" : " (down)"
        s += isRunning ? " (running)" : " (not running)"
        return s
    }
}

// `id` is declared in the class itself.
extension Interface: Identifiable {}
