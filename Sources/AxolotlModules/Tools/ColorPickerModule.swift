import AppKit
import AxolotlKit
import SwiftUI

public struct SampledColor: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let red: Double
    public let green: Double
    public let blue: Double
    public let date: Date

    public init(id: UUID = UUID(), red: Double, green: Double, blue: Double, date: Date = Date()) {
        self.id = id
        self.red = min(1, max(0, red))
        self.green = min(1, max(0, green))
        self.blue = min(1, max(0, blue))
        self.date = date
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return linear(red) * 0.2126 + linear(green) * 0.7152 + linear(blue) * 0.0722
    }

    public func contrast(with other: SampledColor) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    public var color: Color {
        Color(red: red, green: green, blue: blue)
    }

    public var hexString: String {
        String(
            format: "#%02X%02X%02X",
            Int((red * 255).rounded()),
            Int((green * 255).rounded()),
            Int((blue * 255).rounded())
        )
    }

    public var rgbString: String {
        "rgb(\(Int((red * 255).rounded())), \(Int((green * 255).rounded())), \(Int((blue * 255).rounded())))"
    }

    public var swiftUIString: String {
        String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", red, green, blue)
    }
}

@MainActor
public final class ColorPickerStore: ObservableObject {
    @Published public private(set) var history: [SampledColor] = []
    @Published public var copiedNotice: String?

    private let storageURL = AxolotlStorage.fileURL(named: "colors.json")

    public init() {
        history = AxolotlStorage.load([SampledColor].self, from: storageURL) ?? []
    }

    public func sample(onPicked: @escaping @MainActor () -> Void) {
        let sampler = NSColorSampler()
        sampler.show { [weak self] selected in
            guard let selected,
                  let rgb = selected.usingColorSpace(.sRGB) else { return }
            let red = Double(rgb.redComponent)
            let green = Double(rgb.greenComponent)
            let blue = Double(rgb.blueComponent)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let item = SampledColor(red: red, green: green, blue: blue)
                self.history.removeAll { $0.hexString == item.hexString }
                self.history.insert(item, at: 0)
                if self.history.count > 12 {
                    self.history = Array(self.history.prefix(12))
                }
                AxolotlStorage.save(self.history, to: self.storageURL)
                self.copy(item.hexString)
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                onPicked()
            }
        }
    }

    public func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedNotice = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if self?.copiedNotice == text {
                self?.copiedNotice = nil
            }
        }
    }

    public func clear() {
        history.removeAll()
        AxolotlStorage.save(history, to: storageURL)
    }
}
