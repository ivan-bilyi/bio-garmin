import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// The face's own settings menu, opened from the watch face list ("Customize").
// A sideloaded face gets no phone settings, so this menu is how the slots are set.
// Each item names a slot and shows what it holds; selecting it switches between
// weather and alert. The values are app properties (resources/settings).
module FaceSettings {
    const KEYS = ["RoundSlot", "TopSlot"];
    const LABELS = [Rez.Strings.RoundSlot, Rez.Strings.TopSlot];

    // 0 = weather, 1 = alert; anything unreadable gives the default.
    function get(key as String, dflt as Number) as Number {
        try {
            var v = Application.Properties.getValue(key);
            if (v instanceof Number && (v == 0 || v == 1)) {
                return v;
            }
        } catch (e) {
        }
        return dflt;
    }

    function defaultOf(key as String) as Number {
        return key.equals("TopSlot") ? 1 : 0;
    }

    function valueLabel(v as Number) as String {
        return WatchUi.loadResource(v == 1 ? Rez.Strings.Alert : Rez.Strings.Weather) as String;
    }

    function menu() as WatchUi.Menu2 {
        var m = new WatchUi.Menu2({ :title => Rez.Strings.AppName });
        for (var i = 0; i < KEYS.size(); i++) {
            var key = KEYS[i] as String;
            m.addItem(new WatchUi.MenuItem(LABELS[i] as ResourceId,
                valueLabel(get(key, defaultOf(key))), key, null));
        }
        return m;
    }
}

class FaceSettingsDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var key = item.getId() as String;
        var v = 1 - FaceSettings.get(key, FaceSettings.defaultOf(key));
        Application.Properties.setValue(key, v);
        item.setSubLabel(FaceSettings.valueLabel(v));
        WatchUi.requestUpdate();
    }
}
