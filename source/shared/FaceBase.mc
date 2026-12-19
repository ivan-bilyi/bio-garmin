import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Background;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// What every face of this project knows apart from its drawing: the alert service's
// answer and the poll schedule, the weather, the watch's position, sunrise and sunset,
// the heart rate. Tactical HR (BioFaceView) and bonoos (BonoosView) extend it and draw.
class FaceBase extends WatchUi.WatchFace {

    const ROUND_DX = 1;          // the round window's content sits 1 px right and 1 px down from
    const ROUND_DY = 1;          // the nominal box: there it fills the visible disc on the watch
    const SYM_OFFLINE = 0;       // alert symbols, see alertSymbol() and roundAlertId()
    const SYM_CLEAR = 1;
    const SYM_AIR = 3;           // first symbol that has a level (and a red badge)
    const SYM_COUNT = 17;
    const DEMO_STEP = 5;         // demo build: seconds per frame
    const URGENT_HOLD = 600;     // keep the short period this long after a notification
    const ALERT_AGE_SLACK = 420; // an answer older than its poll interval plus this is "unknown"

    protected var mSubX as Number = 113;            // the round window's box
    protected var mSubY as Number = 0;
    protected var mRoundAlert as BitmapResource?;   // round window: the alert picture
    protected var mRoundFrame as Number = -1;
    protected var mWxTemp as String = "--";         // weather of the last static render
    protected var mWxKind as Number = -1;           // weather icon kind (weatherKind), -1 = no data
    protected var mWxStep as Number = -1;           // weather demo build: current 3-second step
    protected var mDemo as Boolean = false;         // demo build: cycle the alert icons
    protected var mLastHistoryHr as Number = 0;
    protected var mHistoryAt as Number = 0;         // epoch seconds of the last history read
    protected var mAlertS as String = "U";          // last answer of the alert service, cached
    protected var mAlertT as Number = 0;            // from storage (see loadAlert)
    protected var mAlertK as String = "";           // what the alert is, "" when the service did not say
    protected var mUrgentAt as Number = 0;          // when a notification last asked for an early run
    protected var mRunCode as Number = 0;           // result of the last background run (0 = none yet)
    protected var mRuns as Number = 0;              // background runs since the face started
    protected var mNotifications as Number = -1;
    protected var mSunKey as Number = -1;           // local midnight the sun events were built for
    protected var mLat as Double?;
    protected var mLon as Double?;
    protected var mSun as Array<Moment>?;           // sorted sun events around now
    protected var mSunDay as Array<Boolean>?;       // true = sunrise

    function initialize() {
        WatchFace.initialize();
    }

    // From onLayout: the stored answer and position, the round window's box.
    protected function initData() as Void {
        mDemo = Config.DEMO_ALERTS;
        loadAlert();
        if (WatchUi has :getSubscreen) {
            var box = WatchUi.getSubscreen();
            if (box != null) {
                mSubX = box.x;
                mSubY = box.y;
            }
        }
        var lat = Application.Storage.getValue("lat");
        var lon = Application.Storage.getValue("lon");
        if (lat instanceof Double && lon instanceof Double) {
            mLat = lat;
            mLon = lon;
        }
    }

    // On a full update: a new notification on the phone may be the alert app, so the
    // next run is asked for as soon as allowed (scheduleAlertPoll).
    protected function checkNotifications() as Void {
        var notifications = System.getDeviceSettings().notificationCount;
        if (mNotifications >= 0 && notifications > mNotifications) {
            scheduleAlertPoll(true);
        }
        mNotifications = notifications;
    }

    // Once a minute (not on the very first frame, which skips slow data): remember where
    // the watch is, for the alert service, and rebuild the sun events when the day or the
    // place changed.
    protected function updatePlace(cond as CurrentConditions?, now as Moment) as Void {
        rememberLocation(cond);
        // sun times change with the day and the place, not with the minute
        var today = Time.today().value();
        var sun = mSun;
        if (today != mSunKey || sun == null || sun.size() == 0) {
            buildSunEvents(now);
            mSunKey = today;
        }
    }

