import QtQuick
import Quickshell.Io
import qs.services

// The plugin agent behind a provider key, with the models it offers. The agent is a plain
// object; shell/modules/plugins/README.md describes it.
QtObject {
    id: root

    required property string provider
    // Models picked in this chat, by provider.
    property var chosen: ({})

    readonly property var agent: PluginLoader.aiAgent(provider)
    readonly property string model: chosen[provider] || "default"
    // Modes picked in this chat, by provider. Until one is picked the agent only reads.
    property var chosenModes: ({})
    readonly property var modes: agent?.modes ?? ["default"]
    readonly property string mode: modes.includes(chosenModes[provider]) ? chosenModes[provider] : "default"

    // By provider: [{ id, label }].
    property var fetched: ({})
    readonly property var models: fetched[provider] || [{ id: "default", label: "default" }]
    readonly property var modelIds: Array.from(new Set(models.map(m => m.id).concat(model)))

    readonly property Component modelsProcess: Component {
        Process {
            id: proc

            property string provider
            property var agent

            stdout: StdioCollector {
                onStreamFinished: {
                    const models = proc.agent.parseModels(text);
                    // Without a list, the next opening of the panel asks again.
                    root.fetched = Object.assign({}, root.fetched, { [proc.provider]: models.length > 1 ? models : undefined });
                }
            }
            onExited: proc.destroy()
        }
    }

    function modelLabel(id: string): string {
        return models.find(m => m.id === id)?.label ?? id;
    }

    // Asked once per provider: starting one of these command lines can take seconds.
    function fetchModels(): void {
        if (!agent || fetched[provider])
            return;
        fetched = Object.assign({}, fetched, { [provider]: models });
        modelsProcess.createObject(root, { provider, agent, "command": agent.modelsCommand }).running = true;
    }

    onAgentChanged: fetchModels()
}
