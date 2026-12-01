#if canImport(UIKit)
import SkinCatalogKit
import SwiftUI

/// Browse a collection by layout before reaching the usual variant and install controls.
struct SkinCatalogLineLink<Destination: View>: View {
    let line: SkinCatalogLine
    let layouts: [SkinFamily]
    let isInstalled: (SkinFamily) -> Bool
    @ViewBuilder var destination: (SkinFamily) -> Destination

    var body: some View {
        NavigationLink {
            List(layouts) { layout in
                NavigationLink {
                    destination(layout)
                } label: {
                    HStack {
                        Text(layout.name)
                        if isInstalled(layout) { installedMark }
                    }
                }
            }
            .navigationTitle(line.name)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                AsyncImage(url: layouts.first?.primary.thumbnailURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Image(systemName: "square.stack")
                }
                #if os(tvOS)
                .frame(width: 280, height: 180)
                #else
                .frame(height: 120)
                #endif
                .overlay(alignment: .topTrailing) {
                    if layouts.contains(where: isInstalled) { installedMark }
                }
                Text(line.name).font(.headline)
                Text(creditLine).font(.caption)
                (layouts.count == 1 ? Text(catalog: "1 layout") : Text(catalog: "\(layouts.count) layouts"))
                    .font(.caption)
            }
        }
    }

    private var creditLine: String {
        var seen = Set<String>()
        let authors = layouts.flatMap(\.authors).filter { seen.insert($0.lowercased()).inserted }
        return SkinFamily.creditLine(for: authors)
    }

    private var installedMark: some View {
        Image(systemName: "checkmark.circle.fill")
            .accessibilityLabel(Text(catalog: "Installed"))
    }
}
#endif
