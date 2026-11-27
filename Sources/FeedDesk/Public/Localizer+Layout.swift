#if canImport(SwiftUI)
import FeedDeskCore
import SwiftUI

extension Localizer {
    var layoutDirection: LayoutDirection {
        isRightToLeft ? .rightToLeft : .leftToRight
    }
}
#endif