    // ---------------------------------------------------------- alert state

    // The state is written to storage by the background service:
    // {"s" => "N" | "Y" | "R", "t" => epoch seconds, optional "k" => what it is}.
    // "s" is the level, "k" names the symbol. Anything missing, malformed
    // or older than its poll interval allows is "unknown".
    protected function alertState() as String {
        var s = mAlertS;
        var age = Time.now().value() - mAlertT;
        if (s.equals("N") && age <= AlertPoll.CALM + ALERT_AGE_SLACK) {
            return s;
        }
        if ((s.equals("Y") || s.equals("R")) && age <= AlertPoll.ACTIVE + ALERT_AGE_SLACK) {
            return s;
        }
        return "U";
    }

    // Result of a background run: 200 with the answer's `t`, or the code it failed
    // with (see AlertService). The early window opened by a notification ends only
    // on an answer the service took at or after that moment: `t` is the service's
    // last upstream check, so an older answer may predate the alert the
    // notification announced. No slack: a watch clock ahead of the service costs
    // one extra poll at most, a slack would accept exactly that stale answer.
    // A failed run keeps the window too; URGENT_HOLD ends it in any case.
    function noteRun(code as Number, t as Number) as Void {
        mRunCode = code;
        mRuns++;
        if (code == 200 && t >= mUrgentAt) {
            mUrgentAt = 0;
        }
    }

    // Reads the stored answer into memory. Storage access is slow, and the state is
    // needed on every update, so it is read at start and when a new answer arrives.
    function loadAlert() as Void {
        var v = Application.Storage.getValue("alert");
        if (v instanceof Dictionary) {
            var s = v["s"];
            var t = v["t"];
            if (s instanceof String && t instanceof Number) {
                var k = v["k"];
                mAlertS = s;
                mAlertT = t;
                mAlertK = k instanceof String ? k : "";
            }
        }
    }

