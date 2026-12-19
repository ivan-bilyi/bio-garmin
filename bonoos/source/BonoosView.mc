import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;
import Toybox.Weather;

// bonoos: the dark stock Instinct 3 Solar face ("weather and date top-left, battery in the
// ring, sunrise/sunset at the bottom"), recovered from a picture, with our alert in the
// round window and the battery at the bottom in place of sunrise/sunset
// (programs/2026-11-bonoos). What it knows besides drawing is in FaceBase.
//
// Everything that changes at most once a minute (decoration, time, date, temperature,
// battery) is rendered into an off-screen 2-colour bitmap; an update blits it and adds the
// pictures (weather icon, heart, the round window's alert) and the heart rate.
class BonoosView extends FaceBase {

    const SMALL_TOP = 6;         // FONT_SMALL: distance from the draw origin to the 13 px caps
    // Time: four 24 x 52 cells. A custom font's ink lands one row below the y it is given.
    const DIGIT_Y = 71;
    const H1_X = 5;
    const H2_X = 35;
    const M1_X = 69;
    const M2_X = 99;             // drawn in the cut font: the window ends parallel to the diagonal
    // The small numbers (font BonSmall, 15 rows, digits on rows 1..14 of it).
    const WX_CX = 64;            // weather: icon, gap, temperature, centred on the stock group's middle
    const WX_ICON_Y = 6;
    const WX_GAP = 4;
    const TEMP_TOP = 6;          // top row of the temperature's digits
    const DATE_CX = 47;          // the date's middle and the top of its caps
    const DATE_TOP = 33;
    const HEART_X = 140;
    const HEART_Y = 93;
    const HR_CX = 150;           // heart rate, centred under the heart
    const HR_TOP = 118;
    const BATT_CX = 87;          // battery icon and days, centred where sunrise/sunset were
    const BATT_TOP = 151;        // top row of the icon and of the digits ("d" rises one higher)
    const BATT_GAP = 6;

    const FG = Graphics.COLOR_WHITE;
    const BG = Graphics.COLOR_BLACK;

    private var mHours as FontResource?;
    private var mMinutes as FontResource?;
    private var mMinutesCut as FontResource?;
    private var mSmall as FontResource?;
    private var mHeart as BitmapResource?;
    private var mWxIcon as BitmapResource?;
    private var mWxIconId as ResourceId?;
    private var mWxIconX as Number = 0;

    private var mBuf as BufferedBitmap?;      // cached static layer
    private var mBufMinute as Number = -1;
    private var mFrames as Number = 0;

    function initialize() {
        FaceBase.initialize();
    }

    function onLayout(dc as Dc) as Void {
        mHours = WatchUi.loadResource(Rez.Fonts.BonHours) as FontResource;
        mMinutes = WatchUi.loadResource(Rez.Fonts.BonMinutes) as FontResource;
        mMinutesCut = WatchUi.loadResource(Rez.Fonts.BonMinutesCut) as FontResource;
        mSmall = WatchUi.loadResource(Rez.Fonts.BonSmall) as FontResource;
        mHeart = WatchUi.loadResource(Rez.Drawables.BonHeart) as BitmapResource;
        initData();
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
        if (mWxIcon != null) {
            dc.drawBitmap(mWxIconX, WX_ICON_Y, mWxIcon);
        }
        dc.drawBitmap(HEART_X, HEART_Y, mHeart);
        drawRoundAlert(dc);
        checkNotifications();
        var hr = currentHr();
        drawSmall(dc, hr > 0 ? hr.toString() : "--", HR_CX, HR_TOP);
    }

    // The small numbers centred on `cx` by their ink, digits' top at `top`. Every glyph of the
    // font but "d" has 2 blank columns after its ink.
    private function drawSmall(g as Dc, s as String, cx as Number, top as Number) as Void {
        var font = mSmall as FontResource;
        var w = smallInk(g, s);
        g.drawText(cx - w / 2, top - 2, font, s, Graphics.TEXT_JUSTIFY_LEFT);
    }

    private function smallInk(g as Dc, s as String) as Number {
        var w = g.getTextWidthInPixels(s, mSmall as FontResource);
        return s.length() > 0 && s.substring(s.length() - 1, s.length()).equals("d") ? w : w - 2;
    }

    // ----------------------------------------------------------- static layer

    private function renderStatic(g as Dc, clock as System.ClockTime) as Void {
        g.setColor(BG, BG);
        g.clear();
        var now = Time.now();
        var cond = null;
        if (Toybox has :Weather) {
            cond = Weather.getCurrentConditions();
        }
        if (mFrames > 0) {
            updatePlace(cond, now);
        }
        readWeather(cond, now);

        // (the cache has no transparent colour, so text gets a solid background; the
        // decoration goes last, over the text boxes)
        g.setColor(FG, BG);
        drawWeather(g);
        drawDate(g, now);
        drawBattery(g);
        drawTime(g, clock);
        drawDecor(g);
    }

