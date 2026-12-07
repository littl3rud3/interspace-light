import CoreGraphics

/// Every value you may want to tune is here. Rebuild with `scripts/bundle.sh` after a change.
enum Config {
    /// Transition progress for one full trackpad width of finger travel.
    static let travelPerTrackpadWidth: CGFloat = 0.9
    /// Finger travel (fraction of trackpad width) before the swipe direction is decided.
    static let directionSlop: CGFloat = 0.015
}
