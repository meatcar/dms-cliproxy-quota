import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "translations.js" as Tr

PluginSettings {
    id: root
    pluginId: "cliproxyQuota"

    property string lang: (SessionData.locale || Qt.locale().name).split(/[_-]/)[0]
    function tr(key) {
        return Tr.tr(key, lang);
    }

    readonly property string defaultVaultCommand: "secret-tool lookup Title \"cliproxyapi api key\""

    property var liveVariants: []
    property bool migrationChecked: false
    property bool initialSelectionDone: false

    property string editingVariantId: ""
    property int formRefreshInterval: 2
    property bool formUsePiConfig: false
    property bool formShowInstanceLabel: false
    property bool formShowAllGroups: false

    function refreshVariants() {
        var source = (pluginService && typeof pluginService.getPluginVariants === "function")
            ? pluginService.getPluginVariants(pluginId)
            : variants;
        var out = [];
        var list = source || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i])
                out.push(Object.assign({}, list[i]));
        }
        liveVariants = out;
    }

    // One-time migration from legacy single-instance top-level settings into a
    // "Default" instance so existing single-instance users get a single unified list and
    // their existing bare bar widget seamlessly aliases to defaultVariantId.
    function ensureDefaultInstance() {
        refreshVariants();
        if (!pluginService || migrationChecked)
            return;
        migrationChecked = true;
        if (liveVariants.length > 0) {
            if (!loadValue("variantsMigrated", false))
                saveValue("variantsMigrated", true);
            return;
        }
        if (loadValue("variantsMigrated", false))
            return;

        var endpoint = String(loadValue("endpointOverride", "") || "").trim();
        var rawVault = loadValue("vaultCommand", undefined);
        var vault = rawVault === undefined ? defaultVaultCommand : String(rawVault ?? "");
        var config = {
            endpointOverride: endpoint,
            vaultCommand: vault,
            literalKey: String(loadValue("literalKey", "") || ""),
            untrackedProviders: String(loadValue("untrackedProviders", "") || ""),
            pinnedQuotas: String(loadValue("pinnedQuotas", "") || ""),
            refreshInterval: Number(loadValue("refreshInterval", 2)) || 2,
            usePiConfig: endpoint === "",
            showInstanceLabel: false,
            showAllGroups: Boolean(loadValue("showAllGroups", false)),
            focusedProvider: String(loadValue("focusedProvider", "") || ""),
            activeProvider: String(loadValue("activeProvider", "") || "")
        };
        var createdId = createVariant(root.tr("Default"), config);
        saveValue("variantsMigrated", true);
        if (createdId)
            saveValue("defaultVariantId", String(createdId));
        refreshVariants();
    }

    function maybeSelectSingleInstance() {
        if (initialSelectionDone || editingVariantId !== "" || liveVariants.length !== 1)
            return;
        initialSelectionDone = true;
        loadInstanceForEdit(liveVariants[0], false);
    }

    Component.onCompleted: {
        ensureDefaultInstance();
        Qt.callLater(maybeSelectSingleInstance);
    }
    onPluginServiceChanged: {
        ensureDefaultInstance();
        Qt.callLater(maybeSelectSingleInstance);
    }
    onVariantsChanged: refreshVariants()

    Connections {
        target: root.pluginService
        enabled: root.pluginService !== null
        function onPluginDataChanged(changedPluginId) {
            if (changedPluginId === root.pluginId)
                root.refreshVariants();
        }
    }

    function pinSummary(raw) {
        var trimmed = String(raw || "").trim();
        if (trimmed === "")
            return "";
        if (trimmed === "*")
            return root.tr("all pinned");
        var seen = {};
        var count = 0;
        var parts = trimmed.split(",");
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim();
            if (p !== "" && !seen[p]) {
                seen[p] = true;
                count++;
            }
        }
        return count > 0 ? root.tr("%1 pinned").replace("%1", count) : "";
    }

    function resetInstanceForm() {
        editingVariantId = "";
        instanceNameField.text = "";
        instanceEndpointField.text = "";
        instanceVaultField.text = "";
        instanceKeyField.text = "";
        instanceKeyField.passwordVisible = false;
        instanceUntrackedField.text = "";
        instancePinnedQuotasField.text = "";
        formRefreshInterval = 2;
        instanceRefreshSlider.value = formRefreshInterval;
        formUsePiConfig = false;
        formShowInstanceLabel = false;
        formShowAllGroups = false;
    }

    function startNewInstance() {
        initialSelectionDone = true;
        resetInstanceForm();
        Qt.callLater(() => {
            root.ensureItemVisible(instanceFormCard);
            instanceNameField.forceActiveFocus();
        });
    }

    function loadInstanceForEdit(variant, scrollToForm) {
        if (!variant)
            return;
        initialSelectionDone = true;
        editingVariantId = String(variant.id || "");
        instanceNameField.text = String(variant.name || "");
        instanceEndpointField.text = String(variant.endpointOverride || "");
        instanceVaultField.text = String(variant.vaultCommand ?? "");
        instanceKeyField.text = String(variant.literalKey || "");
        instanceKeyField.passwordVisible = false;
        instanceUntrackedField.text = String(variant.untrackedProviders || "");
        instancePinnedQuotasField.text = String(variant.pinnedQuotas || "");
        formRefreshInterval = Number(variant.refreshInterval) || 2;
        instanceRefreshSlider.value = formRefreshInterval;
        formUsePiConfig = Boolean(variant.usePiConfig);
        formShowInstanceLabel = Boolean(variant.showInstanceLabel);
        formShowAllGroups = Boolean(variant.showAllGroups);
        if (scrollToForm !== false)
            Qt.callLater(() => root.ensureItemVisible(instanceFormCard));
    }

    function saveInstanceForm() {
        var name = instanceNameField.text.trim();
        if (name === "") {
            ToastService.showError(root.tr("Please enter an instance name"));
            return;
        }
        var config = {
            endpointOverride: instanceEndpointField.text.trim(),
            vaultCommand: instanceVaultField.text,
            literalKey: instanceKeyField.text,
            untrackedProviders: instanceUntrackedField.text,
            pinnedQuotas: instancePinnedQuotasField.text,
            refreshInterval: formRefreshInterval,
            usePiConfig: formUsePiConfig,
            showInstanceLabel: formShowInstanceLabel,
            showAllGroups: formShowAllGroups
        };
        if (editingVariantId !== "") {
            config.name = name;
            updateVariant(editingVariantId, config);
            refreshVariants();
            ToastService.showInfo(root.tr("Instance updated: %1").replace("%1", name));
        } else {
            createVariant(name, config);
            refreshVariants();
            ToastService.showInfo(root.tr("Instance created: %1").replace("%1", name));
        }
        resetInstanceForm();
    }

    function deleteInstance(removedId, removedName) {
        if (root.editingVariantId === removedId)
            root.resetInstanceForm();
        root.removeVariant(removedId);
        root.refreshVariants();
        if (root.liveVariants.length === 0 && root.loadValue("defaultVariantId", ""))
            root.saveValue("defaultVariantId", "");
        ToastService.showInfo(root.tr("Instance removed: %1").replace("%1", removedName));
    }

    StyledText {
        width: parent.width
        text: "CLIProxyAPI Quota Settings"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.Bold
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: root.tr("Configure one or more CLIProxyAPI servers. Each instance appears as its own widget in Bar Settings → Add Widget (CLIProxyAPI Quota - <name>).")
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    Row {
        width: parent.width
        spacing: Theme.spacingS

        StyledText {
            width: parent.width - newInstanceBtn.width - Theme.spacingS
            anchors.verticalCenter: parent.verticalCenter
            text: root.tr("Instances")
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Bold
            color: Theme.surfaceText
        }

        DButton {
            id: newInstanceBtn
            anchors.verticalCenter: parent.verticalCenter
            variant: "outlined"
            text: root.tr("New Instance")
            iconName: "add"
            onClicked: root.startNewInstance()
        }
    }

    StyledRect {
        width: parent.width
        height: instancesListColumn.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.chipSurface

        Column {
            id: instancesListColumn
            anchors.fill: parent
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingS

            StyledText {
                visible: root.liveVariants.length === 0
                width: parent.width
                text: root.tr("No instances configured yet")
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
            }

            Repeater {
                model: root.liveVariants.length

                delegate: StyledRect {
                    id: instanceItem
                    required property int index
                    readonly property var item: root.liveVariants[index] || ({})
                    readonly property bool editing: root.editingVariantId !== "" && root.editingVariantId === String(item.id || "")
                    readonly property string pinsLabel: root.pinSummary(item.pinnedQuotas)

                    width: instancesListColumn.width
                    height: instanceRow.implicitHeight + Theme.spacingS * 2
                    radius: Theme.cornerRadius
                    color: editing ? Theme.withAlpha(Theme.primary, 0.12) : Theme.chipSurfaceNested
                    border.width: editing ? 1 : 0
                    border.color: Theme.primary

                    Row {
                        id: instanceRow
                        anchors.fill: parent
                        anchors.margins: Theme.spacingS
                        spacing: Theme.spacingS

                        Column {
                            width: parent.width - instanceActions.width - Theme.spacingS
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            StyledText {
                                width: parent.width
                                text: instanceItem.item.name || ""
                                elide: Text.ElideRight
                                font.pixelSize: Theme.fontSizeMedium
                                font.weight: Font.Medium
                                color: Theme.surfaceText
                            }

                            StyledText {
                                width: parent.width
                                text: (instanceItem.item.endpointOverride
                                        || (instanceItem.item.usePiConfig ? root.tr("pi config") : root.tr("No endpoint")))
                                    + " · " + (Number(instanceItem.item.refreshInterval) || 2) + " min"
                                    + (instanceItem.pinsLabel !== "" ? " · " + instanceItem.pinsLabel : "")
                                elide: Text.ElideRight
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.surfaceVariantText
                            }
                        }

                        Row {
                            id: instanceActions
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.spacingXS

                            DActionButton {
                                iconName: "edit"
                                buttonSize: 32
                                tooltipText: root.tr("Edit")
                                iconColor: Theme.surfaceText
                                onClicked: root.loadInstanceForEdit(instanceItem.item, true)
                            }

                            DActionButton {
                                iconName: "delete"
                                buttonSize: 32
                                tooltipText: root.tr("Delete")
                                iconColor: Theme.error
                                onClicked: root.deleteInstance(String(instanceItem.item.id || ""), String(instanceItem.item.name || ""))
                            }
                        }
                    }

                    MouseArea {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width - instanceActions.width - Theme.spacingS * 2
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.loadInstanceForEdit(instanceItem.item, true)
                    }
                }
            }
        }
    }

    StyledRect {
        id: instanceFormCard
        width: parent.width
        height: instanceFormColumn.implicitHeight + Theme.spacingL * 2
        radius: Theme.cornerRadius
        color: Theme.chipSurface

        Column {
            id: instanceFormColumn
            anchors.fill: parent
            anchors.margins: Theme.spacingL
            spacing: Theme.spacingM

            StyledText {
                width: parent.width
                text: root.editingVariantId !== "" ? root.tr("Edit Instance") : root.tr("Add Instance")
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.Medium
                color: Theme.surfaceText
            }

            Column {
                width: parent.width
                spacing: Theme.spacingXS

                StyledText {
                    text: root.tr("Instance Name")
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                }

                DTextField {
                    id: instanceNameField
                    width: parent.width
                    placeholderText: root.tr("Work")
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingXS

                StyledText {
                    text: root.tr("Endpoint URL")
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                }

                StyledText {
                    width: parent.width
                    text: root.tr("CLIProxyAPI server URL. Any path is stripped to the origin, so pasting an /v1 base works.")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    wrapMode: Text.WordWrap
                }

                DTextField {
                    id: instanceEndpointField
                    width: parent.width
                    placeholderText: "https://your-proxy.example.com"
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingXS

                StyledText {
                    text: root.tr("Vault Lookup Command")
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                }

                StyledText {
                    width: parent.width
                    text: root.tr("Leave empty to skip the vault for this instance, or enter a lookup command for this server's key.")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    wrapMode: Text.WordWrap
                }

                DTextField {
                    id: instanceVaultField
                    width: parent.width
                    text: ""
                    placeholderText: root.defaultVaultCommand
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingXS

                StyledText {
                    text: root.tr("API Key (literal)")
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                }

                DTextField {
                    id: instanceKeyField
                    width: parent.width
                    echoMode: TextInput.Password
                    showPasswordToggle: true
                    placeholderText: ""
                }
            }

            DToggle {
                width: parent.width
                text: root.tr("Use pi's CLIProxyAPI config")
                description: root.tr("Fall back to ~/.pi/agent/pi-cliproxyapi/config.json when Endpoint URL or key is empty. Keep off for separate servers.")
                checked: root.formUsePiConfig
                onToggled: isChecked => {
                    root.formUsePiConfig = isChecked;
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingXS

                StyledText {
                    text: root.tr("Untracked Providers")
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                }

                DTextField {
                    id: instanceUntrackedField
                    width: parent.width
                    placeholderText: "provider-one, provider-two"
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingXS

                StyledText {
                    text: root.tr("Pinned Quotas")
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                }

                StyledText {
                    width: parent.width
                    text: root.tr("Comma-separated specs to pin in the taskbar pill: provider, provider/group, or provider/account/group. Use * for all providers, or leave empty to follow the focused provider. Also toggled from the popout.")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    wrapMode: Text.WordWrap
                }

                DTextField {
                    id: instancePinnedQuotasField
                    width: parent.width
                    placeholderText: "* or provider-one, provider-two/group-id"
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingXS

                StyledText {
                    text: root.tr("Refresh Interval")
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                }

                DSlider {
                    id: instanceRefreshSlider
                    width: parent.width
                    upDownKeysStep: false
                    wheelEnabled: false
                    value: root.formRefreshInterval
                    minimum: 1
                    maximum: 30
                    unit: "min"
                    startIcon: "schedule"
                    onSliderValueChanged: newValue => {
                        root.formRefreshInterval = newValue;
                    }
                }
            }

            DToggle {
                width: parent.width
                text: root.tr("Show instance label in bar")
                description: root.tr("Display this instance's name beside its quota in the taskbar pill.")
                checked: root.formShowInstanceLabel
                onToggled: isChecked => {
                    root.formShowInstanceLabel = isChecked;
                }
            }

            DToggle {
                width: parent.width
                text: root.tr("Show all quota groups in bar")
                description: root.tr("Show a ring and percentage for each quota group of each provider in the taskbar pill instead of only the lowest group.")
                checked: root.formShowAllGroups
                onToggled: isChecked => {
                    root.formShowAllGroups = isChecked;
                }
            }

            Row {
                spacing: Theme.spacingS

                DButton {
                    text: root.editingVariantId !== "" ? root.tr("Save Changes") : root.tr("Add Instance")
                    iconName: root.editingVariantId !== "" ? "check" : "add"
                    onClicked: root.saveInstanceForm()
                }

                DButton {
                    visible: root.editingVariantId !== ""
                    variant: "outlined"
                    text: root.tr("Cancel")
                    onClicked: root.resetInstanceForm()
                }
            }
        }
    }
}
