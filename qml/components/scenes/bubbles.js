.pragma library

// The masses of glass of «Cristal» as bodies that weigh: GlassScene steps them once per frame and hands
// them to the shaders packed in matrices (glass_field.glsl draws them as one liquid surface).
//
// Units: half the cover's side, from its centre, y down; seconds. A body is a centre with speed and a
// stretch (half the way from its tail to its head) that rings like jelly. Two that touch grow a neck
// (a bond), sink into each other, and when they are pulled apart it thins until it snaps: both ends
// recoil and what was left of it is a droplet, which goes back to the nearest mass.
// Every number that is a matter of feel comes from Theme.bubbles.feel (`F` here).

const TAU = 6.28318530718
const BODIES = 7, NECKS = 6, DROPS = 3, SLOTS = 16
// Big ones first. `hue`: from trio.a to trio.b; `pop`: how much of trio.pop (one small body only).
const SIZE = [0.56, 0.46, 0.38, 0.31, 0.25, 0.20, 0.14]
const LONG = [0.42, 0.70, 0.30, 0.55, 0.20, 0.10, 0.05]     // resting half length, x its radius
const HUE = [0.12, 0.92, 0.55, 0.0, 1.0, 0.45, 0.30]
const POP = [0, 0, 0, 0, 0, 1, 0]

function hyp(x, y) { return Math.sqrt(x * x + y * y) }      // Math.hypot is several times slower here
function clamp(v, lo, hi) { return v < lo ? lo : v > hi ? hi : v }
function smooth(lo, hi, v) { const t = clamp((v - lo) / (hi - lo), 0, 1); return t * t * (3 - 2 * t) }

function make() {
    const s = { bodies: [], bonds: [], drops: [], apart: [], hand: { x: 0, y: 0, vx: 0, vy: 0, on: false, down: false, seen: false },
                held: -1, gx: 0, gy: 0, shake: 0, lastVx: 0, lastVy: 0, ages: [1, 1, 1], ring: { x: 0, y: 0, age: 1, amp: 0, wait: 0 },
                time: 0, placed: false }
    for (let i = 0; i < BODIES; ++i)
        s.bodies.push({ x: 0, y: 0, vx: 0, vy: 0, sx: 0, sy: 0, ux: 0, uy: 0, r0: SIZE[i], r: SIZE[i], m: 1,
                        hx: 0, hy: 0, free: 1, ax: 0, ay: 0, tx: 0, ty: 0, inside: false })
    for (let i = 0; i < DROPS; ++i)
        s.drops.push({ on: false, x: 0, y: 0, vx: 0, vy: 0, sx: 0, sy: 0, ux: 0, uy: 0, r0: 0, r: 0, age: 0, gone: 0, hue: 0, pop: 0 })
    for (let i = 0; i < BODIES * BODIES; ++i)
        s.apart.push(0)
    return s
}

// Where each body would like to be: round the cover, near its rim or farther out, never two together
// (a golden angle between them, all turning the same way). `e`: the room (see GlassScene.room()).
function home(b, i, e) {
    let a = TAU * (i * 0.381966 + 0.30 * e.roam + 0.03)
    a -= e.lean * 0.95 * Math.sin(a)        // more of them where the window has more room
    const cx = Math.cos(a), cy = Math.sin(a)
    const roomX = cx > 0 ? e.right : -e.left, roomY = cy > 0 ? e.bottom : -e.top
    const rim = e.round ? 1 : Math.min(1.25, 1 / Math.max(Math.abs(cx), Math.abs(cy)))
    const far = Math.min(roomX / Math.max(0.05, Math.abs(cx)), roomY / Math.max(0.05, Math.abs(cy)))
    const out = 0.5 - 0.5 * Math.cos(TAU * (e.roam * (0.7 + 0.09 * i) + i * 0.618))
    // The biggest leans on the cover's glass; the others are beads of their own, near it or far out.
    const near = rim + (i === 0 ? 0.35 * b.r0 : 0.26 + 0.95 * b.r0)
    const d = near + Math.max(0, far - near - 0.7 * b.r0) * (i === 0 ? 0.45 : 0.85) * out
    b.hx = cx * d
    b.hy = cy * d
}

