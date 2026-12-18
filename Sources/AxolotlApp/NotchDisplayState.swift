import AxolotlCore
import Combine
import Foundation

@MainActor
public final class NotchDisplayState: ObservableObject, Identifiable {
    public let id: String
    @Published public var metrics: NotchScreenMetrics

    public init(id: String, metrics: NotchScreenMetrics) {
        self.id = id
        self.metrics = metrics
    }
}
