.pragma library

// The key hints in a modal's footer, built instead of typed, so every modal
// names a key the same way and uses the same verb for the same act:
//
//   ↑↓ select   ←→ change   ↵ open   ⇥ …   esc close
//
// Keys are glyphs, a range takes an en dash, and the footer puts them in
// one order whatever order they are listed in: moving, adjusting, enter,
// the rest as given, esc last.
function hint(keys, does, rank) { return { keys: keys, does: does, rank: rank } }

function move(verb) { return hint("↑↓", verb || "select", 0) }
// `also` is a second way to do the same: adjust("pane", digits(1, 4))
function adjust(verb, also) { return hint((also ? also + " " : "") + "←→", verb || "change", 1) }
function enter(verb) { return hint("↵", verb || "open", 2) }
function shiftEnter(verb) { return hint("⇧↵", verb, 3) }
function tab(verb) { return hint("⇥", verb, 3) }
function key(name, verb) { return hint(name, verb, 3) }
function digits(from, to) { return from + "–" + to }
function esc(verb) { return hint("esc", verb || "close", 9) }

function ordered(hints) {
    return hints.filter(function (h) { return h })
                .map(function (h, i) { return { h: h, i: i } })
                .sort(function (a, b) { return a.h.rank - b.h.rank || a.i - b.i })
                .map(function (x) { return x.h })
}