function place(s, e, F) {
    s.bonds = []
    for (let i = 0; i < BODIES; ++i) {
        const b = s.bodies[i]
        home(b, i, e)
        b.x = b.hx; b.y = b.hy
    }
    s.placed = true
    for (let i = 0; i < 90; ++i)      // let it find its rest: the first picture is already liquid
        sub(s, 1 / 40, e, F)
}

function pick(s, x, y, slop) {
    let best = -1, near = slop
    for (let i = 0; i < BODIES; ++i) {
        const b = s.bodies[i]
        const l2 = Math.max(1e-6, 4 * (b.sx * b.sx + b.sy * b.sy))
        const t = clamp(((x - b.x) * 2 * b.sx + (y - b.y) * 2 * b.sy) / l2, -0.5, 0.5)
        const d = hyp(x - b.x - 2 * t * b.sx, y - b.y - 2 * t * b.sy) - b.r
        if (d < near) { near = d; best = i }
    }
    return best
}
function grab(s, x, y) {
    s.held = pick(s, x, y, 0.10)
    s.shake = 0
    if (s.held < 0)
        return false
    const b = s.bodies[s.held]
    s.gx = (x - b.x) * 0.7
    s.gy = (y - b.y) * 0.7
    ring(s, x, y, 0.55)
    return true
}
function release(s, F) {
    if (s.held >= 0) {
        const b = s.bodies[s.held]
        b.vx *= F.fling; b.vy *= F.fling
    }
    s.held = -1
}
function ring(s, x, y, amp) {
    if (s.ring.wait > 0 && amp < 0.5)
        return
    s.ring.x = x; s.ring.y = y; s.ring.age = 0; s.ring.amp = amp; s.ring.wait = 0.28
}

// Those joined to body `i`, itself included.
function cluster(s, i) {
    const all = [i]
    for (let k = 0; k < all.length; ++k)
        for (const n of s.bonds) {
            const o = n.a === all[k] ? n.b : n.b === all[k] ? n.a : -1
            if (o >= 0 && all.indexOf(o) < 0) all.push(o)
        }
    return all
}
function bonded(s, a, b) {
    for (const n of s.bonds)
        if (n.a === a && n.b === b) return n
    return null
}

function snap(s, n, force, F) {
    const a = s.bodies[n.a], b = s.bodies[n.b]
    const dx = b.x - a.x, dy = b.y - a.y, d = Math.max(1e-4, hyp(dx, dy)), nx = dx / d, ny = dy / d
    const gap = Math.max(0.10, d - reach(a, nx, ny) - reach(b, nx, ny))
    // The two ends run back into their masses...
    const kick = F.recoil * force
    a.vx -= nx * kick * a.im; a.vy -= ny * kick * a.im
    b.vx += nx * kick * b.im; b.vy += ny * kick * b.im
    a.ux -= nx * kick * 2.2; a.uy -= ny * kick * 2.2
    b.ux += nx * kick * 2.2; b.uy += ny * kick * 2.2
    // ... and the thread between them is a droplet, still as long as it was.
    const along = reach(a, nx, ny) + 0.5 * gap
    drop(s, a.x + nx * along, a.y + ny * along, 0.5 * (a.vx + b.vx) - ny * 0.25 * force, 0.5 * (a.vy + b.vy) + nx * 0.25 * force,
         nx * gap * 0.42, ny * gap * 0.42, clamp(0.055 + 0.11 * Math.min(a.r0, b.r0), 0.07, 0.11),
         0.5 * (HUE[n.a] + HUE[n.b]), 0.5 * (POP[n.a] + POP[n.b]))
    s.bonds.splice(s.bonds.indexOf(n), 1)
    s.apart[n.a * BODIES + n.b] = s.held === n.a || s.held === n.b ? 0.6 : 2.6
}
function drop(s, x, y, vx, vy, sx, sy, r, hue, pop) {
    let d = s.drops[0]
    for (const o of s.drops) {
        if (!o.on) { d = o; break }
        if (o.age > d.age) d = o
    }
    d.on = true; d.x = x; d.y = y; d.vx = vx; d.vy = vy; d.sx = sx; d.sy = sy; d.ux = 0; d.uy = 0
    d.r0 = r; d.r = r; d.age = 0; d.gone = 0; d.hue = hue; d.pop = pop
}

// How far a body reaches in a direction.
function reach(b, nx, ny) { return b.r + Math.abs(b.sx * nx + b.sy * ny) }
// The radius it has left once stretched: what it holds does not change.
function thin(r0, l) { return (-4 * l + Math.sqrt(16 * l * l + 39.4784 * r0 * r0)) / 6.2832 }

