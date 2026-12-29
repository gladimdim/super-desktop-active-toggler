.pragma library

// Pure filtering, state-transition planning, and theme-contrast helpers for
// Active-Toggler. Keeping decision logic here makes both live execution and
// offline `super-desktop plugin snapshot --values` runs deterministic.

function norm(value) {
    return String(value || "").trim().toLowerCase()
}

// Active / working / processing states that should be hidden while toggled ON.
function isActiveStatus(status) {
    var s = norm(status)
    return s === "working"
        || s === "active"
        || s === "process"
        || s === "processing"
        || s === "running"
        || s === "busy"
        || s === "thinking"
        || s === "in_progress"
        || s === "executing"
}

// Eligible local harness terminal cards. Notes and remote peer cards are never
// touched; plain `shell` cards are included by default unless disabled in Settings.
function isEligibleCard(card, includeShells) {
    if (!card || card.kind !== "terminal") return false
    var st = norm(card.status)
    if (st === "remote") return false
    if (!includeShells && norm(card.harness) === "shell") return false
    return true
}

function summarize(cards, includeShells) {
    var list = cards || []
    var total = 0
    var active = 0
    var awaiting = 0
    var hiddenActive = 0
    for (var i = 0; i < list.length; i++) {
        var c = list[i]
        if (!isEligibleCard(c, includeShells)) continue
        total += 1
        if (isActiveStatus(c.status)) {
            active += 1
            if (c.minimized) hiddenActive += 1
        } else {
            awaiting += 1
        }
    }
    return {
        total: total,
        active: active,
        awaiting: awaiting,
        hiddenActive: hiddenActive
    }
}

function copyBefore(raw) {
    var out = {}
    if (!raw || typeof raw !== "object") return out
    var keys = Object.keys(raw)
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i]
        var v = raw[k]
        if (v && typeof v === "object") {
            out[k] = {
                minimized: !!v.minimized,
                expanded: !!v.expanded
            }
        }
    }
    return out
}

// Plan when toggling ON (or explicitly re-applying via right-click while ON).
// If `preserveBefore` is true, existing entries in `existingBefore` are kept so
// we never overwrite the pre-toggle workspace state.
function planApplyAll(cards, includeShells, existingBefore, preserveBefore) {
    var list = cards || []
    var before = preserveBefore ? copyBefore(existingBefore) : {}
    var nextStatus = {}
    var toMinimize = []
    var toRestore = []

    for (var i = 0; i < list.length; i++) {
        var c = list[i]
        if (!isEligibleCard(c, includeShells)) continue
        if (!preserveBefore) {
            before[c.id] = {
                minimized: !!c.minimized,
                expanded: false
            }
        } else if (!(c.id in before)) {
            before[c.id] = {
                minimized: false,
                expanded: false
            }
        }
        var active = isActiveStatus(c.status)
        nextStatus[c.id] = active ? "active" : "awaiting"
        if (active) {
            if (!c.minimized) toMinimize.push(c.id)
        } else {
            if (c.minimized) toRestore.push(c.id)
        }
    }

    return {
        beforeState: before,
        nextStatus: nextStatus,
        toMinimize: toMinimize,
        toRestore: toRestore
    }
}

