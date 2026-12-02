.pragma library

// V5: pure stateless math for the song cover flight (cubic Bezier arc + analytical damped
// spring with initial kick velocity, plus instantaneous velocity for zero-jump redirection).

function clamp01(v) {
    return v < 0 ? 0 : v > 1 ? 1 : v
}

function rawSpring(u, zeta, omega, kick) {
    const wd = omega * Math.sqrt(Math.max(0.01, 1 - zeta * zeta))
    const decay = Math.exp(-zeta * omega * u)
    return 1 - decay * (Math.cos(wd * u) + ((zeta * omega - kick) / wd) * Math.sin(wd * u))
}

// Normalized analytical underdamped spring: 0 at u=0, immediate kick velocity, slight physical
// overshoot (~3 %) near arrival, and exact 1.0 settle at u=1.
function spring(u, zeta, omega, kick) {
    if (u <= 0)
        return 0
    if (u >= 1)
        return 1
    const norm = rawSpring(1, zeta, omega, kick)
    return norm !== 0 ? rawSpring(u, zeta, omega, kick) / norm : u
}

function dSpring(u, zeta, omega, kick) {
    const eps = 0.002
    const a = Math.max(0, u - eps)
    const b = Math.min(1, u + eps)
    return b > a ? (spring(b, zeta, omega, kick) - spring(a, zeta, omega, kick)) / (b - a) : 1
}

function cubic1D(p0, p1, p2, p3, s) {
    const m = 1 - s
    return m * m * m * p0 + 3 * m * m * s * p1 + 3 * m * s * s * p2 + s * s * s * p3
}

function dCubic1D(p0, p1, p2, p3, s) {
    const m = 1 - s
    return 3 * m * m * (p1 - p0) + 6 * m * s * (p2 - p1) + 3 * s * s * (p3 - p2)
}

function pointAt(p0, p1, p2, p3, s) {
    return Qt.point(cubic1D(p0.x, p1.x, p2.x, p3.x, s),
                    cubic1D(p0.y, p1.y, p2.y, p3.y, s))
}

function tangentAt(p0, p1, p2, p3, s) {
    return Qt.point(dCubic1D(p0.x, p1.x, p2.x, p3.x, s),
                    dCubic1D(p0.y, p1.y, p2.y, p3.y, s))
}
