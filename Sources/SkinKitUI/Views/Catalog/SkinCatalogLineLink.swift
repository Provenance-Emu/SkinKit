#if canImport(UIKit)
import SkinCatalogKit
import SwiftUI

/// Browse a collection by layout before reaching the usual variant and install controls.
struct SkinCatalogLineLink<Destination: View>: View {
    let line: SkinCatalogLine
    let layouts: [SkinFamily]
    @ViewBuilder var destination: (SkinFamily) -> Destination

    var body: some View {
        NavigationLink {
            List(layouts) { layout in
                NavigationLink(layout.name) { destination(layout) }
            }
            .navigationTitle(line.name)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                AsyncImage(url: layouts.first?.primary.thumbnailURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Image(systemName: "square.stack")
                }
                    .frame(height: 120)
                Text(line.name).font(.headline)
                Text("\(layouts.count) layouts").font(.caption)
            }
        }
    }
}
#endif
