import Foundation

enum SoundCloudLink {
    private static let pattern =
        #"(?<![A-Za-z0-9.\-])(?:https?://)?(?:[A-Za-z0-9\-]+\.)*(?:soundcloud\.com|soundcloud\.app\.goo\.gl)/[^\s"'<>]+"#

    /// Finds the link in whatever was pasted and strips tracking parameters.
    /// Only a private track's secret_token is kept from the query.
    static func clean(_ pasted: String) -> URL? {
        guard let range = pasted.range(of: pattern, options: [.regularExpression, .caseInsensitive])
        else { return nil }
        var text = String(pasted[range])
        if !text.lowercased().hasPrefix("http") { text = "https://" + text }
        guard var parts = URLComponents(string: text) else { return nil }
        parts.scheme = "https"
        parts.host = parts.host?.lowercased()
        parts.fragment = nil
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        let secret = parts.queryItems?.filter { $0.name == "secret_token" } ?? []
        parts.queryItems = secret.isEmpty ? nil : secret
        return parts.url
    }

    static func isShort(_ url: URL) -> Bool {
        url.host == "on.soundcloud.com" || url.host == "soundcloud.app.goo.gl"
    }
}
