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
// numbers (steps, heart rate, seconds). What it knows besides drawing (the alert
// answer and its schedule, weather, position, sun, heart rate) is in FaceBase,
// shared with bonoos.
class BioFaceView extends FaceBase {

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
    const DEMO_LINGER = 180;     // demo build: seconds stay long enough for a full cycle
    // Alert polling. The platform allows one background run per 5 minutes, so the
    // budget is kept free for the moment it matters: while there is no alert the
    // watch polls rarely and a new phone notification asks for a run at once.
    // The periods themselves are in AlertPoll (AlertService.mc), shared with the run;
    // the rest of the rule is in FaceBase.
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
    private var mRoundSlot as Number = 0;           // SLOT_*
    private var mTopSlot as Number = 1;

    private var mBuf as BufferedBitmap?;      // cached static layer
    private var mBufMinute as Number = -1;
    private var mFrames as Number = 0;

    private var mAwake as Boolean = true;
    private var mSleepAt as Number = 0;       // epoch seconds of the last doze
    private var mSecondsShown as Boolean = false;
    var mPartialOk as Boolean = true;         // cleared if the power budget is exceeded

    private var mAlertRadar as BitmapResource?;
    private var mAlertSymbol as BitmapResource?;
    private var mPre as Dictionary<ResourceId, BitmapResource>?;   // demo build: all alert pictures
    private var mAlertFrame as Number = -1;   // level * 100 + symbol of the loaded bitmaps
    private var mAlertDrawn as Number = -1;   // frame on the screen (demo partial updates)

    function initialize() {
        FaceBase.initialize();
    }

    function onLayout(dc as Dc) as Void {
        mHeart = WatchUi.loadResource(Rez.Drawables.Heart) as BitmapResource;
        mSteps = WatchUi.loadResource(Rez.Drawables.Steps) as BitmapResource;
        mHourFont = WatchUi.loadResource(Rez.Fonts.Hours) as FontResource;
        mMinFont = WatchUi.loadResource(Rez.Fonts.Minutes) as FontResource;
        mHrFont = WatchUi.loadResource(Rez.Fonts.Hr) as FontResource;
        initData();
        loadSettings();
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
        checkNotifications();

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
            updatePlace(cond, now);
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

}
