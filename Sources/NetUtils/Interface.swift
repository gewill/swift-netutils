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
 * Typical use of this class is to first call `Interface.allInterfaces()` and then use the properties of the interface(s) that you need.
 *
 * - See: `/usr/include/ifaddrs.h`
 */
open class Interface : CustomStringConvertible, CustomDebugStringConvertible {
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
     * Initialize a new Interface with the given properties.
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
     * Creates an Interface from one `getifaddrs` entry. Fails for an entry that `allInterfaces()` does not report:
     * one without a name or an address, or with an address of a family other than IPv4 or IPv6.
     */
    convenience init?(data:ifaddrs) {
        guard let name = data.ifa_name, let family = Interface.extractFamily(data.ifa_addr) else { return nil }
        let flags = Flags(data.ifa_flags)
        let broadcastValid : Bool = ((flags & IFF_BROADCAST) == IFF_BROADCAST)
        self.init(name: String(cString: name),
            family: family,
            address: Interface.extractAddress(data.ifa_addr),
            netmask: Interface.extractAddress(data.ifa_netmask),
            running: ((flags & IFF_RUNNING) == IFF_RUNNING),
            up: ((flags & IFF_UP) == IFF_UP),
            loopback: ((flags & IFF_LOOPBACK) == IFF_LOOPBACK),
            multicastSupported: ((flags & IFF_MULTICAST) == IFF_MULTICAST),
            broadcastAddress: broadcastValid ? Interface.extractAddress(broadcastOrDestinationAddress(data)) : nil)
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
        let result = inet_pton(af, addr, &bytes)
        return ( result == 1 ) ? bytes : nil
    }
    
    /// `IFF_RUNNING` flag of `ifaddrs->ifa_flags`.
    open var isRunning: Bool { return running }
    
    /// `IFF_UP` flag of `ifaddrs->ifa_flags`.
    open var isUp: Bool { return up }
    
    /// `IFF_LOOPBACK` flag of `ifaddrs->ifa_flags`.
    open var isLoopback: Bool { return loopback }
    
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
    
    /// Extracted from `ifaddrs->ifa_broadaddr` if the `IFF_BROADCAST` flag is set. Not applicable for IPv6.
    public let broadcastAddress : String?
    
    fileprivate let running : Bool
    fileprivate let up : Bool
    fileprivate let loopback : Bool
    fileprivate let multicastSupported : Bool
    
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