    private function drawDecor(g as Dc) as Void {
        g.setColor(FG, BG);
        var runs = BonoosDecor.RUNS;
        for (var i = 0; i < runs.size(); i++) {
            var v = runs[i];
            var y = (v >> 16) & 0xff;
            var x0 = (v >> 8) & 0xff;
            var x1 = v & 0xff;
            if (((v >> 24) & 1) == 1) {
                for (var x = x0; x <= x1; x += 2) {
                    g.drawPoint(x, y);
                }
            } else {
                g.fillRectangle(x0, y, x1 - x0 + 1, 1);
            }
        }
    }

    private function drawTime(g as Dc, clock as System.ClockTime) as Void {
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        var h = hour.format("%02d");
        var m = clock.min.format("%02d");
        var y = DIGIT_Y - 1;
        g.drawText(H1_X, y, mHours as FontResource, h.substring(0, 1), Graphics.TEXT_JUSTIFY_LEFT);
        g.drawText(H2_X, y, mHours as FontResource, h.substring(1, 2), Graphics.TEXT_JUSTIFY_LEFT);
        g.drawText(M1_X, y, mMinutes as FontResource, m.substring(0, 1), Graphics.TEXT_JUSTIFY_LEFT);
        g.drawText(M2_X, y, mMinutesCut as FontResource, m.substring(1, 2), Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Weekday and day as the stock face has them ("TUE 14"). A diagnostic build shows there
    // the last background run's code, the run count and the minutes since the last run.
    private function drawDate(g as Dc, now as Moment) as Void {
        var text;
        if (Config.DIAG) {
            text = mRunCode.toString() + " " + (mRuns % 100).toString() + " " + diagSinceLast();
        } else {
            var d = Gregorian.info(now, Time.FORMAT_MEDIUM);
            text = (d.day_of_week as String).toUpper() + " " + d.day;
        }
        var w = g.getTextWidthInPixels(text, Graphics.FONT_SMALL);
        g.drawText(DATE_CX - w / 2, DATE_TOP - SMALL_TOP, Graphics.FONT_SMALL, text, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Icon and temperature centred together; the temperature without a degree sign, as on
    // the stock face. The icon is drawn on the live layer.
    private function drawWeather(g as Dc) as Void {
        var temp = mWxTemp;
        if (temp.length() > 1 && temp.substring(temp.length() - 1, temp.length()).equals("°")) {
            temp = temp.substring(0, temp.length() - 1);
        }
        var iconW = 0;
        if (mWxKind >= 0) {
            var d = Rez.Drawables;
            var id = [d.WSClearDay, d.WSClearNight, d.WSPartlyDay, d.WSPartlyNight, d.WSCloudy,
                d.WSRain, d.WSSnow, d.WSThunder, d.WSFog][mWxKind];
            if (mWxIcon == null || id != mWxIconId) {
                mWxIcon = null;
                mWxIcon = WatchUi.loadResource(id) as BitmapResource;
                mWxIconId = id;
            }
            iconW = (mWxIcon as BitmapResource).getWidth();
        } else {
            mWxIcon = null;
            mWxIconId = null;
        }
        var textW = smallInk(g, temp as String);
        var gap = iconW > 0 ? WX_GAP : 0;
        var x0 = WX_CX - (iconW + gap + textW) / 2;
        mWxIconX = x0;
        g.drawText(x0 + iconW + gap, TEMP_TOP - 2, mSmall as FontResource, temp, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // The stock battery icon (22 x 14, traced from the picture) filled by the charge, and the
    // days the watch says it has left.
    private function drawBattery(g as Dc) as Void {
        var stats = System.getSystemStats();
        var text = "--";
        if (stats has :batteryInDays && stats.batteryInDays != null) {
            text = (stats.batteryInDays as Float).toNumber().toString() + "d";
        }
        var textW = smallInk(g, text);
        var x = BATT_CX - (22 + BATT_GAP + textW) / 2;
        var y = BATT_TOP;
        g.fillRectangle(x + 1, y, 17, 1);           // outline, 2 px, rounded corners
        g.fillRectangle(x, y + 1, 19, 1);
        g.fillRectangle(x, y + 2, 2, 10);
        g.fillRectangle(x + 17, y + 2, 2, 10);
        g.fillRectangle(x, y + 12, 19, 1);
        g.fillRectangle(x + 1, y + 13, 17, 1);
        g.fillRectangle(x + 20, y + 4, 2, 6);       // the terminal
        g.fillRectangle(x + 19, y + 5, 1, 4);
        var fill = (13 * stats.battery / 100.0 + 0.5).toNumber();
        if (fill > 13) {
            fill = 13;
        }
        if (fill > 0) {
            g.fillRectangle(x + 3, y + 3, fill, 8);
        }
        g.drawText(x + 22 + BATT_GAP, y - 2, mSmall as FontResource, text, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
