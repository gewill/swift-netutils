import Foundation
@testable import NetUtils
#if os(Linux)
    import Glibc
#else
    import Darwin
#endif

/// Builds a linked list shaped like the one `getifaddrs` returns, so that the parsing can be tested with
/// entries that the machine running the tests does not have. Addresses come from the documentation ranges
/// of RFC 5737 and RFC 3849.
final class IfaddrsFixture {
    private var entries: [UnsafeMutablePointer<ifaddrs>] = []
    private var names: [UnsafeMutablePointer<CChar>] = []
    private var buffers: [UnsafeMutableRawPointer] = []

    deinit {
        entries.forEach { $0.deallocate() }
        names.forEach { free($0) }
        buffers.forEach { $0.deallocate() }
    }

    /// The first entry, as `getifaddrs` hands it out.
    var list: UnsafeMutablePointer<ifaddrs>? { return entries.first }

    func add(_ name: String, flags: [Flags] = [IFF_UP, IFF_RUNNING], address: UnsafeMutablePointer<sockaddr>?,
             netmask: UnsafeMutablePointer<sockaddr>? = nil, destination: UnsafeMutablePointer<sockaddr>? = nil) {
        let entry = UnsafeMutablePointer<ifaddrs>.allocate(capacity: 1)
        entry.initialize(to: ifaddrs())
        let cName = strdup(name)!
        names.append(cName)
        entry.pointee.ifa_name = cName
        entry.pointee.ifa_flags = flags.reduce(0) { $0 | UInt32($1) }
        entry.pointee.ifa_addr = address
        entry.pointee.ifa_netmask = netmask
        #if os(Linux)
            entry.pointee.ifa_ifu.ifu_dstaddr = destination
        #else
            entry.pointee.ifa_dstaddr = destination
        #endif
        entries.last?.pointee.ifa_next = entry
        entries.append(entry)
    }

    func ipv4(_ text: String) -> UnsafeMutablePointer<sockaddr> {
        let address = zeroedBuffer(byteCount: MemoryLayout<sockaddr_in>.size).bindMemory(to: sockaddr_in.self, capacity: 1)
        #if !os(Linux)
            address.pointee.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        address.pointee.sin_family = sa_family_t(AF_INET)
        precondition(inet_pton(AF_INET, text, &address.pointee.sin_addr) == 1)
        return UnsafeMutableRawPointer(address).assumingMemoryBound(to: sockaddr.self)
    }

    func ipv6(_ text: String, scopeID: UInt32 = 0) -> UnsafeMutablePointer<sockaddr> {
        let address = zeroedBuffer(byteCount: MemoryLayout<sockaddr_in6>.size).bindMemory(to: sockaddr_in6.self, capacity: 1)
        #if !os(Linux)
            address.pointee.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        #endif
        address.pointee.sin6_family = sa_family_t(AF_INET6)
        address.pointee.sin6_scope_id = scopeID
        precondition(inet_pton(AF_INET6, text, &address.pointee.sin6_addr) == 1)
        return UnsafeMutableRawPointer(address).assumingMemoryBound(to: sockaddr.self)
    }

    /// An address of a family that `Interface` does not report, like the link-level entry every interface has.
    func unsupportedFamily() -> UnsafeMutablePointer<sockaddr> {
        let address = zeroedBuffer(byteCount: MemoryLayout<sockaddr_storage>.size).bindMemory(to: sockaddr.self, capacity: 1)
        #if os(Linux)
            address.pointee.sa_family = sa_family_t(AF_PACKET)
        #else
            address.pointee.sa_len = UInt8(MemoryLayout<sockaddr_dl>.size)
            address.pointee.sa_family = sa_family_t(AF_LINK)
        #endif
        return address
    }

    /// The link-level entry of an interface, which contains the number of that interface.
    func link(index: UInt32) -> UnsafeMutablePointer<sockaddr> {
        #if os(Linux)
            // Swift does not import `sockaddr_ll`. It starts with `sll_family` and `sll_protocol` of two bytes each, and
            // `int sll_ifindex` follows them.
            let address = unsupportedFamily()
            UnsafeMutableRawPointer(address).storeBytes(of: Int32(index), toByteOffset: 4, as: Int32.self)
            return address
        #else
            let address = zeroedBuffer(byteCount: MemoryLayout<sockaddr_dl>.size).bindMemory(to: sockaddr_dl.self, capacity: 1)
            address.pointee.sdl_len = UInt8(MemoryLayout<sockaddr_dl>.size)
            address.pointee.sdl_family = sa_family_t(AF_LINK)
            address.pointee.sdl_index = UInt16(index)
            return UnsafeMutableRawPointer(address).assumingMemoryBound(to: sockaddr.self)
        #endif
    }

    #if !os(Linux)
    /// An IPv4 netmask the way Darwin stores it: the kernel cuts `sa_len` off after the last non-zero byte, and
    /// `getifaddrs` copies it into a slot rounded up to four bytes, directly followed by the next address.
    func darwinIPv4Netmask(_ text: String) -> UnsafeMutablePointer<sockaddr> {
        let netmask = ipv4(text)
        let bytes = UnsafeMutableRawPointer(netmask).assumingMemoryBound(to: UInt8.self)
        let length = (0..<MemoryLayout<sockaddr_in>.size).last { bytes[$0] != 0 }.map { $0 + 1 } ?? 0
        precondition(length > 4, "the kernel reports an all-zero netmask differently")
        netmask.pointee.sa_len = UInt8(length)
        // What follows the slot belongs to the next address. Here these bytes are in `sin_zero`, which `getnameinfo` does not
        // read. So the text of the netmask is correct even if the library ignores the shortened length, and a test has to
        // check that length on its own.
        for index in ((length + 3) / 4 * 4)..<MemoryLayout<sockaddr_in>.size {
            bytes[index] = 0xAA
        }
        return netmask
    }
    #endif

    private func zeroedBuffer(byteCount: Int) -> UnsafeMutableRawPointer {
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: byteCount, alignment: MemoryLayout<sockaddr_storage>.alignment)
        buffer.initializeMemory(as: UInt8.self, repeating: 0, count: byteCount)
        buffers.append(buffer)
        return buffer
    }
}
