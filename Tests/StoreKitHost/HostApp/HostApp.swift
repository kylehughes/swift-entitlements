//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit
import SwiftUI

@main
struct StoreKitHostApp: App {
    fileprivate(set) static var purchaseAction: PurchaseAction?

    var body: some Scene {
        WindowGroup {
            StoreKitHostView()
        }
    }
}

private struct StoreKitHostView: View {
    @Environment(\.purchase) private var purchase

    var body: some View {
        Color.clear.onAppear {
            StoreKitHostApp.purchaseAction = purchase
        }
    }
}
