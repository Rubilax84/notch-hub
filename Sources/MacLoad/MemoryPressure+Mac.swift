import LoadCore

extension MemoryPressure {
    static func ofThisMac() -> MemoryPressure { MemoryPressure(level: Sysctl.number("kern.memorystatus_vm_pressure_level")) }

    /// The levels are those of the notice macOS sends: 1 is normal, 2 a warning, 4 critical.
    init(level: Int?) {
        self = switch level ?? 1 {
        case ..<2: .normal
        case ..<4: .short
        default: .critical
        }
    }
}
