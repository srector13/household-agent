import SwiftUI
import WidgetKit

@main
struct SecondBrainWidgets: WidgetBundle {
    var body: some Widget {
        HomeScreenWidgets().body
        ControlsAndLockScreen().body
    }
}

// A bundle's body holds ten at most, so there are two.
struct HomeScreenWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        TodosWidget()
        ListWidget()
        UpNextWidget()
        WeekWidget()
        QuickActionsWidget()
    }
}

struct ControlsAndLockScreen: WidgetBundle {
    var body: some Widget {
        CaptureControl()
        TypeCaptureControl()
        AskControl()
        AddToListControl()
        CaptureLockWidget()
        AskLockWidget()
    }
}
