/// Whoever looks for a new version of the app, asks the user, and puts it in place.
@MainActor
public protocol Updater: AnyObject {
    var looksByItself: Bool { get set }
    /// Once. `tell` gets the version that waits for the user without a window on the screen, and `nil` once none does.
    func start(tell: @escaping @MainActor (_ waiting: String?) -> Void)
    /// Asks now, or brings the question that waits to the front.
    func check()
}
