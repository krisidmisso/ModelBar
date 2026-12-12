import Foundation

nonisolated enum IntegrationError: Error, Equatable, Sendable {
    case duplicateIdentifier(String)
    case adapterNotFound(String)
}
