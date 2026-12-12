import Foundation

/// Human-readable and operational details about an integration.
nonisolated struct IntegrationMetadata: Codable, Hashable, Sendable {
    /// Vendor or organization that publishes the integration, when meaningful.
    let vendor: String?
    let summary: String
    /// Kinds of data the integration reads, described without exposing values.
    let dataSources: [String]
    let limitations: [String]
    let requiredPermissions: [String]
    let documentationURL: URL?

    init(
        vendor: String? = nil,
        summary: String,
        dataSources: [String] = [],
        limitations: [String] = [],
        requiredPermissions: [String] = [],
        documentationURL: URL? = nil
    ) {
        self.vendor = vendor
        self.summary = summary
        self.dataSources = dataSources
        self.limitations = limitations
        self.requiredPermissions = requiredPermissions
        self.documentationURL = documentationURL
    }
}
