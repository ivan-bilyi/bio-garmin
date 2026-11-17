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

// Recreation of the Instinct 2X stock face with two changes: the bottom row
// shows heart rate and steps as numbers, and the face shows the air-raid alert
// state. Two slots, set in the face's menu (BioFaceSettings.mc), hold either the
// weather or the alert: the round window (stock: weather) and the top block
// above the hours frame (by default the alert).
//
// Coordinates were traced from a photo of the stock face (176 x 176).
// Everything that changes at most once a minute is rendered into an
// off-screen bitmap; a normal update only blits it and adds the live
// numbers (steps, heart rate, seconds).
class BioFaceView extends WatchUi.WatchFace {

    // Distance from a system font's draw origin to the top of its digits.
    const GLANCE_TOP = 7;        // FONT_GLANCE_NUMBER, 18 px digits
    const SMALL_TOP = 6;         // FONT_SMALL, 13 px caps

    // The time column (brackets, digits, hairline, heart) shares the axis x = 37.5.
    const TIME_X = 16;           // left edge of the two 22 px digit cells
    const BAR_MID = 121;         // "now" tick occupies BAR_MID and BAR_MID + 1
    const BAR_HALF = 46;         // bar pixels on each side of the tick
    const BAR_Y = 93;
    const BAR_SEC_PER_PX = 909;  // 12 h over 47.5 px
    const ROW_TOP = 157;         // bottom row: 14 px digits (rows below 174 hide under the bezel)
    const HR_CX = 59;
    const STEPS_ICON_X = 80;
    const STEPS_X = 103;
    const WX_X = 121;            // weather icon: 46 x 22 canvas whose middle is the round window's centre line
    const WX_Y = 7;
    const ROUND_DX = 1;          // the round window's content sits 1 px right and 1 px down from
    const ROUND_DY = 1;          // the nominal box: there it fills the visible disc on the watch
    const TEMP_Y = 36;           // top of the temperature digits (the seconds' font, 18 px)
    const ALERT_X = 32;          // alert icon, top-left corner, 75 x 25
    const ALERT_Y = 5;
    const ALERT_W = 75;
    const ALERT_H = 25;
    const SLOT_WEATHER = 0;      // what a slot holds (app properties RoundSlot, TopSlot)
    const SLOT_ALERT = 1;
    // Weather in the top block: the round window's icon lit on black and the temperature in
    // the seconds' font, centred together in the part of rows 7..28 the bezel and the window's
    // ring leave visible.
    const TOP_WX_Y = 7;
    const TOP_L = 31;            // first and last visible column over those rows
    const TOP_R = 100;
    const TOP_GAP = 5;           // between icon and temperature
    const SYM_OFFLINE = 0;       // alert symbols, see alertSymbolId()
    const SYM_CLEAR = 1;
    const SYM_AIR = 3;           // first symbol that has a level (and a red badge)
    const SYM_COUNT = 17;
    const DEMO_STEP = 5;         // demo build: seconds per frame
    const DEMO_LINGER = 180;     // demo build: seconds stay long enough for a full cycle
    // Alert polling. The platform allows one background run per 5 minutes, so the
    // budget is kept free for the moment it matters: while there is no alert the
    // watch polls rarely and a new phone notification asks for a run at once.
    // The periods themselves are in AlertPoll (AlertService.mc), shared with the run.
    const URGENT_HOLD = 600;     // keep the short period this long after a notification
    const ALERT_AGE_SLACK = 420; // an answer older than its poll interval plus this is "unknown"
    const SECONDS_LINGER = 20;   // seconds stay this long after the watch dozes off

    const FG = Graphics.COLOR_WHITE;
    const BG = Graphics.COLOR_BLACK;

