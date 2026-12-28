import SwiftUI

final class StatsService: ObservableObject {
    static let shared = StatsService()
    @Published private(set) var cpu: [Double] = []
    @Published private(set) var memory: [Double] = []
    @Published private(set) var down: [Double] = []
    @Published private(set) var up: [Double] = []
    @Published private(set) var usedMemory = 0.0
    @Published private(set) var diskFree = 0.0
    @Published private(set) var diskTotal = 1.0
    let totalMemory = Double(ProcessInfo.processInfo.physicalMemory)
    private var timer: Timer?
    private var viewers = 0
    private var lastTicks: (busy: Double, total: Double)?
    private var lastNet: (inB: Double, outB: Double, at: Date)?

    /// Samples only while the System tab is on screen.
    func appear() {
        viewers += 1
        guard timer == nil else { return }
        lastTicks = nil
        lastNet = nil
        sample()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.sample() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func disappear() {
        viewers = max(0, viewers - 1)
        if viewers == 0 {
            timer?.invalidate()
            timer = nil
        }
    }

    private func push(_ list: inout [Double], _ v: Double) {
        list.append(v)
        if list.count > 60 { list.removeFirst() }
    }

    func sample() {
        var load = host_cpu_load_info(),
            n = mach_msg_type_number_t(
                MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n)
            }
        }
        if ok == KERN_SUCCESS {
            let t = load.cpu_ticks
            let busy = Double(t.0) + Double(t.1) + Double(t.3), total = busy + Double(t.2)
            if let last = lastTicks, total > last.total {
                push(&cpu, min(1, max(0, (busy - last.busy) / (total - last.total))))
            }
            lastTicks = (busy, total)
        }

        var vm = vm_statistics64(),
            m = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let vmOK = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(m)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &m)
            }
        }
        if vmOK == KERN_SUCCESS {
            // Same sum Activity Monitor uses: app memory + wired + compressed.
            let pages =
                Double(vm.internal_page_count) - Double(vm.purgeable_count) + Double(vm.wire_count)
                + Double(vm.compressor_page_count)
            usedMemory = pages * Double(vm_kernel_page_size)
            push(&memory, usedMemory / totalMemory)
        }

        let net = Self.networkBytes(), now = Date()
        if let last = lastNet {
            let dt = max(0.1, now.timeIntervalSince(last.at))
            push(&down, max(0, net.0 - last.inB) / dt)
            push(&up, max(0, net.1 - last.outB) / dt)
        }
        lastNet = (net.0, net.1, now)

        if let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey,
        ]) {
            diskFree = Double(v.volumeAvailableCapacityForImportantUsage ?? 0)
            diskTotal = Double(v.volumeTotalCapacity ?? 1)
        }
    }

    /// 64-bit counters for physical interfaces (en0, en1, ...).
    private static func networkBytes() -> (Double, Double) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0], len = 0
        guard sysctl(&mib, 6, nil, &len, nil, 0) == 0, len > 0 else { return (0, 0) }
        var buf = [UInt8](repeating: 0, count: len)
        guard sysctl(&mib, 6, &buf, &len, nil, 0) == 0 else { return (0, 0) }
        var i = 0.0, o = 0.0
        buf.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= len {
                let h = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard h.ifm_msglen > 0 else { break }
                if Int32(h.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= len {
                    let h2 = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(h2.ifm_index), &name) != nil,
                        String(cString: name).hasPrefix("en")
                    {
                        i += Double(h2.ifm_data.ifi_ibytes)
                        o += Double(h2.ifm_data.ifi_obytes)
                    }
                }
                offset += Int(h.ifm_msglen)
            }
        }
        return (i, o)
    }
}
