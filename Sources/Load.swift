import AppKit
import IOKit

/// How busy the Mac is, in percent. `pressure` is macOS's own word for memory: 0 fine, 1 warning, 2 critical.
struct Load: Equatable {
    var cpu = 0.0, gpu = 0.0, memory = 0.0, pressure = 0

    /// The average of a few reads, so the colour does not flicker. Pressure is the newest one.
    static func average(_ reads: [Load]) -> Load {
        guard let last = reads.last else { return Load() }
        let n = Double(reads.count)
        return Load(cpu: reads.map(\.cpu).reduce(0, +) / n, gpu: reads.map(\.gpu).reduce(0, +) / n,
                    memory: reads.map(\.memory).reduce(0, +) / n, pressure: last.pressure)
    }
    /// Is the difference big enough to see?
    func differs(from other: Load) -> Bool {
        pressure != other.pressure || abs(cpu - other.cpu) >= 1 || abs(gpu - other.gpu) >= 1 || abs(memory - other.memory) >= 1
    }
}

/// Reads the load from macOS itself, without any permission.
final class Meter {
    private var ticks: [UInt32] = [], at = 0.0, reads: [Load] = []

    /// The load over the last three reads; nil on the first read, and after a long gap, since
    /// the processor's share needs two reads close together.
    func read() -> Load? {
        let now = ProcessInfo.processInfo.systemUptime, new = Meter.cpuTicks(), old = ticks
        let gap = now - at
        ticks = new
        at = now
        guard !old.isEmpty, gap < 10 else { reads = []; return nil }
        let spent = zip(new, old).map { Double($0 &- $1) }, total = spent.reduce(0, +)   // user, system, idle, nice
        guard total > 0 else { return nil }
        let level = Meter.system("kern.memorystatus_vm_pressure_level")
        reads = reads.suffix(2) + [Load(cpu: 100 * (total - spent[2]) / total, gpu: Meter.gpu(),
                                        memory: Double(100 - Meter.system("kern.memorystatus_level")),
                                        pressure: level >= 4 ? 2 : level == 2 ? 1 : 0)]
        return Load.average(reads)
    }

    private static func cpuTicks() -> [UInt32] {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        let t = info.cpu_ticks
        return result == KERN_SUCCESS ? [t.0, t.1, t.2, t.3] : []
    }
    private static let host = mach_host_self()

    private static func gpu() -> Double {
        var list: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &list) == KERN_SUCCESS else { return 0 }
        defer { IOObjectRelease(list) }
        while case let service = IOIteratorNext(list), service != 0 {
            defer { IOObjectRelease(service) }
            let facts = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any]
            if let used = facts?["Device Utilization %"] as? Int { return Double(used) }
        }
        return 0
    }

    private static func system(_ name: String) -> Int32 {
        var value: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : 0
    }
}

/// Agent Terrarium's widget colours and limits (`largeStyle` in its web/js/widgets/mac.js).
enum Tone {
    static let green = color(0x6cc070), amber = color(0xf0b44c), red = color(0xe8736c)
    static let blue = color(0x6fb6e8), purple = color(0xa58ae6)

    static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
    static func cpu(_ v: Double) -> CGColor { v >= 85 ? red : v >= 70 ? amber : green }
    static func gpu(_ v: Double) -> CGColor { v >= 90 ? red : v >= 75 ? amber : purple }
    static func memory(_ pressure: Int) -> CGColor { pressure >= 2 ? red : pressure == 1 ? amber : blue }
}
