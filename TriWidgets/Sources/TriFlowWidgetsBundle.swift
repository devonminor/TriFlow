import WidgetKit
import SwiftUI

@main
struct TriFlowWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayPlanWidget()
        WeeklyTriRingsWidget()
    }
}
