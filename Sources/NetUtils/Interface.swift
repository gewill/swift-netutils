//  Copyright (c) 2015 Stefan van den Oord. All rights reserved.

import Foundation
#if os(Linux)
    import Glibc
    typealias Flags = Int
    /// glibc keeps `ifa_broadaddr` and `ifa_dstaddr` in the union `ifa_ifu`; both members are the same pointer.
    func broadcastOrDestinationAddress(_ data: ifaddrs) -> UnsafeMutablePointer<sockaddr>? { return data.ifa_ifu.ifu_dstaddr }
    func socketLength4(_ addr: UnsafePointer<sockaddr>) -> UInt32 { return UInt32(MemoryLayout<sockaddr>.size) }
#else
    import Darwin
    typealias Flags = Int32
    /// `ifa_broadaddr` is a macro for `ifa_dstaddr`.
    func broadcastOrDestinationAddress(_ data: ifaddrs) -> UnsafeMutablePointer<sockaddr>? { return data.ifa_dstaddr }
    func socketLength4(_ addr: UnsafePointer<sockaddr>) -> UInt32 { return socklen_t(addr.pointee.sa_len) }
#endif

/**
 * This class represents a network interface in your system. For example, `en0` with a certain IP address.
 * It is a wrapper around the `getifaddrs` system call.
 *
 * Typical use of this class is to first call ``allInterfaces()`` and then use the properties of the interface(s) that you need.
 */
open class Interface : CustomStringConvertible, CustomDebugStringConvertible {
    /// New for every instance, so it differs between two calls of ``allInterfaces()``. Use ``stableID`` to recognize
    /// the same address of the same interface.
    public var id = UUID()

    /// The network interface family (IPv4 or IPv6).
    public enum Family : Int {
        /// IPv4.
        case ipv4
        
        /// IPv6.
        case ipv6
        
        /// Used in case of errors.
        case other
        
        /// String representation of the address family.
        public func toString() -> String {
            switch (self) {
                case .ipv4: return "IPv4"
                case .ipv6: return "IPv6"
                default: return "other"
            }
        }
    }
    
    /**
     * Returns all network interfaces in your system. If you have an interface name (e.g. `en0`) that has
     * multiple IP addresses (e.g. one IPv4 address and a few IPv6 addresses), then they will be returned
     * as separate instances of Interface.
     * - Returns: An array containing all network interfaces in your system.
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
        var ifaddrPtr = list
        while let entry = ifaddrPtr {
            if let interface = Interface(data: entry.pointee) {
                interfaces.append(interface)
            }
            ifaddrPtr = entry.pointee.ifa_next
        }
        return interfaces
    }

    /**
     * Returns a new Interface instance that does not represent a real network interface, but can be used for (unit) testing.
     * - Returns: An instance of Interface that does *not* represent a real network interface.
     */
    public static func createTestDummy(_ name:String, family:Family, address:String, multicastSupported:Bool, broadcastAddress:String?) -> Interface
    {
        return Interface(name: name, family: family, address: address, netmask: nil, running: true, up: true, loopback: false, multicastSupported: multicastSupported, broadcastAddress: broadcastAddress)
    }
    
    /**
     * Initialize a new Interface with the given properties. It is not point-to-point and has no `index`.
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
        self.pointToPoint = false
        self.destinationAddress = nil
        self.index = nil
    }

    /**
     * Creates an interface with all properties.
     *
     * This is not public, because a second public initializer makes an existing `let make = Interface.init` ambiguous.
     */
    init(name:String, family:Family, address:String?, netmask:String?, running:Bool, up:Bool, loopback:Bool, multicastSupported:Bool, broadcastAddress:String?, pointToPoint:Bool, destinationAddress:String?, index:UInt32?) {
        self.name = name
        self.family = family
        self.address = address
        self.netmask = netmask
        self.running = running
        self.up = up
        self.loopback = loopback
        self.multicastSupported = multicastSupported
        self.broadcastAddress = broadcastAddress
        self.pointToPoint = pointToPoint
        self.destinationAddress = destinationAddress
        self.index = index
    }

