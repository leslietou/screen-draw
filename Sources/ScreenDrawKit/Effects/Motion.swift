import AppKit
import QuartzCore

/// Every duration and curve in one place. All motion respects Reduce Motion.
public enum Motion {
    public static let fadeOut: CFTimeInterval = 0.5
    public static let toolbarFade: CFTimeInterval = 0.12
    public static let toastIn: CFTimeInterval = 0.15
    public static let toastHold: TimeInterval = 1.4
    public static let toastOut: CFTimeInterval = 0.25
    /// How long the screenshot preview waits for a click.
    public static let previewHold: TimeInterval = 6
    public static let previewIn: CFTimeInterval = 0.2
    public static let ripple: CFTimeInterval = 0.4
    public static let pulse: CFTimeInterval = 0.9
    public static let haloIdleHide: TimeInterval = 0.9
    public static let haloClickShow: TimeInterval = 0.6

    public static let easeOut = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
    public static let easeInOut = CAMediaTimingFunction(name: .easeInEaseOut)

    public static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Runs a block with implicit layer animations off.
    public static func instant(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }
}