function step(s, dt, e, F) {
    if (!s.placed)
        place(s, e, F)
    // The hand's speed, from one frame to the next.
    const h = s.hand
    if (h.on && dt > 0) {
        const vx = h.seen ? (h.x - h.px) / dt : 0, vy = h.seen ? (h.y - h.py) / dt : 0
        const k = 1 - Math.exp(-dt / 0.03), top = Math.min(1, 14 / Math.max(1e-3, hyp(vx, vy)))
        h.vx += (vx * top - h.vx) * k
        h.vy += (vy * top - h.vy) * k
        h.fromX = h.seen ? h.px : h.x; h.fromY = h.seen ? h.py : h.y
        h.px = h.x; h.py = h.y
        h.seen = true
    } else {
        h.vx = 0; h.vy = 0; h.seen = false
    }
    touch(s, dt, F)
    // A beat strikes the cover's rim: the masses near it feel the blow.
    const ages = [e.waves.x, e.waves.y, e.waves.z], at = [e.spots.x, e.spots.y, e.spots.z]
    for (let k = 0; k < 3; ++k) {
        if (ages[k] < s.ages[k] - 0.2 && e.wake > 0) {
            const a = TAU * at[k], bx = Math.sin(a), by = -Math.cos(a)
            for (const b of s.bodies) {
                const dx = b.x - bx, dy = b.y - by, d = hyp(dx, dy) + 0.2, w = F.beat * Math.exp(-1.6 * d) * e.wake
                b.vx += dx / d * w; b.vy += dy / d * w
                b.ux += dx / d * w * 2; b.uy += dy / d * w * 2
            }
        }
        s.ages[k] = ages[k]
    }
    for (let i = 0; i < BODIES; ++i)
        home(s.bodies[i], i, e)
    // One step up to 60 Hz; a frame that came late is walked in several.
    const n = Math.max(1, Math.min(3, Math.ceil(dt * 59)))
    for (let k = 0; k < n; ++k)
        sub(s, dt / n, e, F)
    s.ring.age = Math.min(1, s.ring.age + dt / 0.95)
    s.ring.wait -= dt
}

// What the hand does once per frame: a ripple where it enters, a cut across a neck, a shake.
function touch(s, dt, F) {
    const h = s.hand, speed = hyp(h.vx, h.vy)
    for (let i = 0; i < BODIES; ++i) {
        const b = s.bodies[i], in0 = h.on && hyp(h.x - b.x, h.y - b.y) < b.r + hyp(b.sx, b.sy) * 0.6
        if (in0 && !b.inside && speed > 0.6 && s.held < 0)
            ring(s, h.x, h.y, Math.min(0.42, 0.12 + 0.05 * speed))
        b.inside = in0
    }
    if (s.held < 0 && h.on && speed > F.cutSpeed)
        for (let k = s.bonds.length - 1; k >= 0; --k) {
            const n = s.bonds[k], a = s.bodies[n.a], b = s.bodies[n.b]
            if (n.gap > 0.02 && crosses(h.fromX, h.fromY, h.x, h.y, a.x, a.y, b.x, b.y))
                snap(s, n, 1.2, F)
        }
    // Turning back again and again, fast, while it is held.
    if (s.held >= 0) {
        const back = -(h.vx * s.lastVx + h.vy * s.lastVy)
        s.shake = Math.max(0, s.shake - 2.4 * dt) + (back > 0.4 ? 0.55 * Math.min(1, Math.sqrt(back) / 3) : 0)
        if (back > 0.4 || speed > 1.2) { s.lastVx = h.vx; s.lastVy = h.vy }
        if (s.shake > 1) {
            s.shake = 0
            const held = s.bodies[s.held]
            let broke = 0
            for (const i of cluster(s, s.held))
                for (let k = s.bonds.length - 1; k >= 0; --k)
                    if (s.bonds[k].a === i || s.bonds[k].b === i) { snap(s, s.bonds[k], 2.4, F); ++broke }
            for (let k = broke; k < 2; ++k) {       // alone, it splashes
                const a = TAU * (0.13 + s.time * 0.61 + 0.5 * k)
                drop(s, held.x + Math.cos(a) * held.r, held.y + Math.sin(a) * held.r, held.vx * 0.4 + Math.cos(a) * 2.6, held.vy * 0.4 + Math.sin(a) * 2.6,
                     Math.cos(a) * 0.12, Math.sin(a) * 0.12, 0.10, HUE[s.held], POP[s.held])
            }
        }
    } else {
        s.lastVx = 0; s.lastVy = 0
    }
}
function crosses(ax, ay, bx, by, cx, cy, dx, dy) {
    const o = (px, py, qx, qy, rx, ry) => (qx - px) * (ry - py) - (qy - py) * (rx - px)
    return o(ax, ay, bx, by, cx, cy) * o(ax, ay, bx, by, dx, dy) < 0 && o(cx, cy, dx, dy, ax, ay) * o(cx, cy, dx, dy, bx, by) < 0
}

