import QtQuick
import net.asivery.AppLoad 1.0

Rectangle {
    id: root
    anchors.fill: parent
    color: "white"

    // Must match backend/main.cpp
    readonly property int msgStatus: 1
    readonly property int msgSwitch: 2
    readonly property int msgRestart: 3
    readonly property int msgState: 100
    readonly property int msgError: 101
    readonly property int msgLog: 102

    // The script's status: {cloud, installed (all|some|none), proxy, url, signedIn}
    property var setup: null
    property string error: ""
    property string lastLog: ""
    // The switch asked for, waiting for its second tap ("on", "off" or "")
    property string confirming: ""
    property bool switching: false

    readonly property bool onRmfakecloud: setup !== null && setup.cloud === "rmfakecloud"
    // After an OS update, which removes what's on the root filesystem
    readonly property bool needsRepair: onRmfakecloud && setup.installed !== "all"

    function unloading() {
        backend.terminate()
    }

    AppLoad {
        id: backend
        applicationID: "rmfakecloud-installer"
        onMessageReceived: (type, contents) => {
            if (type === root.msgState) {
                root.setup = JSON.parse(contents)
                root.error = ""
            } else if (type === root.msgError) {
                root.error = contents
                root.switching = false
            } else if (type === root.msgLog) {
                root.lastLog = contents
            }
        }
    }

    function ask(what) {
        if (confirming === what) {
            confirming = ""
            switching = true
            backend.sendMessage(msgSwitch, what)
        } else {
            confirming = what
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 60
        spacing: 36

        Text {
            text: "rmfakecloud installer"
            font.pixelSize: 56
            font.bold: true
        }

        Text {
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: 34
            text: root.setup === null ? "Reading the tablet's setup..."
                : root.onRmfakecloud ? "This tablet syncs with your rmfakecloud server."
                : "This tablet syncs with reMarkable's cloud."
        }

        Grid {
            visible: root.setup !== null
            columns: 2
            columnSpacing: 30
            rowSpacing: 12
            Text { text: "Server"; font.pixelSize: 28; color: "#555555" }
            Text { text: root.setup ? (root.setup.url || "not configured") : ""; font.pixelSize: 28 }
            Text { text: "Set up"; font.pixelSize: 28; color: "#555555" }
            Text {
                font.pixelSize: 28
                text: !root.setup ? "" : root.setup.installed === "all" ? "proxy, hosts and CA"
                    : root.setup.installed === "none" ? "nothing" : "partly"
            }
            Text { text: "Proxy"; font.pixelSize: 28; color: "#555555" }
            Text { text: root.setup ? root.setup.proxy : ""; font.pixelSize: 28 }
            Text { text: "Signed in"; font.pixelSize: 28; color: "#555555" }
            Text {
                font.pixelSize: 28
                text: !root.setup ? "" : root.setup.signedIn ? "yes"
                    : "no: sign in from Settings, under Account"
            }
        }

        Text {
            visible: root.needsRepair
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: 30
            font.bold: true
            text: "An OS update removed the setup: tap Set up again to sync with rmfakecloud again."
        }

        ActionButton {
            visible: root.setup !== null && (!root.onRmfakecloud || root.needsRepair)
            enabled: !root.switching && root.setup !== null && root.setup.url !== ""
            text: root.confirming === "on" ? "Tap again: xochitl restarts"
                : root.needsRepair ? "Set up again" : "Switch to rmfakecloud"
            onClicked: root.ask("on")
        }

        ActionButton {
            visible: root.onRmfakecloud
            enabled: !root.switching
            text: root.confirming === "off" ? "Tap again: xochitl restarts" : "Switch back to reMarkable's cloud"
            onClicked: root.ask("off")
        }

        ActionButton {
            visible: root.onRmfakecloud && !root.needsRepair
            enabled: !root.switching
            text: "Restart the proxy"
            onClicked: backend.sendMessage(root.msgRestart, "")
        }

        Text {
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: 26
            color: "#555555"
            text: root.switching ? "Switching: xochitl restarts in a moment, and this app closes."
                : root.confirming !== "" ? "Switching closes open documents and restarts xochitl. "
                    + "Your documents stay on the tablet and upload to the other cloud. "
                    + "The cloud you leave keeps its copies, and your sign-in to it is kept for when you switch back."
                : ""
        }

        Text {
            visible: root.error !== ""
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: 24
            text: "Error: " + root.error
        }

        Text {
            visible: root.lastLog !== "" && root.confirming === "" && !root.switching
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: 22
            font.family: "monospace"
            color: "#555555"
            text: "Last switch:\n" + root.lastLog.replace(/\x1b\[[0-9;]*m/g, "")
        }
    }
}