    private var mHeart as BitmapResource?;
    private var mSteps as BitmapResource?;
    private var mHourFont as FontResource?;
    private var mMinFont as FontResource?;
    private var mHrFont as FontResource?;
    private var mSunIcon as BitmapResource?;
    private var mSunIconUp as Boolean?;
    private var mWeatherIcon as BitmapResource?;
    private var mWeatherIconId as ResourceId?;
    private var mWeatherLit as BitmapResource?;     // the same icon lit, for the top block
    private var mWeatherLitId as ResourceId?;
    private var mTopWxX as Number = 0;
    private var mWxTemp as String = "--";           // weather of the last static render
    private var mWxKind as Number = -1;             // index into weatherIds(), -1 = no data
    private var mRoundSlot as Number = 0;           // SLOT_*
    private var mTopSlot as Number = 1;
    private var mSubX as Number = 113;              // the round window's box
    private var mSubY as Number = 0;
    private var mRoundAlert as BitmapResource?;     // round window: the alert picture
    private var mRoundFrame as Number = -1;

    private var mBuf as BufferedBitmap?;      // cached static layer
    private var mBufMinute as Number = -1;
    private var mFrames as Number = 0;
    private var mWxStep as Number = -1;       // weather demo build: current 3-second step

    private var mAwake as Boolean = true;
    private var mSleepAt as Number = 0;       // epoch seconds of the last doze
    private var mSecondsShown as Boolean = false;
    var mPartialOk as Boolean = true;         // cleared if the power budget is exceeded

    private var mLastHistoryHr as Number = 0;
    private var mHistoryAt as Number = 0;     // epoch seconds of the last history read
    private var mAlertS as String = "U";      // last answer of the alert service, cached
    private var mAlertT as Number = 0;        // from storage (see loadAlert)
    private var mUrgentAt as Number = 0;      // when a notification last asked for an early run
    private var mRunCode as Number = 0;       // result of the last background run (0 = none yet)
    private var mRuns as Number = 0;          // background runs since the face started
    private var mAlertK as String = "";       // what the alert is, "" when the service did not say
    private var mSunKey as Number = -1;       // local midnight the sun events were built for
    private var mAlertRadar as BitmapResource?;
    private var mAlertSymbol as BitmapResource?;
    private var mPre as Dictionary<ResourceId, BitmapResource>?;   // demo build: all alert pictures
    private var mAlertFrame as Number = -1;   // level * 100 + symbol of the loaded bitmaps
    private var mAlertDrawn as Number = -1;   // frame on the screen (demo partial updates)
    private var mNotifications as Number = -1;
    private var mDemo as Boolean = false;     // demo build: cycle the alert icons

