.pragma library

// Words about agents shared by the Agents tab (MacAgents.qml) and Settings ›
// Agents (settings/AgentsPane.qml) on a Mac.
//     import "../pages/AgentText.js" as AgentText
//     text: AgentText.scheduleWords(agent.schedule, translator.language)

// "HH:MM" from an hour and minutes, padded.
function clock(h, m) {
    return ("0" + parseInt(h, 10)).slice(-2) + ":" + ("0" + parseInt(m, 10)).slice(-2)
}

// The days part of a timer spec, as an index list (0 Sunday … 6 Saturday), or
// null when it isn't one: "Mon..Fri", "Sat,Sun", "Mon,Wed,Fri", "tue".
function parseDays(text) {
    const names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
    const index = function (word) { return names.indexOf(String(word).slice(0, 3).toLowerCase()) }
    const out = []
    for (const part of String(text).split(",")) {
        if (!part) return null
        const range = part.split("..")
        if (range.length > 2) return null
        const from = index(range[0]), to = index(range[range.length - 1])
        if (from < 0 || to < 0) return null
        for (let d = from; ; d = (d + 1) % 7) {
            if (out.indexOf(d) < 0) out.push(d)
            if (d === to) break
        }
    }
    return out.length ? out.sort() : null
}

// A systemd timer spec (OnCalendar) in words:
//   "*-*-* 07..19:00/30" → "Every 30 min, 07:00–19:00"
//   "Mon..Fri 15:00"      → "Weekdays at 15:00"
//   "*-*-* 02:00"         → "Every day at 02:00"
// Anything it doesn't know comes back as it is.
function scheduleWords(spec, language) {
    const s = String(spec || "").trim()
    if (!s) return ""
    const locale = Qt.locale(language || "")
    const lower = s.toLowerCase()
    if (lower === "daily") return qsTr("Every day")
    if (lower === "hourly") return qsTr("Every hour")
    if (lower === "weekly") return qsTr("Every week")

    // [days] [*-*-*] time
    let rest = s, days = null
    let m = rest.match(/^([A-Za-z][A-Za-z.,]*)\s+(.*)$/)
    if (m) {
        days = parseDays(m[1])
        if (!days) return s
        rest = m[2]
    }
    m = rest.match(/^\*-\*-\*\s+(.*)$/)
    if (m) rest = m[1]
    else if (/^\S+-\S+-\S+\s/.test(rest)) return s   // a date other than every day

    // The time: when it runs, as a phrase that stands alone ("Every 30 min, 07:00–19:00") or an "at" time.
    let at = "", every = ""
    if ((m = rest.match(/^(\d{1,2}):(\d{2})(?::00)?$/))) {
        at = clock(m[1], m[2])
    } else if ((m = rest.match(/^\*:(\d{1,2})\/(\d{1,2})(?::00)?$/)) && parseInt(m[1], 10) < parseInt(m[2], 10)) {
        every = qsTr("Every %n min", "", parseInt(m[2], 10))
    } else if ((m = rest.match(/^\*:00(?::00)?$/))) {
        every = qsTr("Every hour")
    } else if ((m = rest.match(/^(\d{1,2})\.\.(\d{1,2}):(\d{2})\/(\d{1,2})(?::00)?$/))) {
        every = qsTr("Every %n min", "", parseInt(m[4], 10)) + ", " + qsTr("%1–%2").arg(clock(m[1], m[3])).arg(clock(m[2], m[3]))
    } else if ((m = rest.match(/^(\d{1,2})\.\.(\d{1,2}):(\d{2})(?::00)?$/))) {
        every = qsTr("Every hour") + ", " + qsTr("%1–%2").arg(clock(m[1], m[3])).arg(clock(m[2], m[3]))
    } else {
        return s
    }

    const all = !days || days.length === 7
    const weekdays = !!days && days.join(",") === "1,2,3,4,5"
    const weekends = !!days && days.join(",") === "0,6"
    const dayList = days ? days.map(function (d) { return locale.dayName(d, 1) }).join(", ") : ""   // 1: Locale.ShortFormat
    if (at) {
        if (all) return qsTr("Every day at %1").arg(at)
        if (weekdays) return qsTr("Weekdays at %1").arg(at)
        if (weekends) return qsTr("Weekends at %1").arg(at)
        if (days.length === 1) return qsTr("Every %1 at %2").arg(locale.dayName(days[0], 0)).arg(at)   // 0: Locale.LongFormat
        return qsTr("%1 at %2").arg(dayList).arg(at)
    }
    if (all) return every
    if (weekdays) return qsTr("Weekdays, %1").arg(every.charAt(0).toLowerCase() + every.slice(1))
    if (weekends) return qsTr("Weekends, %1").arg(every.charAt(0).toLowerCase() + every.slice(1))
    return qsTr("%1, %2").arg(dayList).arg(every.charAt(0).toLowerCase() + every.slice(1))
}
