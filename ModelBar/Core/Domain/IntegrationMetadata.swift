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
    /// Location of the data source the integration reads, when known. Never a
    /// secret; used by detail diagnostics to show where usage comes from.
    let sourceLocation: String?
    /// Version reported by the data source, when available.
    let sourceVersion: String?
    /// When usage was last synchronized successfully, when known.
    let lastSuccessfulSyncAt: Date?

    init(
        vendor: String? = nil,
        summary: String,
        dataSources: [String] = [],
        limitations: [String] = [],
        requiredPermissions: [String] = [],
        documentationURL: URL? = nil,
        sourceLocation: String? = nil,
        sourceVersion: String? = nil,
        lastSuccessfulSyncAt: Date? = nil
    ) {
        self.vendor = vendor
        self.summary = summary
        self.dataSources = dataSources
        self.limitations = limitations
        self.requiredPermissions = requiredPermissions
        self.documentationURL = documentationURL
        self.sourceLocation = sourceLocation
        self.sourceVersion = sourceVersion
        self.lastSuccessfulSyncAt = lastSuccessfulSyncAt
    }
}
