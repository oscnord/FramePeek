import SwiftUI

private let namedAspectRatios: [(ratio: CGFloat, name: String)] = [
    (2.39, "2.39:1 (Cinemascope)"),
    (2.35, "2.35:1 (Anamorphic)"),
    (2.00, "2:1 (Univisium)"),
    (1.85, "1.85:1 (Flat)"),
    (16.0 / 9.0, "16:9 (1.78:1)"),
    (4.0 / 3.0, "4:3 (1.33:1)"),
    (1.0, "1:1 (Square)"),
    (9.0 / 16.0, "9:16 (Vertical)"),
    (4.0 / 5.0, "4:5 (Portrait)")
]

private func aspectRatioName(_ ratio: CGFloat) -> String {
    let tolerance: CGFloat = 0.02
    return namedAspectRatios.first { abs(ratio - $0.ratio) < tolerance }?.name
        ?? String(format: "%.2f:1", ratio)
}

struct SafeAreaGuidesMenu: View {
    let videoAspectRatio: CGFloat

    @AppStorage("playerSafeAreaGuides") private var safeAreaGuidesRaw: String = ""

    private var activeGuides: Set<SafeAreaGuideType> {
        Set(storageString: safeAreaGuidesRaw)
    }

    var body: some View {
        Menu {
            // Current video aspect ratio indicator
            Section {
                Label("Current: \(aspectRatioName(videoAspectRatio))", systemImage: "aspectratio")
                    .foregroundStyle(.secondary)
            }

            ForEach(SafeAreaGuideType.groupedByCategory, id: \.category) { group in
                Section(group.category.displayName) {
                    ForEach(group.guides) { guide in
                        Toggle(guide.displayName, isOn: Binding(
                            get: { activeGuides.contains(guide) },
                            set: { _ in toggle(guide) }
                        ))
                    }
                }
            }

            Divider()

            Button("Clear All", role: .destructive) {
                safeAreaGuidesRaw = ""
            }
            .disabled(activeGuides.isEmpty)
        } label: {
            Label("Safe Area Guides", systemImage: activeGuides.isEmpty ? "viewfinder" : "viewfinder.rectangular")
        }
        .help(String(localized: "Safe area guides (press G to show or hide)"))
    }

    private func toggle(_ guide: SafeAreaGuideType) {
        safeAreaGuidesRaw = activeGuides.symmetricDifference([guide]).storageString
    }
}
