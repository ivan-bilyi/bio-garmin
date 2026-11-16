import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Test;
import Toybox.Time;

// Unit tests of the alert poll period, run by tools/test.sh in the simulator.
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
    var savedAlert;
    var savedReg;

    function initialize(lg as Logger) {
        logger = lg;
        savedAlert = Application.Storage.getValue("alert");
        savedReg = Background.getTemporalEventRegisteredTime();
        app = Application.getApp() as BioFaceApp;
        view = app.getInitialView()[0] as BioFaceView;
    }

    // An answer or a failure delivered to the face; nothing else is called.
    function answer(s as String, t as Number) as Void {
        app.onBackgroundData({ "s" => s, "t" => t });
    }

    function fail(code as Number) as Void {
        app.onBackgroundData({ "e" => code });
    }

    function expect(what as String, got as Number, want as Number) as Void {
        if (got != want) {
            logger.error(what + ": " + got + ", expected " + want);
            ok = false;
        } else {
            logger.debug(what + ": " + got);
        }
    }

    function period(what as String, want as Number) as Void {
        expect(what, AlertPoll.registered(), want);
    }

    function restore() as Void {
        if (savedAlert != null) {
            Application.Storage.setValue("alert", savedAlert);
        } else {
            Application.Storage.deleteValue("alert");
        }
        if (savedReg instanceof Time.Duration) {
            Background.registerForTemporalEvent(savedReg);
        }
    }
}

// Given a notification noticed at T while the state is N.
(:test)
function alertEarlyWindow(logger as Logger) as Boolean {
    var r = new AlertWindowRig(logger);
    var v = r.view;
    var hold = v.URGENT_HOLD;
    var calm = AlertPoll.CALM;
    var active = AlertPoll.ACTIVE;
    try {
        r.answer("N", Time.now().value());
        r.period("calm", calm);

        // The notification; T is the second the face noticed it.
        var t0;
        var t1;
        do {
            t0 = Time.now().value();
            v.scheduleAlertPoll(true);
            t1 = Time.now().value();
        } while (t0 != t1);
        var at = t0;
        r.period("notification", active);

        // An N answer older than T keeps the window, until T + URGENT_HOLD.
        r.answer("N", at - 1);
        r.period("N, t = T - 1", active);
        r.expect("N, t = T - 1, at T + hold - 1", v.pollPeriod(at + hold - 1), active);
        r.expect("N, t = T - 1, at T + hold", v.pollPeriod(at + hold), calm);

        // Failed runs keep it too: no phone, HTTP 500, Connect IQ -104, malformed 200.
        var codes = [3, 500, -104, 200];
        for (var i = 0; i < codes.size(); i++) {
            r.fail(codes[i]);
            r.period("failed " + codes[i], active);
            r.expect("failed " + codes[i] + ", at T + hold - 1", v.pollPeriod(at + hold - 1), active);
        }

        // An answer taken exactly at T ends it: no slack on the accepting side.
        r.answer("N", at);
        r.period("N, t = T", calm);

        // The same period is never registered twice in a row.
        var n = AlertPoll.registrations;
        v.scheduleAlertPoll(false);
        r.answer("N", Time.now().value());
        v.scheduleAlertPoll(false);
        r.expect("registrations while calm stays calm", AlertPoll.registrations - n, 0);

        // Y and R stay on the short period; the window still needs a fresh answer.
        var now = Time.now().value();
        v.scheduleAlertPoll(true);
        r.answer("Y", now - 60);
        r.period("Y, stale", active);
        r.answer("N", now - 60);
        r.period("N after Y, stale", active);
        r.answer("N", now + 1);
        r.period("N after Y, fresh", calm);
    } finally {
        r.restore();
    }
    return r.ok;
}

// The face is not drawn for hours at night: the period must follow the answers
// without any redraw (no scheduleAlertPoll call from here).
(:test)
function alertNight(logger as Logger) as Boolean {
    var r = new AlertWindowRig(logger);
    var calm = AlertPoll.CALM;
    var active = AlertPoll.ACTIVE;
    try {
        r.answer("N", Time.now().value());
        r.period("calm", calm);

        // The background run alone: shortens on anything but N, never lengthens.
        AlertPoll.afterAnswer("R");
        r.period("run: R", active);
        var n = AlertPoll.registrations;
        AlertPoll.afterAnswer("Y");
        r.expect("run: Y after R, registrations", AlertPoll.registrations - n, 0);
        AlertPoll.afterAnswer("N");
        r.period("run: N stays short", active);
        AlertPoll.ensure(calm);
        AlertPoll.afterAnswer("U");
        r.period("run: U", active);

        // The face, when its process gets the answer: both ways, at once.
        AlertPoll.ensure(calm);
        r.answer("R", Time.now().value());
        r.period("face: R", active);
        r.answer("N", Time.now().value());
        r.period("face: N", calm);
    } finally {
        r.restore();
    }
    return r.ok;
}
