import UIKit

@_cdecl("L3CreatePlatter")
@MainActor
public func L3CreatePlatter() -> UnsafeMutableRawPointer {
    let glass = L3GlassPlatterView(frame: .zero)
    glass.cornerRadius = 20
    glass.usesContinuousCorners = false
    glass.accessibilityElementsHidden = true
    glass.isUserInteractionEnabled = false
    return Unmanaged.passRetained(glass).toOpaque()
}
