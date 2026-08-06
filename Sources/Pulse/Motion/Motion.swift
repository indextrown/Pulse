import Foundation

public struct Motion: Hashable {
    public let properties: [MotionProperty]
    public let easing: Easing
    public let duration: TimeInterval
    public let delay: TimeInterval

    public init(
        properties: [MotionProperty],
        easing: Easing,
        duration: TimeInterval,
        delay: TimeInterval = 0
    ) {
        self.properties = properties
        self.easing = easing
        self.duration = duration
        self.delay = delay
    }
}

public enum MotionProperty: Hashable {
    case opacity(from: Double, to: Double)
    case scale(from: Double, to: Double)
    case translateX(from: Double, to: Double)
    case translateY(from: Double, to: Double)
}
