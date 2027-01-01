import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

QuickToggleModel {
    name: Translation.tr("Dark Mode")
    statusText: Appearance.effectiveDark ? Translation.tr("Dark") : Translation.tr("Light")

    toggled: Appearance.effectiveDark
    icon: "contrast"
    
    mainAction: () => {
        if (Appearance.selectBuiltinMode(!Appearance.effectiveDark)) return
        if (Appearance.effectiveDark) {
            Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "light", "--noswitch"]);
        } else {
            Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", "dark", "--noswitch"]);
        }
    }

    tooltipText: Translation.tr("Dark Mode")
}
