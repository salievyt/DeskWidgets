import Foundation
import Darwin
import IOKit.ps

/// Collects system metrics exposed to widgets through `desk.system()`.
final class SystemMonitor {
    static let shared = SystemMonitor()

    private var prevTicks: [UInt32]?
    private var lastCPU: Double = 0
    private var lastCPUTime: Date = .distantPast

    func snapshot() -> [String: Any] {
        var result: [String: Any] = [
            "cpu": cpuUsage(),
            "memory": memory(),
            "disk": disk(),
            "uptime": ProcessInfo.processInfo.systemUptime,
            "host": Host.current().localizedName ?? "Mac",
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "cores": ProcessInfo.processInfo.activeProcessorCount,
        ]
        result["battery"] = battery() ?? NSNull()
        return result
    }

    private func cpuUsage() -> Double {
        // Cache for a second so several widgets don't steal each other's deltas.
        if Date().timeIntervalSince(lastCPUTime) < 1 { return lastCPU }
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return lastCPU }
        let t = info.cpu_ticks
        let ticks = [t.0, t.1, t.2, t.3] // user, system, idle, nice
        defer { prevTicks = ticks; lastCPUTime = Date() }
        guard let prev = prevTicks else {
            let total = Double(ticks.reduce(0, +))
            lastCPU = total > 0 ? (1 - Double(ticks[2]) / total) * 100 : 0
            return lastCPU
        }
        let d = zip(ticks, prev).map { Double($0 &- $1) }
        let total = d.reduce(0, +)
        if total > 0 { lastCPU = (1 - d[2] / total) * 100 }
        return lastCPU
    }

    private func memory() -> [String: Any] {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        let total = Double(ProcessInfo.processInfo.physicalMemory)
        guard r == KERN_SUCCESS else { return ["used": 0, "total": total, "percent": 0] }
        let page = Double(getpagesize())
        let app = Double(vm.internal_page_count) - Double(vm.purgeable_count)
        let used = (app + Double(vm.wire_count) + Double(vm.compressor_page_count)) * page
        return ["used": used, "total": total, "percent": total > 0 ? used / total * 100 : 0]
    }

    private func disk() -> [String: Any] {
        let url = URL(fileURLWithPath: "/")
        let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        let total = Double(v?.volumeTotalCapacity ?? 0)
        let free = Double(v?.volumeAvailableCapacityForImportantUsage ?? 0)
        let used = max(0, total - free)
        return ["used": used, "total": total, "free": free, "percent": total > 0 ? used / total * 100 : 0]
    }

    private func battery() -> [String: Any]? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Double ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Double ?? 100
            return [
                "percent": max > 0 ? cur / max * 100 : 0,
                "charging": d[kIOPSIsChargingKey] as? Bool ?? false,
                "pluggedIn": (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue,
            ]
        }
        return nil
    }
}
