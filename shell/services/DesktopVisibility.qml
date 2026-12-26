pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Port
import qs.services

Singleton {
    id: root

    function interactive(screenName: string): bool {
        if (ContextMenuStore.editMode || WidgetEditor.active)
            return true;
        const vis = Visibilities.screens.get(screenName);
        if (vis?.overview)
            return true;
        return DesktopLayout.controllerFor(screenName)?.renameActive === true;
    }

    function widgetsActive(screenName: string): bool {
        const background = GlobalConfig.forScreen(screenName).background;
        if (!background.onlyRunWidgetsWhenVisible)
            return true;
        return root.interactive(screenName) || !DesktopPort.windows.windowHidesDesktopWidgets(screenName, false);
    }
}
