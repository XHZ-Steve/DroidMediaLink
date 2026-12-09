.pragma library

var emphasized=[0.2,0,0,1,1,1]
var decelerate=[0.05,0.7,0.1,1,1,1]
var accelerate=[0.3,0,0.8,0.15,1,1]

function clamp01(t) { return Math.max(0, Math.min(1, t)) }
function window(p, a, b) { return clamp01((p - a) / (b - a)) }
function outCubic(t) { t = clamp01(t); return 1 - Math.pow(1 - t, 3) }
function smooth(t) { t = clamp01(t); return t * t * (3 - 2 * t) }
function outBack(t, s) {
    t = clamp01(t)
    s = s === undefined ? 1.2 : s
    const u = t - 1
    return 1 + (s + 1) * u * u * u + s * u * u
}

function rate(controller, revision, scope) {
    if (!controller) return 1
    const global = Number(controller.setting("animation/speed", 1))
    const local = Number(controller.setting("animation/" + scope, 1))
    return Math.max(.125, global * local)
}

function duration(milliseconds, rate) {
    return Math.round(milliseconds / rate)
}
