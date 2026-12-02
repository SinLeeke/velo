.pragma library

function clamp(x) { return Math.max(0, Math.min(1, x)) }
function smooth(x) { x = clamp(x); return x*x*(3-2*x) }
function edge(t, at, width) { return smooth((t-at)/width + 0.5) }
function up(t) { return Math.sin(clamp(t)*Math.PI/2) }
function down(t) { return Math.cos(clamp(t)*Math.PI/2) }

// Mirror the normalized volume and bass gains of the player DSP.
function volume(id, t, ramp) {
    switch (id) {
    case "overlap": return [1-edge(t,1-ramp,ramp), edge(t,ramp/2,ramp)]
    case "fade_in_fade_out": return [down(2*t), up(2*t-1)]
    case "cut_fade_out": return [down(t), edge(t,ramp/2,ramp)]
    case "cut_fade_in": return [1-edge(t,1-ramp,ramp), up(t)]
    case "center_cut": { const b = edge(t,0.5,ramp); return [1-b,b] }
    case "crossfade": return [1-t,t]
    case "fade_in_fast_out": return [down(t*2),up(t)]
    default: return [down(t),up(t)]
    }
}
function bass(id, t, ramp, vol) {
    switch (id) {
    case "none": return [null,null]
    case "bass_cut_fast": return [1-edge(t,0.15,ramp), vol[1]]
    case "bass_cut_long": return [1-edge(t,0.6,ramp), vol[1]]
    case "fade_out_start": return [1-smooth(t/0.25),vol[1]]
    case "bass_fade_out": return [1-smooth(t),vol[1]]
    default: {
        const at = {bass_swap_start:0.25,bass_swap_end:0.75,three_band_fade:0.7}[id] || 0.5
        const b = edge(t,at,ramp)
        return [1-b,b]
    }
    }
}
// Log frequency axis (20 Hz to 20 kHz); the noise riser shows its level.
function filter(id, t, lane) {
    if (id === "noise_riser_out") return lane === 0 ? t : null
    const side = lane === 0 ? "out" : "in"
    if (!id.includes(side)) return null
    const low = id.includes("lowpass_" + side)
    const phase = id === "highpass_mid_out" ? clamp(2*t-1) : t
    const fraction = lane === 0 ? phase : 1-phase
    return low ? 1 - fraction*Math.log(20000/300)/Math.log(1000)
               : fraction*Math.log(1500/20)/Math.log(1000)
}
function sample(recipe) {
    const curves = [[],[],[],[],[],[]]
    for (let i = 0; i <= 120; ++i) {
        const t = i/120
        const vol = volume(recipe.volume,t,20/recipe.durationMs)
        const eq = bass(recipe.eq,t,75/recipe.durationMs,vol)
        const values = vol.concat(eq,[filter(recipe.filter,t,0),filter(recipe.filter,t,1)])
        for (let k = 0; k < curves.length; ++k) curves[k].push(values[k])
    }
    return curves
}
