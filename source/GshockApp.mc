using Toybox.Application;
using Toybox.WatchUi;

// GS 55 - G-Shock style watch face for the Forerunner 55.
// Entry point. All drawing lives in GshockView.
class GshockApp extends Application.AppBase {

    var _view;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
    }

    function onStop(state) {
    }

    function getInitialView() {
        _view = new GshockView();
        return [_view, new GshockDelegate(_view)];
    }
}