function sub(s, dt, e, F) {
    const h = s.hand, speed = hyp(h.vx, h.vy), pushing = h.on && s.held < 0
    s.time += dt
    for (let i = 0; i < BODIES; ++i) {
        const b = s.bodies[i], grown = b.r0 * (1 + F.bassSwell * e.jelly)
        const len = hyp(b.sx, b.sy)
        b.r = thin(grown, len)
        b.m = b.r0 * b.r0 / 0.16
        b.im = clamp(1 / b.m, 0.4, 3)
        b.ax = -(F.drag + e.thick) * b.vx
        b.ay = -(F.drag + e.thick) * b.vy
        // Its rest shape turns slowly; the voice makes it longer, and speed too.
        const turn = TAU * ((i % 2 ? 1 : -1) * 0.5 * e.flow + 0.37 * i + 0.1), long = b.r0 * (LONG[i] + F.voiceStretch * e.voice)
        b.tx = Math.cos(turn) * long + b.vx * F.trail
        b.ty = Math.sin(turn) * long * 0.7 + b.vy * F.trail

        if (i === s.held) {
            b.free = 0
            const dx = h.x - s.gx - b.x, dy = h.y - s.gy - b.y, w = F.hold / Math.sqrt(0.5 + 0.5 * b.m)
            b.ax += w * w * dx - 1.5 * w * b.vx
            b.ay += w * w * dy - 1.5 * w * b.vy
            b.tx += dx * 0.75; b.ty += dy * 0.75
        } else {
            b.free = Math.min(1, b.free + dt / F.homecoming)
            const dx = b.hx - b.x, dy = b.hy - b.y, d = Math.max(1e-4, hyp(dx, dy))
            const pull = F.home * Math.min(1, d / 0.7) * b.free * b.free
            b.ax += dx / d * pull
            b.ay += dy / d * pull
            // Not hidden behind the cover: its centre is led out by the nearest side.
            const inX = 0.98 - Math.abs(b.x), inY = 0.98 - Math.abs(b.y)
            if (inX > 0 && inY > 0) {
                if (inX < inY) b.ax += (b.x < 0 ? -1 : 1) * 5 * Math.min(0.5, inX + 0.1)
                else b.ay += (b.y < 0 ? -1 : 1) * 5 * Math.min(0.5, inY + 0.1)
            }
            if (pushing) {
                // The hand goes through and takes with it what it meets: the faster, the more.
                const px = b.x - h.x, py = b.y - h.y, pd = Math.max(1e-3, hyp(px, py)), t = 1 - pd / (b.r + len * 0.5 + F.fingers)
                if (t > 0 && speed > 0.05) {
                    const w = t * (2 - t) * Math.min(1, speed / 1.4) * Math.min(1.7, Math.sqrt(b.im))
                    b.ax += (h.vx - b.vx) * F.stir * w + px / pd * speed * F.part * w
                    b.ay += (h.vy - b.vy) * F.stir * w + py / pd * speed * F.part * w
                    b.free = Math.min(b.free, 1 - 0.9 * Math.min(1, w))
                }
                // Holding on an empty spot calls them.
                if (h.down && pd < 3.2) {
                    const c = F.call * Math.min(1, pd / 0.5) / (0.6 + 0.4 * pd)
                    b.ax -= px / pd * c; b.ay -= py / pd * c
                    b.free = Math.min(b.free, 0.3)
                }
            }
        }
        // The window's edges are soft, and they flatten what hits them.
        const m = 0.30 * b.r0
        wall(b, e.left + m - b.x, 1, 0); wall(b, b.x - e.right + m, -1, 0)
        wall(b, e.top + m - b.y, 0, 1); wall(b, b.y - e.bottom + m, 0, -1)
    }
    pairs(s, dt, F)
    for (const b of s.bodies) {
        b.vx += b.ax * dt; b.vy += b.ay * dt
        const v = hyp(b.vx, b.vy)
        if (v > 13) { b.vx *= 13 / v; b.vy *= 13 / v }
        b.x += b.vx * dt; b.y += b.vy * dt
        jelly(b, dt, F.jelly / Math.sqrt(Math.max(0.35, b.r0 / 0.5)), F.ringing)
    }
    droplets(s, dt, F)
}
function wall(b, deep, nx, ny) {
    if (deep <= 0)
        return
    const into = -(b.vx * nx + b.vy * ny)
    b.ax += nx * (60 * deep + (into > 0 ? 5 * into : 0))
    b.ay += ny * (60 * deep + (into > 0 ? 5 * into : 0))
    // Flattened by degrees: a jump here would make it tremble at the edge.
    const t = Math.min(1, deep / 0.25), thinner = 1 - 0.6 * t, wider = 1 + 0.3 * t
    b.tx *= nx ? thinner : wider; b.ty *= ny ? thinner : wider
}
function jelly(b, dt, w, z) {
    b.ux += (w * w * (b.tx - b.sx) - 2 * z * w * b.ux) * dt
    b.uy += (w * w * (b.ty - b.sy) - 2 * z * w * b.uy) * dt
    b.sx += b.ux * dt; b.sy += b.uy * dt
    const l = hyp(b.sx, b.sy), most = 1.5 * b.r0
    if (l > most) { b.sx *= most / l; b.sy *= most / l }
}

