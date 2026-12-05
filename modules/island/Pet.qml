import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.components
import qs.services

// Virtual pet "Mochi" (a round original creature).
//
// CARE IS ONCE A DAY. Feed, Play and Pat can each be claimed one time per local
// calendar day (date "YYYY-MM-DD"); pressing them again only plays the animation.
//   · the first claim of a day extends the DAILY STREAK
//       - yesterday was cared for  -> streak + 1
//       - a day (or more) was missed -> the streak starts over at 1
//   · GOALS: 3, 7, 14 and 30 days in a row. Each one is reached once, pays a one-time
//     XP bonus and unlocks a badge (the badges stay after a broken streak).
//   · because care is daily, Food / Fun fade over a day and a half, not a few hours.
//
// No timer runs in the background: stats are computed from timestamps and dates
// whenever the island opens. The two timers below exist only while this page is
// on screen and stop the moment the island starts to fold (IslandState.closing).
// Saved to ~/.config/narcisus/pet.json (written only when something is claimed).
Item {
    id: root

    width: 340
    height: col.implicitHeight
    focus: true

    // ── goals ──
    readonly property var goals: [
        { days: 3,  name: "Sprout", icon: "\uf06c", xp: 30 },
        { days: 7,  name: "Bloom",  icon: "\uf005", xp: 70 },
        { days: 14, name: "Spark",  icon: "\uf0e7", xp: 150 },
        { days: 30, name: "Legend", icon: "\uf091", xp: 400 }
    ]

    // The three daily claims are bits of pet.careMask.
    readonly property int bitFeed: 1
    readonly property int bitPlay: 2
    readonly property int bitPat: 4

    FileView {
        id: store
        path: IslandState.dataDir + "/pet.json"
        blockLoading: true
        watchChanges: false

        JsonAdapter {
            id: pet
            property string name: "Mochi"
            property real lastFed: 0
            property real lastPlayed: 0
            property int xp: 0

            property string lastCareDay: ""   // "YYYY-MM-DD" of the last day with care
            property int careMask: 0          // claims of that day (bits above)
            property int streak: 0            // days in a row, as of lastCareDay
            property int bestStreak: 0
            property int totalDays: 0
            property var goalsDone: []        // goal days already reached: [3, 7, ...]
        }
    }

    property real now: Date.now()

    // Only while the island is open: refresh stats once per minute.
    Timer {
        interval: 60000
        running: !IslandState.closing
        repeat: true
        onTriggered: root.now = Date.now()
    }

    Component.onCompleted: {
        if (pet.lastFed === 0) {
            pet.lastFed = Date.now();
            pet.lastPlayed = Date.now();
            store.writeAdapter();
        }
    }

    // ── dates ──
    // Local calendar date of a timestamp. Qt.formatDate works in the local time zone.
    function dayKey(t) {
        return Qt.formatDate(new Date(t), "yyyy-MM-dd");
    }

    // Whole days since 1970 of a "YYYY-MM-DD" date. Pure calendar arithmetic
    // (UTC of the date parts), so a daylight-saving change can't make a day 23 or 25 hours.
    function dayIndex(key) {
        const p = key.split("-");
        return Math.round(Date.UTC(parseInt(p[0]), parseInt(p[1]) - 1, parseInt(p[2])) / 86400000);
    }

    readonly property string today: dayKey(now)
    // Days since the last day with care (0 = today). Never negative, even if the clock moved back.
    readonly property int daysSince: pet.lastCareDay === ""
        ? 999 : Math.max(0, dayIndex(today) - dayIndex(pet.lastCareDay))
    readonly property bool careToday: daysSince === 0
    // A streak survives today and tomorrow; after that it is gone.
    readonly property int streak: daysSince <= 1 ? pet.streak : 0
    readonly property bool streakLost: pet.streak > 0 && daysSince > 1
    readonly property int mask: careToday ? pet.careMask : 0
    readonly property int doneToday: (mask & 1 ? 1 : 0) + (mask & 2 ? 1 : 0) + (mask & 4 ? 1 : 0)

    readonly property var nextGoal: goals.find(g => g.days > streak) ?? null
    readonly property var topGoal: goals.filter(g => pet.goalsDone.includes(g.days)).pop() ?? null

    // ── stats ──
    function clamp01(v) {
        return Math.max(0, Math.min(1, v));
    }

    readonly property real food: clamp01(1 - (now - pet.lastFed) / (30 * 3600e3))     // empty after 30 hours
    readonly property real fun: clamp01(1 - (now - pet.lastPlayed) / (36 * 3600e3))   // bored after 36 hours
    readonly property real mood: (food + fun) / 2
    readonly property int level: 1 + Math.floor(pet.xp / 100)
    readonly property string moodText: mood > 0.75 ? "Beaming"
        : mood > 0.45 ? "Content"
        : food < fun ? "Hungry"
        : mood > 0.2 ? "Bored" : "Grumpy"

    property string toast: ""

    function say(t) {
        toast = t;
        toastTimer.restart();
    }

    // One daily claim. Returns false (and changes nothing) if it was claimed today.
    //   bit    : which claim; xp: reward; refill: "food" | "fun" | "" ; label: toast
    function claim(bit, xp, refill, label) {
        // Refresh first: a page left open over midnight must not think it is still yesterday.
        now = Date.now();

        if ((mask & bit) !== 0) {
            say("Already done today. Back tomorrow!");
            return false;
        }

        const t = now;
        const first = !careToday;

        if (first) {
            // First care of the day: this is where the streak moves.
            pet.streak = daysSince === 1 ? pet.streak + 1 : 1;
            pet.totalDays += 1;
            pet.lastCareDay = dayKey(t);
            pet.careMask = bit;
        } else {
            pet.careMask = pet.careMask | bit;
        }

        pet.bestStreak = Math.max(pet.bestStreak, pet.streak);
        if (refill === "food") pet.lastFed = t;
        else if (refill === "fun") pet.lastPlayed = t;
        pet.xp += xp;

        // Goals reached by this streak (each pays once, ever).
        const done = pet.goalsDone.slice();
        let got = null;
        for (const g of goals) {
            if (pet.streak >= g.days && !done.includes(g.days)) {
                done.push(g.days);
                pet.xp += g.xp;
                got = g;
            }
        }
        if (got) pet.goalsDone = done;

        store.writeAdapter();
        now = Date.now();

        if (got) say("\u2605 " + got.name + " badge! +" + got.xp + " XP");
        else say(label + (first ? "  \u00b7  day " + pet.streak : ""));
        return true;
    }

    function feed() {
        if (claim(bitFeed, 10, "food", "Yum! +10 XP")) bounce.restart();
    }

    function play() {
        if (claim(bitPlay, 15, "fun", "Wheee! +15 XP")) bounce.restart();
    }

    function pat() {
        claim(bitPat, 5, "", "\u2665 +5 XP");
        hearts.restart();   // petting is always allowed to look nice
    }

    Timer {
        id: toastTimer
        interval: 2200
        onTriggered: root.toast = ""
    }

    Keys.onPressed: e => {
        if (e.key === Qt.Key_F) root.feed();
        else if (e.key === Qt.Key_P) root.play();
        else if (e.key === Qt.Key_Space) root.pat();
        else { e.accepted = false; return; }
        e.accepted = true;
    }

    Column {
        id: col
        width: root.width
        spacing: Theme.sectionGap + 4

        Row {
            spacing: 18

            // The creature
            Item {
                id: creature
                width: 84
                height: 84

                transform: Translate { id: hop }

                SequentialAnimation {
                    id: bounce
                    NumberAnimation { target: hop; property: "y"; to: -12; duration: 140; easing.type: Easing.OutQuad }
                    NumberAnimation { target: hop; property: "y"; to: 0; duration: 260; easing.type: Easing.OutBounce }
                }

                PetFace {
                    anchors.centerIn: parent
                    style: Prefs.petStyle
                    eyeOpen: eyes.open / 12
                    mood: root.mood
                    scale: patMouse.pressed ? 0.83 : 0.88

                    Behavior on scale { NumberAnimation { duration: 100 } }

                    MouseArea {
                        id: patMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pat()
                    }
                }

                // Floating heart when petted
                Txt {
                    id: heart
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 0
                    text: "\u2665"
                    font.pixelSize: 16
                    color: "#ff6b8a"
                    opacity: 0

                    ParallelAnimation {
                        id: hearts
                        NumberAnimation { target: heart; property: "y"; from: 10; to: -14; duration: 700; easing.type: Easing.OutCubic }
                        NumberAnimation { target: heart; property: "opacity"; from: 1; to: 0; duration: 700 }
                    }
                }

                // Blink every few seconds (only while this page is open)
                QtObject {
                    id: eyes
                    property real open: 12
                }
                SequentialAnimation {
                    id: blink
                    NumberAnimation { target: eyes; property: "open"; to: 2; duration: 70 }
                    NumberAnimation { target: eyes; property: "open"; to: 12; duration: 90 }
                }
                Timer {
                    interval: 2500 + Math.random() * 3000
                    running: !Theme.lowPower && !IslandState.closing
                    repeat: true
                    onTriggered: {
                        blink.restart();
                        interval = 2500 + Math.random() * 3000;
                    }
                }
            }

            // Info
            Column {
                width: root.width - creature.width - 18
                spacing: 6

                Item {
                    width: parent.width
                    height: 18

                    Txt {
                        text: pet.name + (root.topGoal ? "  \u00b7  " + root.topGoal.name : "")
                        font.pixelSize: 15
                        font.bold: true
                    }
                    Txt {
                        anchors.right: parent.right
                        text: "Lv " + root.level
                        color: Theme.textDim
                    }
                }

                Txt {
                    width: parent.width
                    text: root.toast !== "" ? root.toast : root.moodText
                    color: root.toast !== "" ? Theme.accentText : Theme.textDim
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                StatBar { label: "XP"; value: (pet.xp % 100) / 100; note: (pet.xp % 100) + "/100" }
                StatBar { label: "Food"; value: root.food; note: Math.round(root.food * 100) + "%" }
                StatBar { label: "Fun"; value: root.fun; note: Math.round(root.fun * 100) + "%" }
            }
        }

        // The three daily claims. Blue = still to do today, grey + tick = done.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            Button {
                icon: root.mask & root.bitFeed ? "\uf00c" : "\uf0f5"
                text: "Feed"
                primary: !(root.mask & root.bitFeed)
                onClicked: root.feed()
            }
            Button {
                icon: root.mask & root.bitPlay ? "\uf00c" : "\uf1e3"
                text: "Play"
                primary: !(root.mask & root.bitPlay)
                onClicked: root.play()
            }
            Button {
                icon: root.mask & root.bitPat ? "\uf00c" : "\uf004"
                text: "Pet"
                primary: !(root.mask & root.bitPat)
                onClicked: root.pat()
            }
        }

        // ── streak & goals ──
        Card {
            width: parent.width
            height: streakCol.implicitHeight + 28

            Column {
                id: streakCol
                x: 14
                y: 14
                width: parent.width - 28
                spacing: 8

                // Streak + today's progress
                Item {
                    width: parent.width
                    height: 22

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7

                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uf06d"
                            color: root.streak > 0 ? Theme.warn : Theme.textMuted
                            font.pixelSize: Theme.iconSize
                        }
                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.streak + (root.streak === 1 ? " day" : " days") + " streak"
                            font.pixelSize: Theme.fontSection
                            font.bold: true
                        }
                    }
                    Txt {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Today " + root.doneToday + "/3  \u00b7  Best " + pet.bestStreak
                        color: Theme.textDim
                        font.pixelSize: 10
                    }
                }

                Txt {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.pixelSize: 10
                    color: root.careToday ? Theme.good
                        : root.streak > 0 || root.streakLost ? Theme.warn : Theme.textDim
                    text: root.careToday ? "Streak kept for today. See you tomorrow!"
                        : root.streak > 0 ? "Care for " + pet.name + " today to keep your streak."
                        : root.streakLost ? "The streak ended. A new one starts with today's care."
                        : "Care for " + pet.name + " to start a streak."
                }

                // Progress to the next goal
                Column {
                    width: parent.width
                    spacing: 4

                    Item {
                        width: parent.width
                        height: 12

                        Txt {
                            text: root.nextGoal ? "Next: " + root.nextGoal.days + " days \u00b7 " + root.nextGoal.name
                                : "All goals reached"
                            font.pixelSize: 9
                            color: Theme.textDim
                        }
                        Txt {
                            anchors.right: parent.right
                            visible: root.nextGoal !== null
                            text: root.streak + "/" + (root.nextGoal ? root.nextGoal.days : 0)
                            font.pixelSize: 9
                            color: Theme.textDim
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 6
                        radius: 3
                        color: Theme.surfaceHi

                        Rectangle {
                            width: parent.width * (root.nextGoal ? root.clamp01(root.streak / root.nextGoal.days) : 1)
                            height: parent.height
                            radius: 3
                            color: Theme.warn

                            Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                        }
                    }
                }

                // Badges: lit once the goal has been reached, locked until then.
                Row {
                    id: badges
                    // A fixed width (not the children's): each badge takes a quarter of it.
                    width: parent.width
                    spacing: 8
                    topPadding: 2

                    Repeater {
                        model: root.goals

                        delegate: GoalBadge {
                            required property var modelData
                            width: (badges.width - 3 * badges.spacing) / 4
                            goal: modelData
                            got: pet.goalsDone.includes(modelData.days)
                        }
                    }
                }
            }
        }
    }

    // Inline components can't see this file's ids: everything comes in as a property.
    component GoalBadge: Item {
        id: gb
        property var goal
        property bool got: false

        height: 58

        Rectangle {
            id: disc
            anchors.horizontalCenter: parent.horizontalCenter
            width: 34
            height: 34
            radius: 17
            color: gb.got ? Theme.accentBg : Theme.surface
            border.width: gb.got ? 2 : 1
            border.color: gb.got ? Theme.warn : Theme.border

            Txt {
                anchors.centerIn: parent
                text: gb.got ? gb.goal.icon : "\uf023"
                color: gb.got ? Theme.warn : Theme.textMuted
                font.pixelSize: 14
            }
        }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 37
            text: gb.goal.name
            font.pixelSize: 10
            font.bold: gb.got
            color: gb.got ? Theme.text : Theme.textDim
        }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 48
            text: gb.goal.days + " days"
            font.pixelSize: 9
            color: Theme.textMuted
        }
    }

    component StatBar: Column {
        id: bar
        property string label
        property real value
        property string note
        width: parent.width
        spacing: 3

        Item {
            width: parent.width
            height: 12

            Txt {
                text: bar.label
                font.pixelSize: 9
                color: Theme.textDim
            }
            Txt {
                anchors.right: parent.right
                text: bar.note
                font.pixelSize: 9
                color: Theme.textDim
            }
        }

        Rectangle {
            width: parent.width
            height: 4
            radius: 2
            color: Theme.surfaceHi

            Rectangle {
                width: parent.width * bar.value
                height: parent.height
                radius: 2
                color: bar.value < 0.25 ? Theme.warn : Theme.accent

                Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
            }
        }
    }
}
