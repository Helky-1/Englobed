import SwiftUI

struct YouTubeLinkView: View {
    @Namespace private var scope

    var body: some View {
        YouTubeBrowserView()
            .mediaEdgeToEdge()
            .focusScope(scope)
    }
}