function pairs(s, dt, F) {
    for (let i = 0; i < BODIES; ++i)
        for (let j = i + 1; j < BODIES; ++j) {
            const a = s.bodies[i], b = s.bodies[j], key = i * BODIES + j
            s.apart[key] = Math.max(0, s.apart[key] - dt)
            const dx = b.x - a.x, dy = b.y - a.y, d = Math.max(1e-3, hyp(dx, dy)), nx = dx / d, ny = dy / d
            const ra = reach(a, nx, ny), rb = reach(b, nx, ny), gap = d - ra - rb
            let n = bonded(s, i, j)
            const small = Math.min(a.r0, b.r0)
            if (!n) {
                const mine = s.held === i || s.held === j
                if (gap < 0.07 && s.apart[key] <= 0 && s.bonds.length < NECKS && cluster(s, i).length + cluster(s, j).length <= (mine ? 6 : 4)) {
                    n = { a: i, b: j, age: 0, gap: gap, w: 0.02 }
                    s.bonds.push(n)
                    ring(s, a.x + nx * ra, a.y + ny * ra, mine ? 0.34 : 0.16)
                } else if (gap < 0.02) {
                    const f = 7 * Math.min(0.5, 0.02 - gap)      // it does not want another one
                    a.ax -= nx * f * a.im; a.ay -= ny * f * a.im
                    b.ax += nx * f * b.im; b.ay += ny * f * b.im
                }
                if (!n) continue
            }
            n.age += dt
            n.gap = gap
            if (s.held === i || s.held === j || (s.hand.down && s.held < 0)) n.age = Math.min(n.age, 4)
            // Surface tension: it draws them in, and tires after a while, so they part again.
            const tired = smooth(F.together, F.together + 5, n.age)
            const rest = (ra + rb) * (1 - 0.40 * smooth(0, 1.3, n.age) * (1 - tired))
            const most = F.neck + 0.60 * small
            const pull = clamp(F.tension * (1 - 0.95 * tired) * (d - rest), -5, 5)
            const slide = ((b.vx - a.vx) * nx + (b.vy - a.vy) * ny) * 2.6 * (1 - 0.6 * tired)
            const f = pull + slide
            if (i !== s.held) { a.ax += nx * f * a.im; a.ay += ny * f * a.im }
            if (j !== s.held) { b.ax -= nx * f * b.im; b.ay -= ny * f * b.im }
            // Pulled, both lean into the neck.
            const lean = clamp((gap + 0.05) / most, 0, 1) * 0.55
            point(a, nx, ny, lean * a.r0); point(b, nx, ny, lean * b.r0)
            const want = gap < 0 ? 0.50 * small : 0.50 * small * Math.pow(Math.max(0, 1 - gap / most), 1.15) + 0.022
            n.w += (want - n.w) * (1 - Math.exp(-dt / 0.07))
            if (gap > most)
                snap(s, n, 1, F)
        }
}
// Adds to a body's wanted stretch along an axis, whichever way its head is.
function point(b, nx, ny, l) {
    const k = b.sx * nx + b.sy * ny < 0 ? -l : l
    b.tx += nx * k; b.ty += ny * k
}

