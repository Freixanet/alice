import SwiftUI

/// Spacing on a 4 pt rhythm. Prefer these to literals in new and redesigned views.
enum Space {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Corner radii, always continuous.
enum Radius {
    /// Chips, small fields, file tiles.
    static let s: CGFloat = 12
    /// Cards, bubbles, tiles.
    static let m: CGFloat = 16
    /// The composer and sheets' top corners.
    static let l: CGFloat = 24
}

/// Motion. Every animation also checks Reduce Motion.
enum Motion {
    static let quick: Animation = .snappy(duration: 0.2)
    static let settle: Animation = .smooth(duration: 0.35)
}
