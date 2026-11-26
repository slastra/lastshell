.pragma library

// chit's note colors: fixed hues rather than scheme tones, so the ten stay
// apart in every scheme. A note takes a light wash of its hue over the
// surface (see NotePanel's and the board's fill()).
var names = ["", "red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "brown", "gray"]

var hues = {
    red: "#e06c75", orange: "#e5965b", yellow: "#e5c07b", green: "#8fbf6f", teal: "#56b6c2",
    blue: "#61afef", purple: "#a98be0", pink: "#e88fc1", brown: "#b08a68", gray: "#8a9099"
}

function hue(name) { return hues[name] || "transparent" }