    private var mLat as Double?;
    private var mLon as Double?;
    private var mSun as Array<Moment>?;       // sorted sun events around now
    private var mSunDay as Array<Boolean>?;   // true = sunrise

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
        mHeart = WatchUi.loadResource(Rez.Drawables.Heart) as BitmapResource;
        mSteps = WatchUi.loadResource(Rez.Drawables.Steps) as BitmapResource;
        mHourFont = WatchUi.loadResource(Rez.Fonts.Hours) as FontResource;
        mMinFont = WatchUi.loadResource(Rez.Fonts.Minutes) as FontResource;
        mHrFont = WatchUi.loadResource(Rez.Fonts.Hr) as FontResource;
        mDemo = Config.DEMO_ALERTS;
        loadAlert();
        loadSettings();
        if (WatchUi has :getSubscreen) {
            var box = WatchUi.getSubscreen();
            if (box != null) {
                mSubX = box.x;
                mSubY = box.y;
            }
        }
        if (mDemo && mTopSlot == SLOT_ALERT) {
            // The demo changes the picture from partial updates, where loading a
            // resource costs seconds and stalls the watch: load every picture now.
            var pre = {} as Dictionary<ResourceId, BitmapResource>;
            var ids = [Rez.Drawables.ARadarNeutral, Rez.Drawables.ARadarYellow, Rez.Drawables.ARadarRed];
            for (var i = 0; i < SYM_COUNT; i++) {
                ids.add(alertSymbolId(i, false));
                if (i >= SYM_AIR) {
                    ids.add(alertSymbolId(i, true));
                }
            }
            for (var i = 0; i < ids.size(); i++) {
                pre[ids[i]] = WatchUi.loadResource(ids[i]) as BitmapResource;
            }
            mPre = pre;
        }
        var lat = Application.Storage.getValue("lat");
        var lon = Application.Storage.getValue("lon");
        if (lat instanceof Double && lon instanceof Double) {
            mLat = lat;
            mLon = lon;
        }
        try {
            var opts = {
                :width => dc.getWidth(), :height => dc.getHeight(),
                :palette => [Graphics.COLOR_BLACK, Graphics.COLOR_WHITE]
            };
            if (Graphics has :createBufferedBitmap) {
                mBuf = Graphics.createBufferedBitmap(opts).get() as BufferedBitmap;
            } else {
                mBuf = new Graphics.BufferedBitmap(opts);
            }
        } catch (e) {
            mBuf = null;    // not enough memory: draw directly every time
        }
    }

    function onUpdate(dc as Dc) as Void {
        dc.clearClip();
        var clock = System.getClockTime();
        var minute = clock.hour * 60 + clock.min;

        var buf = mBuf;
        if (buf == null) {
            renderStatic(dc, clock);
        } else {
            if (Config.DEMO_WEATHER) {      // demo build: a new weather sample every 3 seconds
                var step = Time.now().value() / 3;
                if (step != mWxStep) {
                    mWxStep = step;
                    mBufMinute = -1;
                }
            }
            if (minute != mBufMinute) {
                scheduleAlertPoll(false);
                renderStatic(buf.getDc(), clock);
                // the very first frame skips the slow data so the face shows
                // up quickly; fill it in on the next update
                mBufMinute = mFrames == 0 ? -1 : minute;
            }
            dc.drawBitmap(0, 0, buf);
        }
        if (mFrames == 0) {
            WatchUi.requestUpdate();
        }
        mFrames++;

        // live layer (resource bitmaps cannot be drawn into the 2-colour cache)
        dc.setColor(FG, Graphics.COLOR_TRANSPARENT);
        dc.drawBitmap(30, 158, mHeart);
        dc.drawBitmap(STEPS_ICON_X, 158, mSteps);
        if (mSunIcon != null) {
            dc.drawBitmap(93, 108, mSunIcon);
        }
        if (mRoundSlot == SLOT_WEATHER && mWeatherIcon != null) {
            dc.drawBitmap(WX_X + ROUND_DX, WX_Y + ROUND_DY, mWeatherIcon);
        }
        if (mTopSlot == SLOT_WEATHER && mWeatherLit != null) {
            dc.drawBitmap(mTopWxX, TOP_WX_Y, mWeatherLit);
        }
        if (mTopSlot == SLOT_ALERT) {
            drawAlert(dc);
        }
        if (mRoundSlot == SLOT_ALERT) {
            drawRoundAlert(dc);
        }
        // a new notification on the phone may be the alert app: fetch as soon as allowed
        var notifications = System.getDeviceSettings().notificationCount;
        if (mNotifications >= 0 && notifications > mNotifications) {
            scheduleAlertPoll(true);
        }
        mNotifications = notifications;

        var font = mHrFont as FontResource;
        var hr = currentHr();
        var hrText = hr > 0 ? hr.toString() : "--";
        dc.drawText(HR_CX - (dc.getTextWidthInPixels(hrText, font) - 2) / 2, ROW_TOP, font,
            hrText, Graphics.TEXT_JUSTIFY_LEFT);
        var steps = ActivityMonitor.getInfo().steps;
        var stepsText = steps == null ? "--" : steps.toString();
        if (Config.DIAG) {      // diagnostic build: minutes since the last run instead of steps
            stepsText = diagSinceLast();
        }
        dc.drawText(STEPS_X, ROW_TOP, font, stepsText, Graphics.TEXT_JUSTIFY_LEFT);
        mSecondsShown = secondsVisible();
        if (mSecondsShown) {
            drawSecondsValue(dc, clock.sec);
        }
    }

    // Back from the settings menu, or shown again: the slots may have changed.
    function onShow() as Void {
        loadSettings();
        WatchUi.requestUpdate();
    }

    // Reads the slots (a build with SLOTS=... fixes them, see tools/build.sh), drops the
    // pictures a slot no longer shows and redraws the static layer.
    function loadSettings() as Void {
        mRoundSlot = Config.ROUND_SLOT >= 0 ? Config.ROUND_SLOT : FaceSettings.get("RoundSlot", SLOT_WEATHER);
        mTopSlot = Config.TOP_SLOT >= 0 ? Config.TOP_SLOT : FaceSettings.get("TopSlot", SLOT_ALERT);
        if (Config.DIAG) {
            mTopSlot = SLOT_ALERT;      // the diagnostic numbers live in the top block
        }
        if (mRoundSlot != SLOT_WEATHER) {
            mWeatherIcon = null;
            mWeatherIconId = null;
        }
        if (mTopSlot != SLOT_WEATHER) {
            mWeatherLit = null;
            mWeatherLitId = null;
        }
        if (mRoundSlot != SLOT_ALERT) {
            mRoundAlert = null;
            mRoundFrame = -1;
        }
        if (mTopSlot != SLOT_ALERT) {
            mAlertRadar = null;
            mAlertSymbol = null;
            mAlertFrame = -1;
        }
        mBufMinute = -1;
    }

    // What the slots hold now (read by the unit tests): [round, top].
    function slots() as Array<Number> {
        return [mRoundSlot, mTopSlot];
    }

    function onExitSleep() as Void {
        mAwake = true;
        WatchUi.requestUpdate();
    }

    function onEnterSleep() as Void {
        mAwake = false;
        mSleepAt = Time.now().value();
        WatchUi.requestUpdate();
    }

    // Seconds tick while awake and linger for a while after the watch dozes
    // off (driven by partial updates), then disappear until the next wake-up.
    private function secondsVisible() as Boolean {
        if (mAwake) {
            return true;
        }
        return mPartialOk && (Time.now().value() - mSleepAt) < (mDemo ? DEMO_LINGER : SECONDS_LINGER);
    }

    function onPartialUpdate(dc as Dc) as Void {
        if (!mSecondsShown) {
            return;
        }
        if (mDemo && mTopSlot == SLOT_ALERT && alertFrame() != mAlertDrawn) {
            dc.setClip(ALERT_X, ALERT_Y, ALERT_W, ALERT_H);
            dc.setColor(BG, BG);
            dc.clear();
            drawAlert(dc);
        }
        dc.setClip(80, 64, 22, 20);
        dc.setColor(BG, BG);
        dc.clear();
        if (secondsVisible()) {
            dc.setColor(FG, Graphics.COLOR_TRANSPARENT);
            drawSecondsValue(dc, System.getClockTime().sec);
        } else {
            mSecondsShown = false;
        }
        dc.clearClip();
    }

    private function drawSecondsValue(dc as Dc, sec as Number) as Void {
        dc.drawText(81, 65 - GLANCE_TOP, Graphics.FONT_GLANCE_NUMBER, sec.format("%02d"),
            Graphics.TEXT_JUSTIFY_LEFT);
    }

    // ---------------------------------------------------------- alert state

    // The state is written to storage by the background service:
    // {"s" => "N" | "Y" | "R", "t" => epoch seconds, optional "k" => what it is}.
    // "s" is the level, "k" names the symbol. Anything missing, malformed
    // or older than its poll interval allows is "unknown".
    private function alertState() as String {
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
    private function diagSinceLast() as String {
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
    private function alertFrame() as Number {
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
    private function alertSymbol() as Number {
        var i = ["drone", "ballistic", "cruise", "missile", "mig", "strategic", "tactical",
            "bomb", "aa", "shelling", "street", "chemical", "nuclear"].indexOf(mAlertK);
        return i < 0 ? SYM_AIR : SYM_AIR + 1 + i;
    }

    // Same order as ALERT_SYMBOLS in tools/make_icons.py.
    private function alertSymbolId(sym as Number, badge as Boolean) as ResourceId {
        var d = Rez.Drawables;
        if (badge) {
            return [d.ABAir, d.ABDrone, d.ABBallistic, d.ABCruise, d.ABMissile, d.ABMig,
                d.ABStrategic, d.ABTactical, d.ABBomb, d.ABAa, d.ABShelling, d.ABStreet,
                d.ABChemical, d.ABNuclear][sym - SYM_AIR];
        }
        return [d.ASOffline, d.ASClear, d.ASPartial, d.ASAir, d.ASDrone, d.ASBallistic,
            d.ASCruise, d.ASMissile, d.ASMig, d.ASStrategic, d.ASTactical, d.ASBomb, d.ASAa,
            d.ASShelling, d.ASStreet, d.ASChemical, d.ASNuclear][sym];
    }

    private function drawAlert(dc as Dc) as Void {
        if (Config.DIAG) {      // diagnostic build: last run's code, then the run count
            var font = mHrFont as FontResource;
            dc.drawText(ALERT_X, ALERT_Y + 5, font, mRunCode.toString(), Graphics.TEXT_JUSTIFY_LEFT);
            dc.drawText(ALERT_X + 54, ALERT_Y + 5, font, (mRuns % 100).toString(), Graphics.TEXT_JUSTIFY_LEFT);
            return;
        }
        var frame = alertFrame();
        var level = frame / 100;
        if (frame != mAlertFrame) {
            mAlertRadar = null;     // free the old pair before loading the new one
            mAlertSymbol = null;
            var radar = Rez.Drawables.ARadarNeutral;
            if (level == 1) {
                radar = Rez.Drawables.ARadarYellow;
            } else if (level == 2) {
                radar = Rez.Drawables.ARadarRed;
            }
            var symbol = alertSymbolId(frame % 100, level == 2);
            var pre = mPre;
            if (pre != null) {
                mAlertRadar = pre[radar] as BitmapResource;
                mAlertSymbol = pre[symbol] as BitmapResource;
            } else {
                mAlertRadar = WatchUi.loadResource(radar) as BitmapResource;
                mAlertSymbol = WatchUi.loadResource(symbol) as BitmapResource;
            }
            mAlertFrame = frame;
        }
        dc.drawBitmap(ALERT_X + 2, ALERT_Y, mAlertRadar);
        dc.drawBitmap(ALERT_X + (level == 2 ? 30 : 33), ALERT_Y, mAlertSymbol);
        mAlertDrawn = frame;
    }

    // The round window as one picture from Ivan's round set (tools/src/alert-round):
    // the level is the ring's sector, the symbol sits in the middle. Transparent outside
    // the window's circle. In a demo build it changes on full updates only.
    private function drawRoundAlert(dc as Dc) as Void {
        var frame = alertFrame();
        if (frame != mRoundFrame || mRoundAlert == null) {
            mRoundAlert = null;     // free the old picture before loading the new one
            mRoundAlert = WatchUi.loadResource(roundAlertId(frame % 100, frame / 100)) as BitmapResource;
            mRoundFrame = frame;
        }
        dc.drawBitmap(mSubX + ROUND_DX, mSubY + ROUND_DY, mRoundAlert);
    }

    // Same symbol order as alertSymbolId().
    private function roundAlertId(sym as Number, level as Number) as ResourceId {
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

    // Live value when the sensor reports one, else the newest history sample.
    // The history is read only when it is needed, at most once a minute.
    private function currentHr() as Number {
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

    // ----------------------------------------------------------- static layer

    private function renderStatic(g as Dc, clock as System.ClockTime) as Void {
        g.setColor(BG, BG);
        g.clear();

        var now = Time.now();
        var is24 = System.getDeviceSettings().is24Hour;
        var cond = null;
        if (Toybox has :Weather) {
            cond = Weather.getCurrentConditions();
        }
        if (mFrames > 0) {
            rememberLocation(cond);
            // sun times change with the day and the place, not with the minute
            var today = Time.today().value();
            var sun = mSun;
            if (today != mSunKey || sun == null || sun.size() == 0) {
                buildSunEvents(now);
                mSunKey = today;
            }
        }

        // (the cache has no transparent colour, so text gets a solid background)
        g.setColor(FG, BG);
        drawSunEvent(g, now, is24);
        drawDate(g, now);
        drawTime(g, clock, is24);
        drawSecondsFrame(g);
        drawDayBar(g, now);
        readWeather(cond, now);
        if (mRoundSlot == SLOT_WEATHER) {
            drawSubscreen(g);
        }
        if (mTopSlot == SLOT_WEATHER) {
            drawTopWeather(g);
        }
    }

    private function hspan(g as Dc, xa as Number, xb as Number, y as Number) as Void {
        if (xa > xb) {
            var t = xa;
            xa = xb;
            xb = t;
        }
        g.fillRectangle(xa, y, xb - xa + 1, 1);
    }

    // ------------------------------------------------------------ subscreen

    // Current conditions into mWxTemp and mWxKind, for whichever slot shows them.
    private function readWeather(cond as CurrentConditions?, now as Moment) as Void {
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

    // The round window as the stock face has it: a white disc, icon and temperature in black.
    private function drawSubscreen(g as Dc) as Void {
        var cx = 144;
        var cy = 31;
        var r = 31;
        if (WatchUi has :getSubscreen) {
            var box = WatchUi.getSubscreen();
            if (box != null) {
                cx = box.x + box.width / 2;
                cy = box.y + box.height / 2;
                r = box.width / 2;
            }
        }
        cx += ROUND_DX;
        cy += ROUND_DY;
        g.setColor(FG, FG);
        g.fillCircle(cx, cy, r);
        g.setColor(BG, FG);
        if (mWxKind >= 0) {
            var id = weatherIds(false)[mWxKind];
            if (mWeatherIcon == null || id != mWeatherIconId) {
                mWeatherIcon = WatchUi.loadResource(id) as BitmapResource;
                mWeatherIconId = id;
            }
        } else {
            mWeatherIcon = null;
        }
        // centre the ink on cx + 2, as with the old 21 px font
        var font = Graphics.FONT_GLANCE_NUMBER;
        var lead = glanceLead(mWxTemp);
        var w = g.getTextWidthInPixels(mWxTemp, font) - lead - 1;
        // the text's solid box reaches below the digits and, for a wide value, past the disc
        g.setClip(cx - r, TEMP_Y + ROUND_DY, 2 * r + 1, 18);
        g.drawText(cx + 2 - w / 2 - lead, TEMP_Y + ROUND_DY - GLANCE_TOP, font, mWxTemp,
            Graphics.TEXT_JUSTIFY_LEFT);
        g.clearClip();
        g.setColor(FG, BG);
    }

    // The top block: the window's icon lit on black, and the temperature in the font of the
    // seconds and the sun time (18 px digits) on the icon's bottom row; the two centred by their
    // ink in the visible span. The temperature goes into the cache here, the icon on the live layer.
    private function drawTopWeather(g as Dc) as Void {
        var iconW = 0;
        if (mWxKind >= 0) {
            var id = weatherIds(true)[mWxKind];
            if (mWeatherLit == null || id != mWeatherLitId) {
                mWeatherLit = WatchUi.loadResource(id) as BitmapResource;
                mWeatherLitId = id;
            }
            iconW = (mWeatherLit as BitmapResource).getWidth();
        } else {
            mWeatherLit = null;
        }
        var font = Graphics.FONT_GLANCE_NUMBER;
        var lead = glanceLead(mWxTemp);
        // the text ends in "°" or "-", each with one blank column after its ink
        var textW = g.getTextWidthInPixels(mWxTemp, font) - lead - 1;
        var gap = iconW > 0 ? TOP_GAP : 0;
        var x0 = TOP_L + ((TOP_R - TOP_L + 1) - (iconW + gap + textW)) / 2;
        if (x0 < TOP_L) {
            x0 = TOP_L;
        }
        mTopWxX = x0;
        g.setColor(FG, BG);
        g.drawText(x0 + iconW + gap - lead, TOP_WX_Y + 22 - 18 - GLANCE_TOP, font, mWxTemp,
            Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Blank columns before the ink of the first glyph of `s` in FONT_GLANCE_NUMBER
    // (measured in the simulator: "1" has 3, "4" none, the other digits and "-" one).
    private function glanceLead(s as String) as Number {
        if (s.length() == 0) {
            return 0;
        }
        var c = s.substring(0, 1);
        if (c.equals("1")) {
            return 3;
        }
        return c.equals("4") ? 0 : 1;
    }

    // Icons by kind: clear day, clear night, partly day, partly night, cloudy, rain,
    // snow, thunder, fog. `lit`: the main-screen set for the top block.
    private function weatherIds(lit as Boolean) as Array<ResourceId> {
        var d = Rez.Drawables;
        if (lit) {
            return [d.WLClearDay, d.WLClearNight, d.WLPartlyDay, d.WLPartlyNight, d.WLCloudy,
                d.WLRain, d.WLSnow, d.WLThunder, d.WLFog];
        }
        return [d.WClearDay, d.WClearNight, d.WPartlyDay, d.WPartlyNight, d.WCloudy,
            d.WRain, d.WSnow, d.WThunder, d.WFog];
    }

    private function weatherKind(c as Number, night as Boolean) as Number {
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

    // ----------------------------------------------------------------- time

    private function drawTime(g as Dc, clock as System.ClockTime, is24 as Boolean) as Void {
        var hour = clock.hour;
        if (!is24) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        g.drawText(TIME_X, 46, mHourFont as FontResource, hour.format("%02d"), Graphics.TEXT_JUSTIFY_LEFT);
        g.fillRectangle(15, 94, 46, 1);     // hairline between hours and minutes
        g.drawText(TIME_X, 102, mMinFont as FontResource, clock.min.format("%02d"), Graphics.TEXT_JUSTIFY_LEFT);

        // x = 7 keeps the bottom-left bracket clear of the bezel
        corner(g, 7, 36, 1, 1);
        corner(g, 68, 36, -1, 1);
        corner(g, 7, 152, 1, -1);
        corner(g, 68, 152, -1, -1);
    }

    // 2 px bracket with a cut corner; (x, y) is the outer corner pixel and
    // (sx, sy) point into the frame
    private function corner(g as Dc, x as Number, y as Number, sx as Number, sy as Number) as Void {
        hspan(g, x + 6 * sx, x + 13 * sx, y);
        hspan(g, x + 5 * sx, x + 13 * sx, y + sy);
        for (var k = 0; k < 5; k++) {
            hspan(g, x + (4 - k) * sx, x + (6 - k) * sx, y + (2 + k) * sy);
        }
        for (var k = 7; k < 14; k++) {
            hspan(g, x, x + sx, y + k * sy);
        }
    }

    // -------------------------------------------------------------- seconds

    // Flag plus a frame with a cut top-left corner (heavier left and bottom).
    private function drawSecondsFrame(g as Dc) as Void {
        for (var k = 0; k < 6; k++) {
            hspan(g, 69, 75 - k, 59 + k);
        }
        hspan(g, 79, 105, 61);
        g.fillRectangle(105, 61, 1, 27);
        g.fillRectangle(71, 86, 35, 2);
        g.fillRectangle(71, 69, 2, 19);
        for (var k = 0; k < 7; k++) {
            hspan(g, 72 + k, 73 + k, 68 - k);
        }
    }

    // ------------------------------------------------------- sunrise/sunset

    private function rememberLocation(cond as CurrentConditions?) as Void {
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
    private function buildSunEvents(now as Moment) as Void {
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
    private function addSunEvent(ev as Array<Moment>, day as Array<Boolean>, m as Moment?, isRise as Boolean) as Void {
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
    private function isDay(t as Number) as Boolean {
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

    // 24 h strip centred on now: solid = daylight, half-tone = night, with
    // a 1 px break wherever the state changes and around the "now" tick.
    private function drawDayBar(g as Dc, now as Moment) as Void {
        g.fillRectangle(BAR_MID, BAR_Y - 3, 2, 10);
        var ev = mSun;
        if (ev == null || ev.size() == 0) {
            g.fillRectangle(BAR_MID - 1 - BAR_HALF, BAR_Y + 1, BAR_HALF, 2);
            g.fillRectangle(BAR_MID + 3, BAR_Y + 1, BAR_HALF, 2);
            return;
        }
        var t = now.value();
        for (var side = -1; side <= 1; side += 2) {
            var prev = null as Boolean?;
            var runStart = 0;
            for (var i = 0; i <= BAR_HALF; i++) {
                var d = null as Boolean?;
                if (i < BAR_HALF) {
                    d = isDay(t + side * (i + 2) * BAR_SEC_PER_PX);
                }
                if (prev != null && d != prev) {
                    // run [runStart, i) in steps away from the tick
                    var len = i - runStart - (d == null ? 0 : 1);
                    if (len > 0) {
                        var x0 = side > 0 ? BAR_MID + 3 + runStart : BAR_MID - 1 - runStart - len;
                        if (prev) {
                            g.fillRectangle(x0, BAR_Y, len, 4);
                        } else {
                            // light diagonal half-tone, same as the minute digits
                            for (var x = x0; x < x0 + len; x++) {
                                var ph = x % 3;
                                g.drawPoint(x, BAR_Y + ph);
                                if (ph == 0) {
                                    g.drawPoint(x, BAR_Y + 3);
                                }
                            }
                        }
                    }
                    runStart = i;
                }
                if (prev == null || d != prev) {
                    prev = d;
                }
            }
        }
    }

    private function drawSunEvent(g as Dc, now as Moment, is24 as Boolean) as Void {
        var next = null;
        var up = true;
        var ev = mSun;
        if (ev != null) {
            for (var i = 0; i < ev.size(); i++) {
                if (now.lessThan(ev[i])) {
                    next = ev[i];
                    up = (mSunDay as Array<Boolean>)[i];
                    break;
                }
            }
        }
        if (mSunIcon == null || mSunIconUp != up) {
            mSunIcon = WatchUi.loadResource(up ? Rez.Drawables.Sunrise : Rez.Drawables.Sunset) as BitmapResource;
            mSunIconUp = up;
        }
        var text = "----";
        if (next != null) {
            var t = Gregorian.info(next, Time.FORMAT_SHORT);
            var h = t.hour;
            if (!is24) {
                h = h % 12;
                if (h == 0) {
                    h = 12;
                }
            }
            text = h.format("%02d") + t.min.format("%02d");
        }
        g.drawText(112, 106 - GLANCE_TOP, Graphics.FONT_GLANCE_NUMBER, text, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // ----------------------------------------------------------------- date

    private function drawDate(g as Dc, now as Moment) as Void {
        var d = Gregorian.info(now, Time.FORMAT_MEDIUM);
        var text = (d.day_of_week as String).toUpper() + " " + d.day;
        g.drawText(122, 135 - SMALL_TOP, Graphics.FONT_SMALL, text, Graphics.TEXT_JUSTIFY_CENTER);
        g.fillRectangle(73, 129, 98, 1);    // rule above the date (after the text: its box overlaps)
    }

    // ----------------------------------------------------------- heart rate

    // Newest valid sample of the sensor history, used when no live value is offered.
    private function readLastHistoryHr() as Void {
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
}
