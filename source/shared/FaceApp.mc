import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// What every face's app object does with the alert service: start the background run
// and take its answer. Tactical HR (BioFaceApp) and bonoos (BonoosApp) extend it.
// The app object is also loaded in the 32 KB background process, so it stays small.
(:background)
class FaceApp extends Application.AppBase {

    protected var mView = null;     // the face's FaceBase, set in the foreground process only

    function initialize() {
        AppBase.initialize();
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [ new AlertService() ];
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
