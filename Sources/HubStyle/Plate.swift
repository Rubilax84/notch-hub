import SwiftUI

/// The colours of the plate under a white symbol, from its upper edge to its lower one. What means the same has the same in every module.
public enum Plate {
    public static let waiting = [Color(red: 1, green: 0.7, blue: 0.28), Color(red: 1, green: 0.48, blue: 0.1)]
    public static let working = [Color(red: 0.345, green: 0.66, blue: 1), Color(red: 0.14, green: 0.4, blue: 0.96)]
    public static let failure = [Color(red: 1, green: 0.44, blue: 0.44), Color(red: 0.886, green: 0.184, blue: 0.247)]
    public static let done = [Color(red: 0.36, green: 0.9, blue: 0.58), Color(red: 0.12, green: 0.7, blue: 0.34)]
    /// Nothing happens, or nothing that matters now.
    public static let quiet = [Color(red: 0.6, green: 0.64, blue: 0.7), Color(red: 0.42, green: 0.455, blue: 0.52)]
}