// Incremental poll plan while toggled ON. Only reacts to status transitions
// (active <-> awaiting), brand-new cards, or previously busy retries, so a user
// who manually peeks at a minimized working card is not fought by the timer.
function planPoll(cards, includeShells, liveFollow, existingBefore, prevStatus, pendingActions) {
    var list = cards || []
    var oldBefore = copyBefore(existingBefore)
    var nextBefore = {}
    var beforeChanged = false
    var nextStatus = {}
    var toMinimize = []
    var toRestore = []
    var prev = prevStatus || {}
    var pending = pendingActions || {}
    var seenCount = 0

    for (var i = 0; i < list.length; i++) {
        var c = list[i]
        if (!c || c.kind !== "terminal" || norm(c.status) === "remote") continue
        if (c.id in oldBefore) {
            nextBefore[c.id] = oldBefore[c.id]
            seenCount += 1
        }
        if (!isEligibleCard(c, includeShells)) continue

        if (!(c.id in nextBefore)) {
            // A card opened while the filter is ON defaults to shown on untoggle.
            nextBefore[c.id] = { minimized: false, expanded: false }
            beforeChanged = true
        }

        var bucket = isActiveStatus(c.status) ? "active" : "awaiting"
        var wasBucket = prev[c.id]
        var pend = pending[c.id]
        nextStatus[c.id] = bucket

        if (!liveFollow && !pend) continue

        if (pend === "minimize" || (bucket === "active" && wasBucket !== "active")) {
            if (!c.minimized) toMinimize.push(c.id)
        } else if (pend === "restore" || (bucket === "awaiting" && wasBucket !== "awaiting")) {
            if (c.minimized) toRestore.push(c.id)
        }
    }

    if (Object.keys(oldBefore).length !== seenCount) beforeChanged = true

    return {
        beforeState: nextBefore,
        beforeChanged: beforeChanged,
        nextStatus: nextStatus,
        toMinimize: toMinimize,
        toRestore: toRestore
    }
}

// Plan when untoggling OFF: restores every card back to its pre-toggle state
// (and ensures any card created while ON is shown).
function planRestoreBefore(cards, includeShells, savedBefore) {
    var list = cards || []
    var before = copyBefore(savedBefore)
    var toRestore = []
    var toMinimize = []
    var toExpand = []

    for (var i = 0; i < list.length; i++) {
        var c = list[i]
        if (!c || c.kind !== "terminal" || norm(c.status) === "remote") continue
        var hasSaved = c.id in before
        if (!hasSaved && !isEligibleCard(c, includeShells)) continue

        var entry = hasSaved ? before[c.id] : { minimized: false, expanded: false }
        if (!entry.minimized) {
            if (c.minimized) {
                toRestore.push({ id: c.id, expand: !!entry.expanded })
            } else if (entry.expanded) {
                toExpand.push(c.id)
            }
        } else {
            if (!c.minimized) {
                toMinimize.push(c.id)
            }
        }
    }

    return {
        toRestore: toRestore,
        toMinimize: toMinimize,
        toExpand: toExpand
    }
}

// ── Theme-derived readable color helpers (no fixed color literals) ─────────

function rgb(color) {
    var s = String(color || "")
    if (s.length === 9) s = s.slice(3)
    else if (s.charAt(0) < "0") s = s.slice(1)
    if (s.length !== 6) return [128, 128, 128]
    var r = parseInt(s.substr(0, 2), 16)
    var g = parseInt(s.substr(2, 2), 16)
    var b = parseInt(s.substr(4, 2), 16)
    if (isNaN(r) || isNaN(g) || isNaN(b)) return [128, 128, 128]
    return [r, g, b]
}

function luminance(color) {
    var c = rgb(color).map(function(v) {
        var x = v / 255
        return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4)
    })
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
}

function contrast(a, b) {
    var la = luminance(a)
    var lb = luminance(b)
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
}

function mix(a, b, t) {
    var x = rgb(a)
    var y = rgb(b)
    var k = Math.max(0, Math.min(1, t))
    return Qt.rgba(
        (x[0] + (y[0] - x[0]) * k) / 255,
        (x[1] + (y[1] - x[1]) * k) / 255,
        (x[2] + (y[2] - x[2]) * k) / 255,
        1
    )
}

function onColor(bg, theme) {
    var cBg = contrast(theme.background, bg)
    var cFg = contrast(theme.foreground, bg)
    return cBg >= cFg ? theme.background : theme.foreground
}

function soft(theme, amount) {
    for (var f = amount; f > 0; f -= 0.05) {
        var candidate = mix(theme.foreground, theme.background, f)
        if (contrast(candidate, theme.background) >= 4.5) return candidate
    }
    return theme.foreground
}

function readable(theme, names, minContrast) {
    var threshold = minContrast || 4.5
    for (var i = 0; i < names.length; i++) {
        var c = theme[names[i]]
        if (c && contrast(c, theme.background) >= threshold) return c
    }
    return theme.foreground
}
