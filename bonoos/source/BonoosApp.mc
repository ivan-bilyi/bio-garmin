import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// bonoos's app object; the alert service's part is in FaceApp (../source/shared).
(:background)
class BonoosApp extends FaceApp {

    function initialize() {
        FaceApp.initialize();
    }

    function getInitialView() {
        // The view schedules the alert polls (FaceBase.scheduleAlertPoll).
        var view = new BonoosView();
        mView = view;
        return [ view ];
    }
}
