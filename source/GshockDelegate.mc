using Toybox.WatchUi;
using Toybox.System;

// Watch face delegate. Its only job here is the partial-update power budget:
// if the system reports the budget was exceeded, it flags the view so the
// view stops trying to redraw the seconds every second (Garmin stops calling
// onPartialUpdate in that case anyway; the flag keeps us well behaved).
class GshockDelegate extends WatchUi.WatchFaceDelegate {

    var _view;

    function initialize(view) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPowerBudgetExceeded(powerInfo) {
        System.println("Power budget exceeded: avg=" + powerInfo.executionTimeAverage
            + " limit=" + powerInfo.executionTimeLimit);
        _view.setPartialUpdatesAllowed(false);
    }
}
