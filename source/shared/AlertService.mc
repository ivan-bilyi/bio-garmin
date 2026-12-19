import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Poll periods and the one repeating registration of the background event, shared
// by the face and the background run. The face is not drawn for hours at night, so
// the run itself shortens the period when its answer calls for it.
(:background)
module AlertPoll {
    const CALM = 900;       // while the state is "no alert"
    const ACTIVE = 300;     // during an alert or while unknown: the platform minimum

    var registrations as Number = 0;    // made by this process (read by the tests)

    // The registered repeat period in seconds; 0 when there is none.
    function registered() as Number {
        var r = Background.getTemporalEventRegisteredTime();
        return r instanceof Time.Duration ? r.value() : 0;
    }

    // Registers `period` unless it is the one registered, so the same period is
    // never registered twice in a row. A new period counts from the last run.
    function ensure(period as Number) as Void {
        if (registered() != period) {
            Background.registerForTemporalEvent(new Time.Duration(period));
            registrations++;
        }
    }

    // Background run, after an answer: anything but "no alert" needs the short
    // period now. Only the face lengthens it again: it alone knows about the early
    // window after a notification (BioFaceView.scheduleAlertPoll).
    function afterAnswer(s as String) as Void {
        if (!s.equals("N")) {
            ensure(ACTIVE);
        }
    }
}

// Background run: ask the alert service for the state at the watch's last
// known position and hand the answer to the face.
//
//   GET <alertUrl>?lat=50.45&lon=30.52     Authorization: Bearer <alertToken>
//   200 {"s":"N|Y|R|U","t":<unix seconds>[,"k":"<symbol>"]}
//   "s" is the alert level; the optional "k" says what the alert is (drone,
//   ballistic, ...; the list is in BioFaceView.alertSymbol).
//
// The request goes through Garmin Connect on the phone. Address and token are
// build-time constants (see tools/build.sh); without them nothing is asked.
(:background)
class AlertService extends System.ServiceDelegate {

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        var url = Config.ALERT_URL;
        var token = Config.ALERT_TOKEN;
        var lat = Application.Storage.getValue("lat");
        var lon = Application.Storage.getValue("lon");
        // A run that cannot ask reports why: {"e" => 1 no address, 2 no position, 3 no phone}.
        // No phone, no network: do not spend the radio on a request that cannot leave.
        var why = 0;
        if (url.length() == 0) {
            why = 1;
        } else if (!(lat instanceof Double) || !(lon instanceof Double)) {
            why = 2;
        } else if (!System.getDeviceSettings().phoneConnected) {
            why = 3;
        }
        if (why != 0) {
            Background.exit({ "e" => why });
            return;
        }
        Communications.makeWebRequest(
            url,
            { "lat" => lat.format("%.2f"), "lon" => lon.format("%.2f") },
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :headers => { "Authorization" => "Bearer " + token },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onResponse));
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        if (code == 200 && data instanceof Dictionary
                && data["s"] instanceof String && data["t"] instanceof Number) {
            var out = { "s" => data["s"], "t" => data["t"] };
            if (data["k"] instanceof String) {
                out["k"] = data["k"];
            }
            AlertPoll.afterAnswer(data["s"] as String);
            Background.exit(out);
        } else {
            Background.exit({ "e" => code });   // failure: the HTTP or Connect IQ error code
        }
    }
}
