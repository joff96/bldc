// ebike_ui.qml - app page for the e-bike script (v21)
// Stored on the VESC, shown as an extra tab in VESC Tool when connected.
//
// Live numbers come from the normal realtime values. The script is only asked or told something while the
// bike stands still, as every REPL command pauses the script for a moment.
import QtQuick 2.7
import QtQuick.Controls 2.0
import QtQuick.Layouts 1.3
import Vedder.vesc.commands 1.0
import Vedder.vesc.utility 1.0

Item {
    id: ui
    property string tabTitle: "E-bike"
    property Commands mCommands: VescIf.commands()

    property real erpmPerKmh: 177.526
    property real kmh: 0
    property real motorA: 0
    property real batteryV: 0
    property real batteryA: 0
    property real escTemp: 0

    property double lastValues: 0       // Time of the last realtime values, ms
    property double movedAt: 0          // Last time the bike was not standing still
    property bool fresh: false
    property bool stopped: false

    property int abs: -1                // -1 not known, 0 off, 1 on. Only ever set by an answer from the script
    // How the brake comes back after a slip: solo-share, small-share, regrip-share, grip-build-s
    property var levels: [
        { name: "Cautious", v: [0.8, 0.5, 0.35, 3.5] },
        { name: "Normal", v: [0.9, 0.6, 0.45, 2.5] },
        { name: "Firmer", v: [0.92, 0.67, 0.52, 2.0] },
        { name: "Aggressive", v: [0.95, 0.75, 0.6, 1.5] }
    ]
    property int level: -1              // -1 not known, -2 other values. Only set by an answer from the script
    // Settings of the script. v = value in the page, not sent yet when it differs from "have"
    property var params: [
        { name: "Coasting current, fixed part", id: "coast-a", unit: "A", min: 0, max: 2, step: 0.05, dec: 2, def: 0.6 },
        { name: "Coasting current, extra with speed", id: "coast-a-k", unit: "A per 1000 ERPM", min: 0, max: 0.5, step: 0.01, dec: 2, def: 0.15 },
        { name: "Throttle softness at the start", id: "drive-soft", unit: "0 = linear", min: 0, max: 1, step: 0.05, dec: 2, def: 0.3 },
        { name: "Battery current, full throttle", id: "drive-batt-a", unit: "A", min: 5, max: 30, step: 1, dec: 0, def: 20 },
        { name: "Throttle, time to full", id: "drive-ramp-s", unit: "s", min: 0.1, max: 1.5, step: 0.05, dec: 2, def: 0.3 },
        { name: "Brake, time to full (ABS on)", id: "brake-ramp-s", unit: "s", min: 0.1, max: 1.5, step: 0.05, dec: 2, def: 0.4 },
        { name: "Firmness of the last metre", id: "stop-gain", unit: "A per ERPM", min: 0.05, max: 0.3, step: 0.01, dec: 2, def: 0.15 }
    ]
    property var have: []               // As answered by the script
    property var want: []               // As shown in the page
    property bool edited: false
    property int cfw: -1                // 1 = e-bike firmware, 0 = standard, -1 not known
    property bool saved: false          // Settings are stored in the VESC
    property var slipIds: ["solo-share", "small-share", "regrip-share", "grip-build-s"]

    // Checks for finding faults. All of them only read
    property var checks: [
        { name: "Ride totals", code: "(hall-report)" },
        { name: "Last release: bike, wheel ERPM, A | lowest, single, grip, count", code: "(print (list \"last-slip\" last-slip slip-low solo grip slips))" },
        { name: "Slip sensor: Hall, backup, in use, missed", code: "(print (list \"speeds\" (if has-hall (get-rpm-hall)) cyc-avg (get-rpm) (get-rpm-fast) hall-on hall-fit (if has-hall (get-hall-steps))))" },
        { name: "Levers: volts, readings, throttle armed", code: "(print (list \"levers\" (get-adc 0) (get-adc 1) (get-adc-decoded 0) (get-adc-decoded 1) armed braking))" },
        { name: "Brake: ABS, amps, hill, locked", code: "(print (list \"brake\" abs-on brake-a load-a grip hill hill-p hills lock-m locks (brake-top)))" },
        { name: "Coasting and wheel in the air", code: "(print (list \"coast\" coast-a coast-a-k drive-a \"air\" air airs air-n air-s air-drop))" },
        { name: "Script: seconds since its last loop", code: "(print (list \"script\" (secs-since t-last)))" },
        { name: "Script memory", code: ":info" },
        { name: "VESC current limits", code: "(print (list \"limits\" (conf-get 'l-current-max) (conf-get 'l-current-min) (conf-get 'l-in-current-max) (conf-get 'l-in-current-min) (conf-get 'l-abs-current-max) (conf-get 'l-max-duty)))" },
        { name: "Motor: R, R in use, flux, L", code: "(print (list \"motor\" (conf-get 'foc-motor-r) motor-r (conf-get 'foc-motor-flux-linkage) (conf-get 'foc-motor-l) (conf-get 'foc-sl-erpm-start) (conf-get 'foc-sl-erpm)))" },
        { name: "Hall table", code: "(print (list \"table\" (conf-get 'foc-hall-t0) (conf-get 'foc-hall-t1) (conf-get 'foc-hall-t2) (conf-get 'foc-hall-t3) (conf-get 'foc-hall-t4) (conf-get 'foc-hall-t5) (conf-get 'foc-hall-t6) (conf-get 'foc-hall-t7)))" },
        { name: "Fault, temperatures, voltage", code: "(print (list \"state\" (get-fault) (get-temp-fet) (get-temp-mot) (get-vin) (get-current-in)))" },
        { name: "Odometer and trip", code: "(print (list \"odo\" (str-from-n (sysinfo 'odometer) \"%d\") (get-dist) (get-dist-abs) saved-dist))" },
        { name: "Firmware", code: "(print (list \"firmware\" (sysinfo 'fw-ver) (sysinfo 'hw-name) (sysinfo 'git-hash) has-hall has-log))" }
    ]
    property var queue: []              // Checks still to send
    property int checkTries: 0
    property string debugLog: ""
    property bool showSettings: false
    property bool showDebug: false
    property bool saving: false

    property bool waiting: false
    property int tries: 0
    property string pending: ""         // Command that waits for an answer
    property string message: ""

    property string releases: "-"
    property string hills: "-"
    property string airs: "-"
    property string method: "-"

    property color cText: Utility.getAppHexColor("lightText")
    property color cDim: Utility.getAppHexColor("disabledText")
    property color cAccent: Utility.getAppHexColor("lightAccent")
    property color cBox: Utility.getAppHexColor("darkBackground")
    property color cRed: "#e5534b"

    anchors.fill: parent

    function now() { return new Date().getTime() }

    function ids() { return params.map(function(p) { return p.id }) }

    // The answer has the state in it, so the page shows what the script really uses.
    // lock-gain only exists in v21, so an older script gives no answer
    function ask(change) {
        if (!stopped || waiting || queue.length > 0) return
        pending = "(progn " + change + "(print (list \"ui21\" (if (and abs-on lock-gain) 1 0) (if (eq (eeprom-read-i 40) 21) 1 0) (if has-hall 1 0) " +
            ids().concat(slipIds).join(" ") + ")))"
        tries = 0
        waiting = true
        send()
    }

    function setLevel(i) {
        var v = levels[i].v
        ask("(setq solo-share " + v[0] + ") (setq small-share " + v[1] + ") (setq regrip-share " + v[2] +
            ") (setq grip-build-s " + v[3].toFixed(1) + ") ")
    }

    function apply() {
        var c = ""
        for (var i = 0; i < params.length; i++)
            if (want[i] !== have[i]) c += "(setq " + params[i].id + " " + want[i].toFixed(Math.max(params[i].dec, 1)) + ") "
        ask(c)
    }

    // 40 = marker, 41 on = values. The marker goes last, so a half finished save is never used
    function save() {
        if (!stopped || waiting || queue.length > 0) return
        var c = "(progn (eeprom-store-i 40 0)"
        ids().concat(slipIds).forEach(function(n, i) { c += "(eeprom-store-f " + (41 + i) + " " + n + ")" })
        pending = c + "(eeprom-store-i 40 21)(print \"ui-saved\"))"
        tries = 0
        waiting = true
        saving = true
        send()
    }

    // Back to the values in the script file, and nothing stored any more
    function defaults() {
        var c = "(eeprom-store-i 40 0) "
        params.forEach(function(p) { c += "(setq " + p.id + " " + p.def.toFixed(2) + ") " })
        slipIds.forEach(function(n, i) { c += "(setq " + n + " " + levels[1].v[i].toFixed(2) + ") " })
        // Too long for one command together with the reading back
        if (!stopped || waiting || queue.length > 0) return
        pending = "(progn " + c + "(print \"ui-saved\"))"
        tries = 0
        waiting = true
        saving = true
        send()
    }

    function change(i, d) {
        var p = params[i], w = want.slice()
        w[i] = Number(Math.min(p.max, Math.max(p.min, w[i] + d * p.step)).toFixed(p.dec))
        want = w
        edited = w.some(function(x, j) { return x !== have[j] })
    }

    // Coasting current at a speed, as the script works it out
    function coastAt(k) { return want.length ? (want[0] + want[1] * k * erpmPerKmh / 1000).toFixed(2) : "-" }

    function runChecks(list) {
        if (!stopped || waiting || queue.length > 0) return
        debugLog = ""
        queue = list
        nextCheck()
    }

    function nextCheck() {
        if (queue.length === 0) return
        if (!stopped) { queue = []; debugLog += "Stopped: the bike moved\n"; return }
        if (checkTries === 0) debugLog += "# " + queue[0].name + "\n"
        checkTries++
        mCommands.lispSendReplCmd(queue[0].code)
        gapTimer.stop()
        queueTimer.restart()
    }

    function findLevel(v) {
        for (var i = 0; i < levels.length; i++) {
            var same = true
            for (var j = 0; j < 4; j++) if (Math.abs(levels[i].v[j] - v[j]) > 0.004) same = false
            if (same) return i
        }
        return -2
    }

    function send() {
        if (!stopped) { giveUp("Not changed: the bike moved. Stop and try again."); return }
        tries++
        mCommands.lispSendReplCmd(pending)
        answerTimer.restart()
    }

    function giveUp(text) {
        waiting = false
        saving = false
        abs = -1
        level = -1
        answerTimer.stop()
        message = text
    }

    function readLine(str) {
        if (str.indexOf("ui-saved") >= 0) {     // Now read back what is there
            if (waiting && saving) { waiting = false; saving = false; answerTimer.stop(); readBack.restart() }
            return
        }
        if (str.indexOf("\"ui21\"") >= 0) {
            // Numbers look like 0.150000f32
            var n = str.replace(/[()]/g, "").trim().split(/\s+/).slice(1).map(function(x) { return parseFloat(x) })
            if (n.length !== 3 + params.length + slipIds.length || n.some(function(x) { return isNaN(x) })) return
            abs = n[0]
            saved = n[1] === 1
            cfw = n[2]
            have = params.map(function(p, i) { return Number(n[3 + i].toFixed(p.dec)) })
            want = have.slice()
            edited = false
            level = findLevel(n.slice(3 + params.length))
            waiting = false
            answerTimer.stop()
            message = ""
            return
        }
        // "> t" ends each answer
        if (str.trim().charAt(0) === ">") {
            if (queue.length > 0 && queueTimer.running) {
                queueTimer.stop()
                checkTries = 0
                queue = queue.slice(1)
                gapTimer.restart()
            }
            return
        }
        debugLog = (debugLog + str.trim() + "\n").slice(-6000)
        var m = str.match(/"brake releases" (\d+)/)
        if (m) releases = m[1]
        m = str.match(/"air" (\d+) "locks"/)
        if (m) airs = m[1]
        m = str.match(/"hills" (\d+)/)
        if (m) hills = m[1]
        m = str.match(/"used" "(\w+)"/)
        if (m) method = m[1]
        if (str.indexOf("ebike_v") >= 0 && str.indexOf("running") >= 0) {   // Script restarted
            abs = -1
            level = -1
            releases = "-"
            hills = "-"
            airs = "-"
        }
    }

    Connections {
        target: mCommands
        function onValuesReceived(values, mask) {
            kmh = Math.abs(values.rpm) / erpmPerKmh
            motorA = values.iq
            batteryV = values.v_in
            batteryA = values.current_in
            escTemp = values.temp_mos
            lastValues = now()
            fresh = true
            if (kmh > 0.5) movedAt = lastValues
            stopped = lastValues - movedAt > 1000
        }
        function onLispPrintReceived(str) { readLine(str) }
    }

    Component.onCompleted: movedAt = now()

    Timer {
        interval: 200; running: true; repeat: true
        onTriggered: {
            var age = now() - lastValues
            if (age > 1500) { fresh = false; stopped = false }
            // The app asks for these itself while logging. Then nothing more is needed
            if (age > 180 && VescIf.isPortConnected()) mCommands.getValues()
        }
    }

    // Find out the state when it is not known, at most every 3 s
    Timer {
        interval: 3000; running: true; repeat: true
        onTriggered: if (abs < 0 && stopped && !waiting) ask("")
    }

    Timer {
        id: answerTimer
        interval: saving ? 4000 : 900       // The VESC ignores commands within half a second of the last one
        onTriggered: tries < 3 ? send() : giveUp("No answer from the script. Is v21 running?")
    }

    Timer { id: readBack; interval: 700; onTriggered: ask("") }
    Timer {
        id: queueTimer      // No answer: try again, some commands get lost
        interval: 1500
        onTriggered: {
            var info = queue.length > 0 && queue[0].code.charAt(0) === ":"  // These do not end with "> t"
            if (info || checkTries >= 3) { if (!info) debugLog += "(no answer)\n"; checkTries = 0; queue = queue.slice(1) }
            nextCheck()
        }
    }
    Timer { id: gapTimer; interval: 700; onTriggered: nextCheck() }

    component Btn: Button {
        id: btn
        property bool on: false
        implicitHeight: 48
        background: Rectangle { radius: 8; color: btn.on ? "#257de0" : btn.down ? "#666666" : "#4a4a4a"; opacity: btn.enabled || btn.on ? 1 : 0.4 }
        contentItem: Text {
            text: btn.text; color: cText; opacity: btn.enabled || btn.on ? 1 : 0.5; font.pixelSize: 16
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
    }

    component Tile: Rectangle {
        property string name: ""
        property string value: ""
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 74
        radius: 8
        color: cBox
        Column {
            anchors.centerIn: parent
            spacing: 2
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: value; color: cText; font.pixelSize: 24; font.bold: true }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: name; color: cDim; font.pixelSize: 13 }
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.height + 24
        clip: true

        ColumnLayout {
            id: col
            x: 12; y: 12
            width: parent.width - 24
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                visible: abs === 0
                implicitHeight: 48
                radius: 8
                color: cRed
                Text { anchors.centerIn: parent; text: "ABS IS OFF - the rear wheel can lock"; color: "white"; font.pixelSize: 17; font.bold: true }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: fresh ? kmh.toFixed(0) : "--"
                color: cText
                font.pixelSize: 96
                font.bold: true
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: -16
                text: "km/h"
                color: cDim
                font.pixelSize: 16
            }

            // Motor current: brake to the left, throttle to the right
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 34
                radius: 8
                color: cBox
                clip: true
                Rectangle {
                    property real part: Math.min(Math.abs(motorA) / 90, 1) * parent.width / 2
                    height: parent.height
                    width: fresh ? part : 0
                    x: motorA < 0 ? parent.width / 2 - width : parent.width / 2
                    color: motorA < 0 ? "#f47230" : cAccent
                }
                Rectangle { x: parent.width / 2 - 1; width: 2; height: parent.height; color: cDim }
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: !fresh ? "No data" : motorA < -1 ? "Brake " + (-motorA).toFixed(0) + " A" : motorA > 1 ? "Drive " + motorA.toFixed(0) + " A" : "Motor 0 A"
                color: cText
                font.pixelSize: 17
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: absCol.height + 24
                radius: 8
                color: cBox
                ColumnLayout {
                    id: absCol
                    x: 14; y: 12
                    width: parent.width - 28
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "ABS " + (waiting ? "..." : abs === 1 ? "on" : abs === 0 ? "off" : "?")
                            color: cText
                            font.pixelSize: 22
                            font.bold: true
                        }
                        Btn {
                            objectName: "absButton"
                            implicitWidth: 140
                            enabled: stopped && !waiting && abs >= 0
                            text: abs === 0 ? "Turn on" : "Turn off"
                            onClicked: abs === 0 ? ask("(setq abs-on t) ") : confirmBox.visible = true
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        color: message !== "" ? cRed : cDim
                        font.pixelSize: 13
                        text: message !== "" ? message : !fresh ? "Waiting for the VESC" :
                              !stopped ? "Stop the bike to change this" : "Off: a wheel that locks is held locked. Always on again after a power cycle"
                    }
                    ColumnLayout {
                        id: confirmBox
                        objectName: "confirmBox"
                        visible: false
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: "Without ABS the rear wheel can lock and slide sideways. Turn it off?"
                            color: cText
                            font.pixelSize: 15
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Btn { Layout.fillWidth: true; text: "Keep on"; onClicked: confirmBox.visible = false }
                            Btn {
                                objectName: "confirmOff"
                                Layout.fillWidth: true; text: "Turn off"
                                enabled: stopped && !waiting
                                onClicked: { confirmBox.visible = false; ask("(setq abs-on nil) ") }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: levelCol.height + 24
                radius: 8
                color: cBox
                ColumnLayout {
                    id: levelCol
                    x: 14; y: 12
                    width: parent.width - 28
                    spacing: 8
                    Text { text: "Brake return after a slip"; color: cText; font.pixelSize: 18; font.bold: true }
                    GridLayout {
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8
                        Layout.fillWidth: true
                        Repeater {
                            model: levels
                            Btn {
                                objectName: "level" + index
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                text: modelData.name
                                on: level === index
                                enabled: stopped && !waiting && level !== -1
                                onClicked: setLevel(index)
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        color: level === 3 || message !== "" ? cRed : cDim
                        font.pixelSize: 13
                        text: message !== "" ? message : level === 3 ? "Shorter stops, but the rear steps out more easily" :
                              level === -2 ? "Own values from the REPL" : "Kept after a power cycle only with Save below. Hills keep their own setting"
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Tile { name: "Releases"; value: releases }
                Tile { name: "Hills"; value: hills }
                Tile { name: "In the air"; value: airs }
                Tile { name: "Sensor"; value: method === "hall" ? "Hall" : method === "normal" || cfw === 0 ? "Backup" : "-" }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: (cfw === 0 ? "Standard firmware found: ABS uses the backup speed sensor. " : cfw === 1 ? "E-bike firmware found: ABS uses the Hall sensor once it has learned. " : "") + "Totals since power on. They update each time you stop."
                color: cDim
                font.pixelSize: 13
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Tile { name: "Battery"; value: fresh ? batteryV.toFixed(1) + " V" : "-" }
                Tile { name: "Battery current"; value: fresh ? batteryA.toFixed(0) + " A" : "-" }
                Tile { name: "Controller"; value: fresh ? escTemp.toFixed(0) + " \u00b0C" : "-" }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: setCol.height + 24
                radius: 8
                color: cBox
                ColumnLayout {
                    id: setCol
                    x: 14; y: 12
                    width: parent.width - 28
                    spacing: 8
                    Btn {
                        objectName: "openSettings"
                        Layout.fillWidth: true
                        text: (showSettings ? "\u25be " : "\u25b8 ") + "Settings" + (edited ? " (not applied)" : saved ? " (saved)" : "")
                        onClicked: showSettings = !showSettings
                    }
                    Repeater {
                        model: showSettings && want.length ? params : []
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: modelData.name; color: cText; font.pixelSize: 15 }
                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: (want.length ? want[index].toFixed(modelData.dec) : "-") + " <font size='2' color='#9a9a9a'>" + modelData.unit + "</font>"
                                    textFormat: Text.StyledText
                                    color: want[index] !== have[index] ? "#f47230" : cText
                                    font.pixelSize: 20
                                    font.bold: true
                                }
                                Btn { objectName: "minus" + index; implicitWidth: 56; autoRepeat: true; text: "\u2212"; enabled: !waiting; onClicked: change(index, -1) }
                                Btn { objectName: "plus" + index; implicitWidth: 56; autoRepeat: true; text: "+"; enabled: !waiting; onClicked: change(index, 1) }
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: index === 1
                                wrapMode: Text.WordWrap
                                text: "Coasting: " + coastAt(10) + " A at 10, " + coastAt(20) + " A at 20, " + coastAt(40) + " A at 40 km/h"
                                color: cDim
                                font.pixelSize: 13
                            }
                        }
                    }
                    RowLayout {
                        visible: showSettings
                        Layout.fillWidth: true
                        Btn { objectName: "apply"; Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Apply"; on: edited; enabled: edited && stopped && !waiting && queue.length === 0; onClicked: apply() }
                        Btn { objectName: "save"; Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Save"; enabled: !edited && want.length > 0 && stopped && !waiting && queue.length === 0; onClicked: save() }
                        Btn { objectName: "defaults"; Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Defaults"; enabled: stopped && !waiting && want.length > 0 && queue.length === 0; onClicked: defaults() }
                    }
                    Text {
                        visible: showSettings
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        color: message !== "" ? cRed : cDim
                        font.pixelSize: 13
                        text: message !== "" ? message : saving ? "Storing..." : want.length === 0 ? "Stop the bike to read the settings" :
                              "Apply: until power off. Save: keeps these and the return after a slip. The motor lets go for a moment while saving, so hold the front brake."
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: dbgCol.height + 24
                radius: 8
                color: cBox
                ColumnLayout {
                    id: dbgCol
                    x: 14; y: 12
                    width: parent.width - 28
                    spacing: 8
                    Btn {
                        objectName: "openDebug"
                        Layout.fillWidth: true
                        text: (showDebug ? "\u25be " : "\u25b8 ") + "Debug"
                        onClicked: showDebug = !showDebug
                    }
                    ComboBox {
                        id: pick
                        objectName: "pick"
                        visible: showDebug
                        Layout.fillWidth: true
                        model: checks.map(function(c) { return c.name })
                    }
                    TextEdit {
                        visible: showDebug
                        Layout.fillWidth: true
                        readOnly: true
                        selectByMouse: true
                        wrapMode: Text.WrapAnywhere
                        text: checks[pick.currentIndex].code
                        color: cDim
                        font.pixelSize: 12
                        font.family: "monospace"
                    }
                    RowLayout {
                        visible: showDebug
                        Layout.fillWidth: true
                        Btn { objectName: "runOne"; Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Run"; enabled: stopped && !waiting && queue.length === 0; onClicked: runChecks([checks[pick.currentIndex]]) }
                        Btn { objectName: "runAll"; Layout.fillWidth: true; Layout.preferredWidth: 1; text: queue.length ? queue.length + " left" : "Run all"; enabled: stopped && !waiting && queue.length === 0; onClicked: runChecks(checks) }
                        Btn { objectName: "copy"; Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Copy"; enabled: debugLog !== ""; onClicked: { logText.selectAll(); logText.copy(); logText.deselect() } }
                    }
                    TextEdit {
                        id: logText
                        objectName: "logText"
                        visible: showDebug
                        Layout.fillWidth: true
                        readOnly: true
                        selectByMouse: true
                        wrapMode: Text.WrapAnywhere
                        text: debugLog !== "" ? debugLog : stopped ? "Nothing yet" : "Stop the bike to run a check"
                        color: cText
                        font.pixelSize: 12
                        font.family: "monospace"
                    }
                }
            }
        }
    }
}
