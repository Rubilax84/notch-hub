/// What the user wants of a Mac that nobody touches.
public enum AwakeChoice: String, CaseIterable, Sendable {
    /// It sleeps when macOS sees fit.
    case off
    case whileWorking
    case always
}