function droplets(s, dt, F) {
    for (const d of s.drops) {
        if (!d.on)
            continue
        d.age += dt
        const drag = Math.exp(-2.2 * dt)
        d.vx *= drag; d.vy *= drag
        let near = null, best = 1e9
        for (const b of s.bodies) {
            const g = hyp(b.x - d.x, b.y - d.y) - b.r
            if (g < best) { best = g; near = b }
        }
        const nx = near.x - d.x, ny = near.y - d.y, l = Math.max(1e-3, hyp(nx, ny))
        const want = F.recall * smooth(0.7, 2.2, d.age)
        d.vx += nx / l * want * dt; d.vy += ny / l * want * dt
        if (best < -0.02 && d.age > 0.5 && !d.gone) {
            d.gone = 1e-3
            near.ux += nx / l * 1.4; near.uy += ny / l * 1.4
        }
        if (d.gone > 0) {
            d.gone += dt / 0.35
            if (d.gone >= 1) { d.on = false; continue }
        }
        d.x += d.vx * dt; d.y += d.vy * dt
        d.tx = d.vx * F.trail; d.ty = d.vy * F.trail
        jelly(d, dt, 24, 0.20)
        d.r = thin(d.r0, hyp(d.sx, d.sy)) * (1 - clamp(d.gone, 0, 1))
    }
}

// Speed of the fastest thing: what decides whether there is still something to see.
function unrest(s) {
    let v = 0
    for (const b of s.bodies)
        v = Math.max(v, hyp(b.vx, b.vy), hyp(b.ux, b.uy))
    for (const d of s.drops)
        if (d.on) v = Math.max(v, hyp(d.vx, d.vy))
    return v
}

// The sixteen shapes in px, for the shaders: { at: [4 matrices of head xy, tail xy], as: [4 of radii, hue, pop] },
// one shape per column (Qt.matrix4x4 takes rows).
function pack(s, cx, cy, h) {
    const at = [], as = []
    const put = (x0, y0, x1, y1, ra, rb, hue, pop) => { at.push([cx + x0 * h, cy + y0 * h, cx + x1 * h, cy + y1 * h]); as.push([ra * h, rb * h, hue, pop]) }
    const none = () => put(-900, -900, -900, -900, 0.001, 0.001, 0, 0)
    for (let i = 0; i < BODIES; ++i) {
        const b = s.bodies[i]
        put(b.x + b.sx, b.y + b.sy, b.x - b.sx, b.y - b.sy, b.r * 1.08, b.r * 0.90, HUE[i], POP[i])
    }
    for (let i = 0; i < NECKS; ++i) {
        const n = s.bonds[i]
        if (!n) { none(); continue }
        const a = s.bodies[n.a], b = s.bodies[n.b], dx = b.x - a.x, dy = b.y - a.y, d = Math.max(1e-3, hyp(dx, dy))
        const la = Math.min(0.5 * d, reach(a, dx / d, dy / d) - 0.5 * a.r) / d, lb = Math.min(0.5 * d, reach(b, dx / d, dy / d) - 0.5 * b.r) / d
        put(a.x + dx * la, a.y + dy * la, b.x - dx * lb, b.y - dy * lb, n.w, n.w, 0.5 * (HUE[n.a] + HUE[n.b]), 0.5 * (POP[n.a] + POP[n.b]))
    }
    for (const d of s.drops)
        if (d.on && d.r > 0.004) put(d.x + d.sx, d.y + d.sy, d.x - d.sx, d.y - d.sy, d.r, d.r, d.hue, d.pop)
        else none()
    const sheets = list => [0, 4, 8, 12].map(k => {
        const m = []
        for (let row = 0; row < 4; ++row)
            for (let c = 0; c < 4; ++c) m.push(list[k + c][row])
        return Qt.matrix4x4(m)
    })
    return { at: sheets(at), as: sheets(as) }
}
