//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import SwiftUI

extension View {
    public func purchaseErrorAlert(for result: Binding<EntitlementPurchaseResult?>) -> some View {
        alert(
            isPresented: Binding {
                result.wrappedValue?.error != nil
            } set: {
                guard !$0 else {
                    return
                }
                result.wrappedValue = nil
            },
            error: result.wrappedValue?.error
        ) {}
    }
}
