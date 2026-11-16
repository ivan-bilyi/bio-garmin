import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// The app object is also loaded in the 32 KB background process, so it stays small.
(:background)
class BioFaceApp extends Application.AppBase {

    private var mView = null;   // set in the foreground process only

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        // The view schedules the alert polls (BioFaceView.scheduleAlertPoll).
        var view = new BioFaceView();
        mView = view;
        return [ view, new BioFaceDelegate(view) ];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [ new AlertService() ];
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

    // The background run hands over {"s" => level, "t" => epoch, optional "k" => symbol} or {"e" => code} on failure.
    // A failure leaves the previous answer in place; the face lets it age into "unknown".
    function onBackgroundData(data as Application.PersistableType) as Void {
        if (!(data instanceof Dictionary)) {
            return;
        }
        var code = data["e"];
        var t = data["t"];
        if (data["s"] instanceof String && t instanceof Number) {
            Application.Storage.setValue("alert", data);
            code = 200;
            if (mView != null) {
                mView.loadAlert();
            }
        } else {
            t = 0;
        }
        if (mView != null && code instanceof Number) {
            mView.noteRun(code, t as Number);
            mView.scheduleAlertPoll(false);     // the period follows the answer now, not at the next redraw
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