    /**
     * Creates an Interface from one `getifaddrs` entry. Fails for an entry that `allInterfaces()` does not report:
     * one without a name or an address, or with an address of a family other than IPv4 or IPv6.
     */
    convenience init?(data:ifaddrs) {
        guard let name = data.ifa_name, let family = Interface.extractFamily(data.ifa_addr) else { return nil }
        let flags = Flags(data.ifa_flags)
        // IPv6 has no broadcast. On Linux, an IPv6 entry with a peer has the peer's address in the same field.
        let broadcastValid : Bool = family == .ipv4 && ((flags & IFF_BROADCAST) == IFF_BROADCAST)
        let pointToPoint : Bool = ((flags & IFF_POINTOPOINT) == IFF_POINTOPOINT)
        let index = if_nametoindex(name)
        self.init(name: String(cString: name),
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

    static func extractAddress_ipv4(_ address:UnsafeMutablePointer<sockaddr>) -> String? {
        var hostname = [CChar](repeating: 0, count: Int(2049))
        guard getnameinfo(address, socklen_t(socketLength4(address)), &hostname,
                          socklen_t(hostname.count), nil, socklen_t(0), NI_NUMERICHOST) == 0 else { return nil }
        return hostname.withUnsafeBufferPointer { $0.baseAddress.map { String(cString: $0) } }
    }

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
     * Creates the network format representation of the interface's IP address. Wraps `inet_pton`.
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
     * The number of leading one bits in `netmask`, for example 24 for `255.255.255.0` and 64 for
     * `ffff:ffff:ffff:ffff::`.
     *
     * This is nil if there is no `netmask`, if it is not valid for the `family`, and if it is not a run of ones
     * followed by only zeros.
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
     * Whether `address` is only valid on the link that the interface is connected to: an IPv4 address in
     * `169.254.0.0/16` or an IPv6 address in `fe80::/10`.
     *
     * To connect to an IPv6 link-local address you also need to know the interface, see ``scopedAddress``.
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
     * The address in a form that identifies the interface as well: an IPv6 link-local address is followed by a
     * zone, for example `fe80::1%en0`. Any other address is returned the same as `address`.
     */
    open var scopedAddress: String? {
        // On Darwin, inet_pton accepts a zone, so an address that already has one can be link-local here.
        guard let address = address, family == .ipv6, isLinkLocal, !address.contains("%") else { return self.address }
        return "\(address)%\(name)"
    }

    /**
     * Identifies this combination of interface name, address family and address. In contrast to ``id``, which is new
     * for every instance, it is the same each time that ``allInterfaces()`` returns the same address of the same
     * interface. Use it to compare two results, or to keep the identity of a list row when you refresh the list.
     *
     * Treat the value as opaque: only compare it, do not take it apart. It contains the address, so be as careful
     * with it as with the address itself, for example when you write it to a log.
     */
    open var stableID: String {
        return "\(name)/\(family.toString())" + (address.map { "/\($0)" } ?? "")
    }

    /// `IFF_RUNNING` flag of `ifaddrs->ifa_flags`.
    open var isRunning: Bool { return running }
    
    /// `IFF_UP` flag of `ifaddrs->ifa_flags`.
    open var isUp: Bool { return up }
    
    /// `IFF_LOOPBACK` flag of `ifaddrs->ifa_flags`.
    open var isLoopback: Bool { return loopback }
    
    /// `IFF_POINTOPOINT` flag of `ifaddrs->ifa_flags`. This is set for most VPN interfaces, for example.
    open var isPointToPoint: Bool { return pointToPoint }

    /// `IFF_MULTICAST` flag of `ifaddrs->ifa_flags`.
    open var supportsMulticast: Bool { return multicastSupported }

    /// Field `ifaddrs->ifa_name`.
    public let name : String
    
    /// Field `ifaddrs->ifa_addr->sa_family`.
    public let family : Family
    
    /// Extracted from `ifaddrs->ifa_addr`, supports both IPv4 and IPv6.
    public let address : String?
    
    /// Extracted from `ifaddrs->ifa_netmask`, supports both IPv4 and IPv6.
    public let netmask : String?
    
    /// Extracted from `ifaddrs->ifa_broadaddr` if the `IFF_BROADCAST` flag is set. Always nil for IPv6, which has
    /// no broadcast. On Linux, this is equal to `address` if the interface has the flag but no broadcast address.
    public let broadcastAddress : String?

    /// The address of the other end of a point-to-point interface, extracted from `ifaddrs->ifa_dstaddr`. This is
    /// nil if `isPointToPoint` is false, and if the system does not report an address for the other end. It can be
    /// equal to `address`, because some tunnels are set up without a separate address for the other end.
    public let destinationAddress : String?

    /// The number that the system uses for the interface, as returned by `if_nametoindex` at the time that this
    /// instance was created. All addresses of an interface have the same index. This is nil if the system
    /// finds no interface with this name, and if you created the instance with the public initializer.
    public let index : UInt32?
    
    fileprivate let running : Bool
    fileprivate let up : Bool
    fileprivate let loopback : Bool
    fileprivate let multicastSupported : Bool
    fileprivate let pointToPoint : Bool
    
    /// Returns the interface name.
    open var description: String { return name }
    
    /// Returns a string containing a few properties of the Interface.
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

extension Interface: Identifiable {}
