import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

// The face's settings menu and what the view makes of the properties.
// Run by tools/test.sh; a build with SLOTS=... fixes the slots and fails this on purpose.
(:test)
function faceSettings(logger as Logger) as Boolean {
    var ok = true;
    var saved = [Application.Properties.getValue("RoundSlot"), Application.Properties.getValue("TopSlot")];
    var app = Application.getApp() as BioFaceApp;
    var view = app.getInitialView()[0] as BioFaceView;
    try {
        // defaults and garbage
        Application.Properties.setValue("RoundSlot", 0);
        Application.Properties.setValue("TopSlot", 1);
        view.loadSettings();
        ok = SettingsCheck.expectSlots(logger, "defaults", view, 0, 1) && ok;
        Application.Properties.setValue("RoundSlot", 7);
        ok = SettingsCheck.expectEq(logger, "unknown value reads as the default", FaceSettings.get("RoundSlot", 0), 0) && ok;
        Application.Properties.setValue("RoundSlot", 0);

        // the menu: two items, each showing what its slot holds
        var menu = FaceSettings.menu();
        var round = menu.getItem(menu.findItemById("RoundSlot")) as WatchUi.MenuItem;
        var top = menu.getItem(menu.findItemById("TopSlot")) as WatchUi.MenuItem;
        ok = SettingsCheck.expectStr(logger, "round sublabel", round.getSubLabel(), "Weather") && ok;
        ok = SettingsCheck.expectStr(logger, "top sublabel", top.getSubLabel(), "Alert") && ok;

        // selecting switches the slot, the label and, through onShow, the view
        var d = new FaceSettingsDelegate();
        d.onSelect(round);
        d.onSelect(top);
        ok = SettingsCheck.expectEq(logger, "round property after select", Application.Properties.getValue("RoundSlot") as Number, 1) && ok;
        ok = SettingsCheck.expectEq(logger, "top property after select", Application.Properties.getValue("TopSlot") as Number, 0) && ok;
        ok = SettingsCheck.expectStr(logger, "round sublabel after select", round.getSubLabel(), "Alert") && ok;
        ok = SettingsCheck.expectStr(logger, "top sublabel after select", top.getSubLabel(), "Weather") && ok;
        view.onShow();
        ok = SettingsCheck.expectSlots(logger, "after the menu", view, 1, 0) && ok;
        d.onSelect(top);
        app.onSettingsChanged();
        ok = SettingsCheck.expectSlots(logger, "phone settings path", view, 1, 1) && ok;
    } finally {
        Application.Properties.setValue("RoundSlot", saved[0] instanceof Number ? saved[0] : 0);
        Application.Properties.setValue("TopSlot", saved[1] instanceof Number ? saved[1] : 1);
    }
    return ok;
}

(:test)
module SettingsCheck {

function expectSlots(logger as Logger, what as String, view as BioFaceView, round as Number, top as Number) as Boolean {
    var s = view.slots();
    return expectEq(logger, what + ", round", s[0], round) && expectEq(logger, what + ", top", s[1], top);
}

function expectEq(logger as Logger, what as String, got as Number, want as Number) as Boolean {
    if (got != want) {
        logger.error(what + ": " + got + ", expected " + want);
        return false;
    }
    logger.debug(what + ": " + got);
    return true;
}

function expectStr(logger as Logger, what as String, got as String or Null, want as String) as Boolean {
    if (got == null || !(got as String).equals(want)) {
        logger.error(what + ": " + got + ", expected " + want);
        return false;
    }
    logger.debug(what + ": " + got);
    return true;
}
}
