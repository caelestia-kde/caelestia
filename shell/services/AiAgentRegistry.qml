pragma Singleton

import QtQuick

QtObject {
    id: root

    // Assistant agents declared by plugins through their metadata.json `aiAgents` field:
    // { key, id, name, agent, pluginId }
    property var items: []

    function item(key: string): var {
        return root.items.find(item => item.key === key) ?? null;
    }

    function register(pluginId: string, specs: var): void {
        root.items = root.items.filter(item => item.pluginId !== pluginId)
            .concat(specs.map(spec => Object.assign({}, spec, { pluginId })));
    }

    function unregister(pluginId: string): void {
        if (root.items.some(item => item.pluginId === pluginId))
            root.items = root.items.filter(item => item.pluginId !== pluginId);
    }
}
