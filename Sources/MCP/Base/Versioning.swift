import Foundation

/// The Model Context Protocol uses string-based version identifiers
/// following the format YYYY-MM-DD, to indicate
/// the last date backwards incompatible changes were made.
///
/// - SeeAlso: https://modelcontextprotocol.io/specification/2026-07-28/
public enum Version {
    /// The latest protocol version supported by this implementation.
    ///
    /// Declared directly rather than derived from ``supported``, which previously read
    /// `supported.max()!` — a force unwrap the compiler cannot discharge even though the set
    /// is a non-empty literal. Because the identifiers are `YYYY-MM-DD`, lexicographic order
    /// is chronological order, so this must remain the greatest member of ``supported``;
    /// `VersioningTests` pins both that and membership.
    public static let latest = "2026-07-28"

    /// The newest protocol version that still has an `initialize` handshake.
    ///
    /// Revision `2026-07-28` removed `initialize` and `notifications/initialized`: a request of
    /// that revision declares its own version and capabilities instead. A client that performs
    /// the handshake therefore must not declare ``latest`` — it would be sending a request that
    /// names a revision in which the request does not exist. It declares this revision, and
    /// continues at whichever version the server negotiates.
    public static let latestWithHandshake = "2025-11-25"

    /// All protocol versions supported by this implementation, ordered from newest to oldest.
    public static let supported: Set<String> = [
        latest,
        "2025-11-25",
        "2025-06-18",
        "2025-03-26",
        "2024-11-05",
    ]

    /// Negotiates the protocol version based on the client's request and server's capabilities.
    /// - Parameter clientRequestedVersion: The protocol version requested by the client.
    /// - Returns: The negotiated protocol version. If the client's requested version is supported,
    ///            that version is returned. Otherwise, the server's latest supported version is returned.
    static func negotiate(clientRequestedVersion: String) -> String {
        if supported.contains(clientRequestedVersion) {
            return clientRequestedVersion
        }
        return latest
    }
}
