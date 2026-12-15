import UIKit

// Read the material from an unattached original. No capsule geometry, light
// trait override, shadow or content is installed on the system menu.
@MainActor
private enum L3Source {
    static let material: UIBlurEffect? = {
        let sample = GlassPlatterView(frame: .zero)
        let views = sample.subviews.compactMap { $0 as? UIVisualEffectView }
        guard views.count == 1 else { return nil }
        return views[0].effect as? UIBlurEffect
    }()
}

@_cdecl("L3CopyMaterial")
@MainActor
public func L3CopyMaterial() -> UnsafeMutableRawPointer? {
    guard let material = L3Source.material else { return nil }
    return Unmanaged.passRetained(material).toOpaque()
}
