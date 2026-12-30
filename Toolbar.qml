import QtQuick
import "filter.js" as F

// Top-bar toggle button:
// - ON: hides active/working/processing harnesses and shows only harnesses
//   awaiting player input (idle, finished/done, waiting/question, error, exited).
// - OFF: restores all harnesses back to how they were before.
Rectangle {
    id: root
    objectName: "toggleButton"
    radius: height / 2

    readonly property bool filterOn: sd.values.active === true
    readonly property bool includeShells: sd.values.includeShells !== false
    readonly property bool liveFollow: sd.values.liveFollow !== false

    property bool shown: sd.visible
    property bool ready: false
    property bool lastIncludeShells: true
    property int epoch: 0
    property var lastStatus: ({})
    property var pendingActions: ({})

    property int totalCount: 0
    property int activeCount: 0
    property int awaitingCount: 0
    property int hiddenActiveCount: 0

    readonly property color pillFill: {
        if (root.filterOn) {
            return area.containsMouse
                ? F.mix(sd.theme.accent, sd.theme.foreground, 0.14)
                : sd.theme.accent
        }
        return area.containsMouse
            ? F.mix(sd.theme.surface, sd.theme.accent, 0.22)
            : Qt.alpha(sd.theme.surface, 0.92)
    }
    color: pillFill
    Behavior on color { ColorAnimation { duration: 120 } }

    border.width: 1
    border.color: root.filterOn
        ? F.mix(sd.theme.accent, root.ink, 0.24)
        : (area.containsMouse ? Qt.alpha(sd.theme.accent, 0.65) : Qt.alpha(sd.theme.muted, 0.45))

    readonly property color ink: root.filterOn
        ? F.onColor(root.pillFill, sd.theme)
        : sd.theme.foreground

    readonly property string badgeText: {
        if (root.filterOn) {
            return root.activeCount > 0 ? ("ON·" + root.activeCount) : "ON"
        }
        return root.totalCount > 0 ? String(root.awaitingCount) : "OFF"
    }

    function reconcileEligibilityChange() {
        root.epoch += 1
        var myEpoch = root.epoch
        root.fetchCards(function(cards, err) {
            if (myEpoch !== root.epoch || !root.filterOn) return
            if (err && sd.connected) return
            root.updateStats(cards)
            var before = F.copyBefore(sd.values.beforeState)
            for (var i = 0; i < cards.length; i++) {
                var c = cards[i]
                if (!c || c.kind !== "terminal" || F.norm(c.status) === "remote") continue
                if (!root.includeShells && F.norm(c.harness) === "shell") {
                    var prev = before[c.id]
                    var wasMin = prev ? !!prev.minimized : false
                    var wasExp = prev ? !!prev.expanded : false
                    if (!wasMin && c.minimized) root.restoreCard(c.id, wasExp, myEpoch, false)
                }
            }
            var plan = F.planApplyAll(cards, root.includeShells, before, true)
            sd.setValue("beforeState", plan.beforeState)
            root.lastStatus = plan.nextStatus
            for (var j = 0; j < plan.toMinimize.length; j++) {
                root.minimizeCard(plan.toMinimize[j], myEpoch, true, 0)
            }
            for (var k = 0; k < plan.toRestore.length; k++) {
                root.restoreCard(plan.toRestore[k], false, myEpoch, false)
            }
        })
    }

    function updateStats(cards) {
        var s = F.summarize(cards, root.includeShells)
        root.totalCount = s.total
        root.activeCount = s.active
        root.awaitingCount = s.awaiting
        root.hiddenActiveCount = s.hiddenActive
    }

    function markPending(cardId, action) {
        var next = Object.assign({}, root.pendingActions)
        if (action) next[cardId] = action
        else delete next[cardId]
        root.pendingActions = next
    }

    function recordExpandedBefore(cardId) {
        var before = F.copyBefore(sd.values.beforeState)
        if (!before[cardId]) before[cardId] = { minimized: false, expanded: true }
        else before[cardId].expanded = true
        sd.setValue("beforeState", before)
    }

    function minimizeCard(cardId, myEpoch, inspectGeometry, attempt) {
        var tries = attempt || 0
        var doMinimize = function() {
            if (myEpoch !== root.epoch || !root.filterOn) return
            sd.call("cards.minimize", { id: cardId }, function(res, err) {
                if (myEpoch !== root.epoch || !root.filterOn) return
                if (err) {
                    if (err.code === "busy" && tries < 3) {
                        root.markPending(cardId, "minimize")
                    } else if (err.code !== "not_connected") {
                        sd.log("minimize " + cardId + ": " + err.message)
                        root.markPending(cardId, null)
                    }
                    return
                }
                root.markPending(cardId, null)
            })
        }

        if (!inspectGeometry) {
            doMinimize()
            return
        }

        sd.call("cards.geometry", { id: cardId }, function(g, gErr) {
            if (myEpoch !== root.epoch || !root.filterOn) return
            if (!gErr && g && g.mode === "expanded") {
                root.recordExpandedBefore(cardId)
            }
            doMinimize()
        })
    }

    function restoreCard(cardId, shouldExpand, myEpoch, allowWhenOff) {
        sd.call("cards.restore", { id: cardId }, function(res, err) {
            if (myEpoch !== root.epoch) return
            if (!allowWhenOff && !root.filterOn) return
            if (err) {
                if (err.code === "busy") {
                    if (root.filterOn) root.markPending(cardId, "restore")
                    else root.scheduleUntoggleRetry(cardId, shouldExpand, myEpoch, 1)
                } else if (err.code !== "not_connected") {
                    sd.log("restore " + cardId + ": " + err.message)
                    root.markPending(cardId, null)
                }
                return
            }
            root.markPending(cardId, null)
            if (shouldExpand) {
                sd.call("cards.expand", { id: cardId })
            }
        })
    }

    property var retryQueue: []

    Timer {
        id: untoggleRetryTimer
        interval: 250
        repeat: false
        running: false
        onTriggered: {
            var items = root.retryQueue.slice()
            root.retryQueue = []
            for (var i = 0; i < items.length; i++) {
                var it = items[i]
                if (it.epoch !== root.epoch || root.filterOn) continue
                root.retryUntoggleAction(it)
            }
        }
    }

    function scheduleUntoggleRetry(cardId, shouldExpand, myEpoch, attempt, minimizeInstead) {
        if (attempt > 4) return
        var q = root.retryQueue.slice()
        q.push({
            id: cardId,
            expand: !!shouldExpand,
            minimize: !!minimizeInstead,
            epoch: myEpoch,
            attempt: attempt
        })
        root.retryQueue = q
        if (root.shown) untoggleRetryTimer.restart()
    }

    function retryUntoggleAction(item) {
        if (item.minimize) {
            sd.call("cards.minimize", { id: item.id }, function(r, err) {
                if (err && err.code === "busy" && item.epoch === root.epoch && !root.filterOn) {
                    root.scheduleUntoggleRetry(item.id, false, item.epoch, item.attempt + 1, true)
                }
            })
        } else {
            sd.call("cards.restore", { id: item.id }, function(r, err) {
                if (item.epoch !== root.epoch || root.filterOn) return
                if (err) {
                    if (err.code === "busy") {
                        root.scheduleUntoggleRetry(item.id, item.expand, item.epoch, item.attempt + 1, false)
                    }
                    return
                }
                if (item.expand) sd.call("cards.expand", { id: item.id })
            })
        }
    }

    function fetchCards(callback) {
        if (!sd.connected && sd.values.sampleCards) {
            var sample = sd.values.sampleCards
            sd.call("cards.list", {}, function() {})
            callback(sample, null)
            return
        }
        sd.call("cards.list", {}, function(cards, err) {
            callback(cards || [], err)
        })
    }

    function applyFilterNow(preserveBefore) {
        root.epoch += 1
        var myEpoch = root.epoch
        root.pendingActions = ({})
        root.retryQueue = []
        sd.setValue("active", true)

        root.fetchCards(function(cards, err) {
            if (myEpoch !== root.epoch || !root.filterOn) return
            if (err && sd.connected) {
                sd.log("cards.list: " + err.message)
                return
            }
            root.updateStats(cards)
            var plan = F.planApplyAll(cards, root.includeShells, sd.values.beforeState, preserveBefore)
            sd.setValue("beforeState", plan.beforeState)
            root.lastStatus = plan.nextStatus

            for (var i = 0; i < plan.toMinimize.length; i++) {
                root.minimizeCard(plan.toMinimize[i], myEpoch, true, 0)
            }
            for (var j = 0; j < plan.toRestore.length; j++) {
                root.restoreCard(plan.toRestore[j], false, myEpoch, false)
            }
        })
    }

    function untoggleNow() {
        root.epoch += 1
        var myEpoch = root.epoch
        var savedBefore = F.copyBefore(sd.values.beforeState)
        root.lastStatus = ({})
        root.pendingActions = ({})
        root.retryQueue = []
        sd.setValue("active", false)
        sd.setValue("beforeState", null)

        root.fetchCards(function(cards, err) {
            if (myEpoch !== root.epoch || root.filterOn) return
            if (err && sd.connected) {
                sd.log("cards.list: " + err.message)
                return
            }
            root.updateStats(cards)
            var plan = F.planRestoreBefore(cards, root.includeShells, savedBefore)

            for (var i = 0; i < plan.toRestore.length; i++) {
                var item = plan.toRestore[i]
                root.restoreCard(item.id, item.expand, myEpoch, true)
            }
            for (var j = 0; j < plan.toExpand.length; j++) {
                sd.call("cards.expand", { id: plan.toExpand[j] })
            }
            for (var k = 0; k < plan.toMinimize.length; k++) {
                var minId = plan.toMinimize[k]
                sd.call("cards.minimize", { id: minId }, function(r, mErr) {
                    if (mErr && mErr.code === "busy" && myEpoch === root.epoch && !root.filterOn) {
                        root.scheduleUntoggleRetry(minId, false, myEpoch, 1, true)
                    }
                })
            }
        })
    }

    function pollCards() {
        var myEpoch = root.epoch
        root.fetchCards(function(cards, err) {
            if (myEpoch !== root.epoch) return
            if (err && sd.connected) return
            root.updateStats(cards)
            if (!root.filterOn) return

            var plan = F.planPoll(
                cards,
                root.includeShells,
                root.liveFollow,
                sd.values.beforeState,
                root.lastStatus,
                root.pendingActions
            )
            if (plan.beforeChanged) {
                sd.setValue("beforeState", plan.beforeState)
            }
            root.lastStatus = plan.nextStatus

            for (var i = 0; i < plan.toMinimize.length; i++) {
                root.minimizeCard(plan.toMinimize[i], myEpoch, true, 0)
            }
            for (var j = 0; j < plan.toRestore.length; j++) {
                root.restoreCard(plan.toRestore[j], false, myEpoch, false)
            }
        })
    }

    function handleClick(button) {
        if (button === Qt.RightButton) {
            if (root.filterOn) root.applyFilterNow(true)
            else root.applyFilterNow(false)
            return
        }
        if (root.filterOn) root.untoggleNow()
        else root.applyFilterNow(false)
    }

    Component.onCompleted: {
        root.lastIncludeShells = root.includeShells
        root.ready = true
        if (root.filterOn) root.applyFilterNow(true)
        else root.pollCards()
    }

    Connections {
        target: sd
        function onVisibleChanged(visible) {
            root.shown = visible
            if (visible) root.pollCards()
        }
        function onValuesChanged() {
            if (!sd.connected && sd.values.sampleCards) {
                root.updateStats(sd.values.sampleCards)
            }
            if (root.ready && root.includeShells !== root.lastIncludeShells) {
                root.lastIncludeShells = root.includeShells
                if (root.filterOn) root.reconcileEligibilityChange()
                else root.pollCards()
            }
        }
    }

    Timer {
        interval: root.filterOn ? 1500 : 2500
        repeat: true
        running: root.shown
        onTriggered: root.pollCards()
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: Math.max(4, Math.min(6, Math.round(root.height * 0.13)))

        // Mini sliding toggle track + knob
        Rectangle {
            id: switchTrack
            readonly property int trackHeight: Math.max(11, Math.min(16, Math.round(root.height * 0.40)))
            height: trackHeight
            width: Math.round(trackHeight * 1.72)
            radius: height / 2
            anchors.verticalCenter: parent.verticalCenter
            color: root.filterOn
                ? Qt.alpha(root.ink, 0.24)
                : Qt.alpha(sd.theme.foreground, 0.16)
            border.width: 1
            border.color: root.filterOn
                ? Qt.alpha(root.ink, 0.36)
                : Qt.alpha(sd.theme.foreground, 0.24)

            Rectangle {
                id: switchKnob
                width: Math.max(7, parent.height - 4)
                height: width
                radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                x: root.filterOn ? (parent.width - width - 2) : 2
                Behavior on x {
                    enabled: root.shown
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }
                color: root.filterOn ? root.ink : F.soft(sd.theme, 0.18)
            }
        }

        Text {
            id: labelText
            anchors.verticalCenter: parent.verticalCenter
            text: root.filterOn ? "IDLE" : "ALL"
            color: root.ink
            font.family: sd.theme.fontFamily
            font.pixelSize: Math.max(10, Math.min(13, Math.round(root.height * 0.33)))
            font.bold: root.filterOn
        }

        Rectangle {
            id: badgePill
            anchors.verticalCenter: parent.verticalCenter
            readonly property int badgeH: Math.max(13, Math.min(18, Math.round(root.height * 0.46)))
            height: badgeH
            width: Math.max(badgeH, badgeLabel.implicitWidth + Math.max(7, Math.round(badgeH * 0.46)))
            radius: height / 2
            color: {
                if (root.filterOn) return Qt.alpha(root.ink, 0.2)
                if (root.awaitingCount > 0) {
                    return F.readable(sd.theme, ["accent", "green", "orange", "cyan"], 3.0)
                }
                return Qt.alpha(sd.theme.foreground, 0.13)
            }

            readonly property color badgeInk: {
                if (root.filterOn) return root.ink
                if (root.awaitingCount > 0) return F.onColor(badgePill.color, sd.theme)
                return F.soft(sd.theme, 0.22)
            }

            Text {
                id: badgeLabel
                objectName: "badgeLabel"
                anchors.centerIn: parent
                text: root.badgeText
                color: badgePill.badgeInk
                font.family: sd.theme.fontFamily
                font.pixelSize: Math.max(9, Math.min(11, Math.round(parent.height * 0.62)))
                font.bold: true
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => root.handleClick(mouse.button)
    }
}
