import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Test;
import Toybox.Time;

// Unit tests of the early alert window, run by tools/test.sh in the simulator.
// (:test) code is compiled only into the test build, never into the face.
//
// Answers go through BioFaceApp.onBackgroundData, the way a background run
// delivers them, and the checks read the period the platform has registered.

(:test)
class AlertWindowRig {
    var app as BioFaceApp;
    var view as BioFaceView;
    var logger as Logger;
    var ok as Boolean = true;

    function initialize(lg as Logger) {
        logger = lg;
        app = Application.getApp() as BioFaceApp;
        view = app.getInitialView()[0] as BioFaceView;
    }

    // The registered repeat period in seconds; 0 when none or a moment.
    function registered() as Number {
        var r = Background.getTemporalEventRegisteredTime();
        return r instanceof Time.Duration ? r.value() : 0;
    }

    function answer(s as String, t as Number) as Void {
        app.onBackgroundData({ "s" => s, "t" => t });
        view.scheduleAlertPoll(false);
    }

    function fail(code as Number) as Void {
        app.onBackgroundData({ "e" => code });
        view.scheduleAlertPoll(false);
    }

    function expect(what as String, got as Number, want as Number) as Void {
        if (got != want) {
            logger.error(what + ": " + got + ", expected " + want);
            ok = false;
        } else {
            logger.debug(what + ": " + got);
        }
    }
}

// Given a notification noticed at T while the state is N.
(:test)
function alertEarlyWindow(logger as Logger) as Boolean {
    var savedAlert = Application.Storage.getValue("alert");
    var savedReg = Background.getTemporalEventRegisteredTime();
    var r = new AlertWindowRig(logger);
    var v = r.view;
    var hold = v.URGENT_HOLD;
    try {
        r.answer("N", Time.now().value());
        r.expect("calm", r.registered(), v.POLL_CALM);

        // The notification; T is the second the face noticed it.
        var t0;
        var t1;
        do {
            t0 = Time.now().value();
            v.scheduleAlertPoll(true);
            t1 = Time.now().value();
        } while (t0 != t1);
        var at = t0;
        r.expect("notification", r.registered(), v.POLL_ACTIVE);

        // An N answer older than T keeps the window, until T + URGENT_HOLD.
        r.answer("N", at - 1);
        r.expect("N, t = T - 1", r.registered(), v.POLL_ACTIVE);
        r.expect("N, t = T - 1, at T + hold - 1", v.pollPeriod(at + hold - 1), v.POLL_ACTIVE);
        r.expect("N, t = T - 1, at T + hold", v.pollPeriod(at + hold), v.POLL_CALM);

        // Failed runs keep it too: no phone, HTTP 500, Connect IQ -104, malformed 200.
        var codes = [3, 500, -104, 200];
        for (var i = 0; i < codes.size(); i++) {
            r.fail(codes[i]);
            r.expect("failed " + codes[i], r.registered(), v.POLL_ACTIVE);
            r.expect("failed " + codes[i] + ", at T + hold - 1", v.pollPeriod(at + hold - 1), v.POLL_ACTIVE);
        }

        // An answer taken exactly at T ends it: no slack on the accepting side.
        r.answer("N", at);
        r.expect("N, t = T", r.registered(), v.POLL_CALM);

        // The same period is not registered again: a registration made
        // elsewhere survives a check that finds the period unchanged.
        Background.registerForTemporalEvent(new Time.Duration(1200));
        v.scheduleAlertPoll(false);
        r.expect("no re-registration", r.registered(), 1200);

        // Y and R stay on the short period; the window still needs a fresh answer.
        var now = Time.now().value();
        v.scheduleAlertPoll(true);
        r.answer("Y", now - 60);
        r.expect("Y, stale", r.registered(), v.POLL_ACTIVE);
        r.answer("N", now - 60);
        r.expect("N after Y, stale", r.registered(), v.POLL_ACTIVE);
        r.answer("N", now + 1);
        r.expect("N after Y, fresh", r.registered(), v.POLL_CALM);
    } finally {
        if (savedAlert != null) {
            Application.Storage.setValue("alert", savedAlert);
        } else {
            Application.Storage.deleteValue("alert");
        }
        if (savedReg instanceof Time.Duration) {
            Background.registerForTemporalEvent(savedReg);
        }
    }
    return r.ok;
}
