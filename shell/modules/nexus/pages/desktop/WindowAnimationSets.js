// Presets for the window open/close and minimize animations, with the KWin
// effects each one turns on. The settings page that applies a preset and the
// preview that plays it both read this table, so the name, the effect choice
// and the animation shown can never drift apart.

.pragma library

var ORDER = ["smooth", "snappy", "glide", "fade", "lamp", "none"]

var SETS = {
    "smooth": { openClose: "scale", minimize: "squash", duration: 220, scale: 0.86 },
    "snappy": { openClose: "scale", minimize: "squash", duration: 140, scale: 0.92 },
    "glide": { openClose: "glide", minimize: "squash", duration: 220 },
    "fade": { openClose: "fade", minimize: "squash", duration: 160 },
    "lamp": { openClose: "scale", minimize: "magiclamp", duration: 220, scale: 0.86 },
    "none": { openClose: "none", minimize: "none", duration: 0 }
}

// KWin's squash effect animates for a fixed 250 ms and the magic lamp reads its
// own AnimationDuration; the preview follows the same numbers so its timing
// matches what the compositor will do.
var MINIMIZE_DURATION = {
    "squash": 250,
    "magiclamp": 250,
    "none": 0
}

function spec(id) {
    return SETS[id] || SETS.smooth
}

function minimizeDuration(id) {
    return MINIMIZE_DURATION[id] || 0
}

// Which effects a preset needs on. Everything else has to be off: the KWin
// effects share exclusive groups, so a leftover effect contradicts the choice.
function effectsFor(id) {
    var preset = spec(id);

    return {
        "scale": preset.openClose === "scale",
        "glide": preset.openClose === "glide",
        "fade": preset.openClose === "fade",
        "magiclamp": preset.minimize === "magiclamp",
        "squash": preset.minimize === "squash"
    };
}

// Maps what KWin reports as loaded back to the preset that describes it, so the
// dropdown follows the compositor instead of remembering a value that another
// settings page may have overwritten.
function idFor(loaded, scaleDuration) {
    if (!loaded)
        return "none";

    if (loaded.glide)
        return "glide";
    if (loaded.fade)
        return "fade";
    if (loaded.magiclamp)
        return "lamp";

    if (loaded.scale) {
        var ms = Number(scaleDuration);
        return ms > 0 && ms <= 170 ? "snappy" : "smooth";
    }
    if (loaded.squash)
        return "smooth";

    return "none";
}
