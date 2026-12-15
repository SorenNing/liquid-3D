import UIKit

@_cdecl("L3CreatePlatter")
@MainActor
public func L3CreatePlatter() -> UnsafeMutableRawPointer {
    let glass = L3GlassPlatterView(frame: .zero)
    glass.usesContinuousCorners = false
    glass.accessibilityElementsHidden = true
    glass.isUserInteractionEnabled = false
    return Unmanaged.passRetained(glass).toOpaque()
}

@_cdecl("L3ConfigurePlatter")
@MainActor
public func L3ConfigurePlatter(_ pointer: UnsafeMutableRawPointer, _ radius: Double, _ transparency: Double) {
    let glass = Unmanaged<L3GlassPlatterView>.fromOpaque(pointer).takeUnretainedValue()
    glass.cornerRadius = CGFloat(radius)
    glass.transparency = CGFloat(transparency)
}
