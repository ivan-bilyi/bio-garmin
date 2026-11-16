import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class GlyphApp extends Application.AppBase {
    function initialize() { AppBase.initialize(); }
    function getInitialView() { return [ new GlyphView() ]; }
}

// Draws each glyph of the system fonts the face uses at a known origin and prints its advance.
class GlyphView extends WatchUi.WatchFace {
    function initialize() { WatchFace.initialize(); }
    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        var sets = [
            [Graphics.FONT_GLANCE_NUMBER, "0123456789", 0, 17, "glance"],
            [Graphics.FONT_GLANCE_NUMBER, "°-", 150, 17, "glance"],
            [Graphics.FONT_SMALL, "0123456789", 44, 17, "small"],
            [Graphics.FONT_SMALL, "MONTUEWDHF", 84, 17, "small"],
            [Graphics.FONT_SMALL, "RISA ", 124, 17, "small"]
        ];
        for (var s = 0; s < sets.size(); s++) {
            var f = sets[s][0];
            var t = sets[s][1] as String;
            System.println(sets[s][4] + " height " + dc.getFontHeight(f));
            for (var i = 0; i < t.length(); i++) {
                var c = t.substring(i, i + 1);
                dc.drawText(1 + i * (sets[s][3] as Number), sets[s][2] as Number, f, c, Graphics.TEXT_JUSTIFY_LEFT);
                System.println(sets[s][4] + " " + c + " x " + (1 + i * (sets[s][3] as Number)) + " y " + sets[s][2] + " adv " + dc.getTextWidthInPixels(c, f));
            }
        }
    }
}
