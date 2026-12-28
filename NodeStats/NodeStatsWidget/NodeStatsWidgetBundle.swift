import SwiftUI
import WidgetKit

@main
struct NodeStatsWidgetBundle: WidgetBundle {
    var body: some Widget {
        NodeStatsQuickWidget()
        NodeStatsTrafficWidget()
    }
}