    // Background runs come from one repeating registration whose period follows the
    // state: AlertPoll.CALM while there is no alert, AlertPoll.ACTIVE otherwise. It
    // is registered only when the period has to change (AlertPoll.ensure).
    // Re-registering every minute with a moment, as an earlier version did, kept the
    // watch from ever starting a run (the simulator did not show this). The face sets the period on a minute change and after
    // every background answer; the background run itself shortens it, because at
    // night the face is not drawn for hours (AlertPoll.afterAnswer).
    // `urgent` (a new phone notification) shortens a calm period to ACTIVE
    // until an answer taken after the notification arrives (see noteRun), or for
    // URGENT_HOLD seconds if none does. A failed run or an answer older than the
    // notification keeps the short period: the service may not have seen the
    // alert yet. A new period counts from the last run, so a notification more than
    // 5 minutes after it brings a run at once.
    function scheduleAlertPoll(urgent as Boolean) as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        var now = Time.now().value();
        if (urgent) {
            mUrgentAt = now;
        }
        AlertPoll.ensure(pollPeriod(now));
    }

    // Diagnostic build: minutes since the last background run by the watch clock,
    // negative when that run is stamped in the future (the clock was set back after
    // it, and the platform will not run again until the clock passes it); "--" when
    // there is none.
    protected function diagSinceLast() as String {
        var last = Background.getLastTemporalEventTime();
        if (last == null) {
            return "--";
        }
        var m = (Time.now().value() - last.value()) / 60;
        return (m < -9999 ? -9999 : (m > 9999 ? 9999 : m)).toString();
    }

    // The repeat period the state asks for at `now` (epoch seconds).
    function pollPeriod(now as Number) as Number {
        if (alertState().equals("N") && now - mUrgentAt >= URGENT_HOLD) {
            return AlertPoll.CALM;
        }
        return AlertPoll.ACTIVE;
    }

    // The element is a radar plus a symbol. Level: 0 none, 1 yellow, 2 red; it fills
    // the radar's sector, and a red level also puts the symbol on a lit badge.
    // Symbol: index into the list in alertSymbolId(). Returns level * 100 + symbol.
    protected function alertFrame() as Number {
        if (mDemo) {    // demo build: every frame in turn, yellow then red of each symbol
            var i = (Time.now().value() / DEMO_STEP) % (3 + 2 * (SYM_COUNT - SYM_AIR));
            if (i < 3) {
                return i;
            }
            return (1 + (i - 3) % 2) * 100 + SYM_AIR + (i - 3) / 2;
        }
        var state = alertState();
        if (state.equals("N")) {
            return SYM_CLEAR;
        } else if (state.equals("Y")) {
            return 100 + alertSymbol();
        } else if (state.equals("R")) {
            return 200 + alertSymbol();
        }
        return SYM_OFFLINE;
    }

    // Symbol for the service's "k" field; "!" (SYM_AIR) when it is absent or not known.
    // The names follow SYM_AIR in the same order as alertSymbolId().
    protected function alertSymbol() as Number {
        var i = ["drone", "ballistic", "cruise", "missile", "mig", "strategic", "tactical",
            "bomb", "aa", "shelling", "street", "chemical", "nuclear"].indexOf(mAlertK);
        return i < 0 ? SYM_AIR : SYM_AIR + 1 + i;
    }

    // The round window as one picture from Ivan's round set (tools/src/alert-round):
    // the level is the ring's sector, the symbol sits in the middle. Transparent outside
    // the window's circle. In a demo build it changes on full updates only.
    protected function drawRoundAlert(dc as Dc) as Void {
        var frame = alertFrame();
        if (frame != mRoundFrame || mRoundAlert == null) {
            mRoundAlert = null;     // free the old picture before loading the new one
            mRoundAlert = WatchUi.loadResource(roundAlertId(frame % 100, frame / 100)) as BitmapResource;
            mRoundFrame = frame;
        }
        dc.drawBitmap(mSubX + ROUND_DX, mSubY + ROUND_DY, mRoundAlert);
    }

    // Same symbol order as alertSymbolId().
    protected function roundAlertId(sym as Number, level as Number) as ResourceId {
        var d = Rez.Drawables;
        if (level == 0) {
            if (sym < SYM_AIR) {
                return [d.ROfflineN, d.RClearN, d.RPartialN][sym];
            }
            return d.RAaN;
        }
        if (level == 2) {
            return [d.RAirR, d.RDroneR, d.RBallisticR, d.RCruiseR, d.RMissileR, d.RMigR,
                d.RStrategicR, d.RTacticalR, d.RBombR, d.RAaR, d.RShellingR, d.RStreetR,
                d.RChemicalR, d.RNuclearR][sym - SYM_AIR];
        }
        return [d.RAirY, d.RDroneY, d.RBallisticY, d.RCruiseY, d.RMissileY, d.RMigY,
            d.RStrategicY, d.RTacticalY, d.RBombY, d.RAaY, d.RShellingY, d.RStreetY,
            d.RChemicalY, d.RNuclearY][sym - SYM_AIR];
    }

    // ----------------------------------------------------------- heart rate

    // Live value when the sensor reports one, else the newest history sample.
    // The history is read only when it is needed, at most once a minute.
    protected function currentHr() as Number {
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeartRate != null) {
            return info.currentHeartRate as Number;
        }
        var now = Time.now().value();
        if (now - mHistoryAt >= 60) {
            readLastHistoryHr();
            mHistoryAt = now;
        }
        return mLastHistoryHr;
    }

    // Newest valid sample of the sensor history, used when no live value is offered.
    protected function readLastHistoryHr() as Void {
        mLastHistoryHr = 0;
        if (ActivityMonitor has :getHeartRateHistory) {
            var it = ActivityMonitor.getHeartRateHistory(5, true);
            var s = it.next();
            while (s != null) {
                var hr = s.heartRate;
                if (hr != null && hr != ActivityMonitor.INVALID_HR_SAMPLE && hr > 0) {
                    mLastHistoryHr = hr;
                    return;
                }
                s = it.next();
            }
        }
    }

    // -------------------------------------------------------------- weather

    // Current conditions into mWxTemp and mWxKind, for whichever slot shows them.
    protected function readWeather(cond as CurrentConditions?, now as Moment) as Void {
        var temp = "--";
        var condition = null;
        var night = !isDay(now.value());
        if (cond != null && cond.temperature != null) {
            var t = cond.temperature as Numeric;
            if (System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE) {
                t = t * 9.0 / 5.0 + 32;
            }
            temp = Math.round(t).format("%d") + "°";
        }
        if (cond != null) {
            condition = cond.condition;
        }
        if (Config.DEMO_WEATHER) {      // demo build: ten fixed samples in turn
            var i = (mWxStep % 10) * 3;
            var demo = [
                Weather.CONDITION_CLEAR, 0, 24,             Weather.CONDITION_RAIN, 0, 9,
                Weather.CONDITION_PARTLY_CLOUDY, 1, -3,     Weather.CONDITION_SNOW, 0, -12,
                Weather.CONDITION_THUNDERSTORMS, 0, 31,     Weather.CONDITION_CLEAR, 1, 0,
                Weather.CONDITION_FOG, 0, 5,                Weather.CONDITION_PARTLY_CLOUDY, 0, 17,
                Weather.CONDITION_CLOUDY, 0, -8,            Weather.CONDITION_LIGHT_RAIN, 1, 38
            ];
            condition = demo[i];
            night = demo[i + 1] == 1;
            temp = demo[i + 2].toString() + "°";
        }
        mWxTemp = temp;
        mWxKind = condition == null ? -1 : weatherKind(condition as Number, night);
    }

    protected function weatherKind(c as Number, night as Boolean) as Number {
        switch (c) {
            case Weather.CONDITION_CLEAR:
            case Weather.CONDITION_FAIR:
            case Weather.CONDITION_MOSTLY_CLEAR:
            case Weather.CONDITION_WINDY:
                return night ? 1 : 0;
            case Weather.CONDITION_PARTLY_CLOUDY:
            case Weather.CONDITION_PARTLY_CLEAR:
            case Weather.CONDITION_THIN_CLOUDS:
            case Weather.CONDITION_MOSTLY_CLOUDY:
                return night ? 3 : 2;
            case Weather.CONDITION_RAIN:
            case Weather.CONDITION_LIGHT_RAIN:
            case Weather.CONDITION_HEAVY_RAIN:
            case Weather.CONDITION_SCATTERED_SHOWERS:
            case Weather.CONDITION_UNKNOWN_PRECIPITATION:
            case Weather.CONDITION_LIGHT_SHOWERS:
            case Weather.CONDITION_SHOWERS:
            case Weather.CONDITION_HEAVY_SHOWERS:
            case Weather.CONDITION_CHANCE_OF_SHOWERS:
            case Weather.CONDITION_DRIZZLE:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN:
            case Weather.CONDITION_FREEZING_RAIN:
            case Weather.CONDITION_HURRICANE:
            case Weather.CONDITION_TROPICAL_STORM:
                return 5;
            case Weather.CONDITION_SNOW:
            case Weather.CONDITION_WINTRY_MIX:
            case Weather.CONDITION_HAIL:
            case Weather.CONDITION_LIGHT_SNOW:
            case Weather.CONDITION_HEAVY_SNOW:
            case Weather.CONDITION_LIGHT_RAIN_SNOW:
            case Weather.CONDITION_HEAVY_RAIN_SNOW:
            case Weather.CONDITION_RAIN_SNOW:
            case Weather.CONDITION_ICE:
            case Weather.CONDITION_CHANCE_OF_SNOW:
            case Weather.CONDITION_CHANCE_OF_RAIN_SNOW:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_SNOW:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN_SNOW:
            case Weather.CONDITION_FLURRIES:
            case Weather.CONDITION_SLEET:
            case Weather.CONDITION_ICE_SNOW:
                return 6;
            case Weather.CONDITION_THUNDERSTORMS:
            case Weather.CONDITION_SCATTERED_THUNDERSTORMS:
            case Weather.CONDITION_CHANCE_OF_THUNDERSTORMS:
            case Weather.CONDITION_TORNADO:
            case Weather.CONDITION_SQUALL:
                return 7;
            case Weather.CONDITION_FOG:
            case Weather.CONDITION_HAZY:
            case Weather.CONDITION_MIST:
            case Weather.CONDITION_DUST:
            case Weather.CONDITION_SMOKE:
            case Weather.CONDITION_SAND:
            case Weather.CONDITION_SANDSTORM:
            case Weather.CONDITION_VOLCANIC_ASH:
            case Weather.CONDITION_HAZE:
                return 8;
        }
        return 4;
    }

    // ------------------------------------------------------ place and the sun

    protected function rememberLocation(cond as CurrentConditions?) as Void {
        var loc = null;
        if (cond != null) {
            loc = cond.observationLocationPosition;
        }
        if (loc == null) {
            var info = Activity.getActivityInfo();
            if (info != null) {
                loc = info.currentLocation;
            }
        }
        if (loc == null) {
            var pos = Position.getInfo();
            if (pos != null && pos.accuracy != Position.QUALITY_NOT_AVAILABLE) {
                loc = pos.position;
            }
        }
        if (loc != null) {
            var deg = loc.toDegrees();
            var lat = deg[0].toDouble();
            var lon = deg[1].toDouble();
            // ignore the "no fix" sentinel values
            if (lat >= -90.0 && lat <= 90.0 && lon >= -180.0 && lon <= 180.0 && (lat != 0.0 || lon != 0.0)) {
                var dLat = mLat == null ? 99.0d : lat - (mLat as Double);
                var dLon = mLon == null ? 99.0d : lon - (mLon as Double);
                if (dLat > 0.05 || dLat < -0.05 || dLon > 0.05 || dLon < -0.05) {
                    mLat = lat;
                    mLon = lon;
                    mSunKey = -1;
                    Application.Storage.setValue("lat", lat);
                    Application.Storage.setValue("lon", lon);
                }
            }
        }
    }

    // Collects sunrise/sunset moments for yesterday, today and tomorrow.
    protected function buildSunEvents(now as Moment) as Void {
        var ev = [] as Array<Moment>;
        var day = [] as Array<Boolean>;
        if (mLat != null && mLon != null && (Toybox has :Weather) && (Weather has :getSunrise)) {
            var loc = new Position.Location({
                :latitude => mLat, :longitude => mLon, :format => :degrees });
            for (var d = -1; d <= 1; d++) {
                var when = now.add(new Time.Duration(d * Gregorian.SECONDS_PER_DAY));
                addSunEvent(ev, day, Weather.getSunrise(loc, when), true);
                addSunEvent(ev, day, Weather.getSunset(loc, when), false);
            }
        }
        mSun = ev;
        mSunDay = day;
    }

    // Inserts keeping the list ordered by time (the API does not promise
    // that a day's sunrise precedes its sunset when far from the home zone).
    protected function addSunEvent(ev as Array<Moment>, day as Array<Boolean>, m as Moment?, isRise as Boolean) as Void {
        if (m == null) {
            return;
        }
        var i = ev.size();
        ev.add(m);
        day.add(isRise);
        while (i > 0 && ev[i - 1].greaterThan(m)) {
            ev[i] = ev[i - 1];
            day[i] = day[i - 1];
            i--;
        }
        ev[i] = m;
        day[i] = isRise;
    }

    // Is the sun up at the given epoch second? Defaults to day without data.
    protected function isDay(t as Number) as Boolean {
        var ev = mSun;
        var kind = mSunDay;
        if (ev == null || kind == null || ev.size() == 0) {
            return true;
        }
        var res = !kind[0];
        for (var i = 0; i < ev.size(); i++) {
            if (ev[i].value() <= t) {
                res = kind[i];
            } else {
                break;
            }
        }
        return res;
    }
}
