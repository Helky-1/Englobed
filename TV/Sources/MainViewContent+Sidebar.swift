import SwiftUI

extension MainViewContent {
    var tabSelection: Binding<Place> {
        Binding(get: { place }, set: { selectPlace($0) })
    }

    @ViewBuilder func sidebarPage(_ item: Place) -> some View {
        if mountedPlaces.contains(item) || item == place {
            page(item)
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(.white)
                .routes()
                .toolbar(.hidden, for: .navigationBar)
        } else {
            Color.clear
        }
    }
}
