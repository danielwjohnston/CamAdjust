import Foundation

/// A link that applies a profile, for Shortcuts, Stream Deck and scripts:
/// `camadjust://apply?profile=Evening&camera=Razer%20Kiyo`. Without a camera
/// it applies to every connected camera that has the profile.
struct ProfileLink {
    static let scheme = "camadjust"

    let profile: String
    let camera: String?

    init(profile: String, camera: String?) {
        self.profile = profile
        self.camera = camera
    }

    init?(_ url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, url.host?.lowercased() == "apply",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let profile = items.first(where: { $0.name == "profile" })?.value, !profile.isEmpty else { return nil }
        self.profile = profile
        camera = items.first { $0.name == "camera" }?.value
    }

    var url: URL? {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        parts.host = "apply"
        parts.queryItems = [URLQueryItem(name: "profile", value: profile)]
            + (camera.map { [URLQueryItem(name: "camera", value: $0)] } ?? [])
        return parts.url
    }

    /// Applies the profile. Returns false if no connected camera matches.
    /// Names ignore case, since links are often typed by hand.
    func apply(to cameras: [CameraModel]) -> Bool {
        var applied = false
        for model in cameras where camera == nil || same(model.name, camera!) {
            let names = [Store.cameraDefaultProfile] + Store.shared.profileNames(for: model.modelID)
            guard let name = names.first(where: { $0 == profile }) ?? names.first(where: { same($0, profile) })
            else { continue }
            model.applyProfile(name)
            applied = true
        }
        return applied
    }

    private func same(_ a: String, _ b: String) -> Bool { a.caseInsensitiveCompare(b) == .orderedSame }
}
