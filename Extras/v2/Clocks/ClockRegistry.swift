import Foundation

/// Every clock face the user can pick, in menu order.
enum ClockRegistry {
    static let all: [ClockFaceDescriptor] = [
        DigitalFace.descriptor,
        AnalogFace.descriptor,
        FlipFace.descriptor,
        WordFace.descriptor,
        RingsFace.descriptor,
        StackedFace.descriptor,
    ]
}
