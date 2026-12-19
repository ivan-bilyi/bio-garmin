import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Tactical HR's app object; the alert service's part is in FaceApp.
(:background)
class BioFaceApp extends FaceApp {

    function initialize() {
        FaceApp.initialize();
    }

    function getInitialView() {
        // The view schedules the alert polls (FaceBase.scheduleAlertPoll).
        var view = new BioFaceView();
        mView = view;
        return [ view, new BioFaceDelegate(view) ];
    }

    // The face's settings menu (BioFaceSettings.mc); the view rereads them in onShow.
    function getSettingsView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] or Null {
        return [ FaceSettings.menu(), new FaceSettingsDelegate() ];
    }

    // Phone settings (store installs only).
    function onSettingsChanged() as Void {
        if (mView != null) {
            mView.loadSettings();
        }
        WatchUi.requestUpdate();
    }
}

// Stops the lingering seconds if the watch says they cost too much power.
class BioFaceDelegate extends WatchUi.WatchFaceDelegate {

    private var mView as BioFaceView;

    function initialize(view as BioFaceView) {
        WatchFaceDelegate.initialize();
        mView = view;
    }

    function onPowerBudgetExceeded(powerInfo as WatchUi.WatchFacePowerInfo) as Void {
        mView.mPartialOk = false;
    }
}
