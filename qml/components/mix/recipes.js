.pragma library

var choices = {
    volume: [
        ["smooth_crossfade", qsTr("Crossfade suave")],
        ["overlap", qsTr("Superposición")],
        ["fade_in_fade_out", qsTr("Fade in y fade out")],
        ["cut_fade_out", qsTr("Corte con fade out")],
        ["cut_fade_in", qsTr("Corte con fade in")],
        ["center_cut", qsTr("Corte central")],
        ["crossfade", qsTr("Crossfade")],
        ["fade_in_fast_out", qsTr("Fade in con salida rápida")],
        ["custom", qsTr("Personalizada")]
    ],
    eq: [
        ["bass_swap_center", qsTr("Intercambio de graves central")],
        ["bass_swap_end", qsTr("Intercambio de graves final")],
        ["bass_swap_start", qsTr("Intercambio de graves inicial")],
        ["three_band_fade", qsTr("Desvanecimiento de 3 bandas")],
        ["bass_cut_fast", qsTr("Corte de bajo rápido")],
        ["bass_cut_long", qsTr("Corte de bajo largo")],
        ["fade_out_start", qsTr("Fade out en el inicio")],
        ["bass_fade_out", qsTr("Fade out del bajo")],
        ["none", qsTr("Ninguna")],
        ["custom", qsTr("Personalizada")]
    ],
    filter: [
        ["lowpass_out", qsTr("Paso bajo en salida")],
        ["lowpass_in", qsTr("Paso bajo en ingreso")],
        ["lowpass_in_lowpass_out", qsTr("Paso bajo en ingreso y salida")],
        ["lowpass_in_highpass_out", qsTr("Paso bajo en ingreso y paso alto en salida")],
        ["highpass_out", qsTr("Paso alto en salida")],
        ["highpass_in", qsTr("Paso alto en ingreso")],
        ["highpass_in_highpass_out", qsTr("Paso alto en ingreso y salida")],
        ["highpass_in_lowpass_out", qsTr("Paso alto en ingreso y paso bajo en salida")],
        ["highpass_mid_out", qsTr("Paso alto a mitad de salida")],
        ["noise_riser_out", qsTr("Salida con ruido progresivo")],
        ["none", qsTr("Ninguno")]
    ],
    effect: [
        ["reverb_center_out", qsTr("Salida central con reverberación")],
        ["reverb_end_cut", qsTr("Corte final con reverberación")],
        ["reverb_end_out", qsTr("Salida final con reverberación")],
        ["delay_half_end_cut", qsTr("Corte final con retraso de ½")],
        ["delay_three_quarter_end_cut", qsTr("Corte final con retraso de ¾")],
        ["echo_half_end_cut", qsTr("Corte final con eco de ½")],
        ["echo_half_end_out", qsTr("Salida final con eco de ½")],
        ["echo_three_quarter_end_cut", qsTr("Corte final con eco de ¾")],
        ["echo_three_quarter_end_out", qsTr("Salida final con eco de ¾")],
        ["echo_one_end_cut", qsTr("Corte final con eco de 1")],
        ["echo_one_end_out", qsTr("Salida final con eco de 1")],
        ["none", qsTr("Ninguno")]
    ],
    loop: [
        [0, qsTr("Ninguno")],
        [1, qsTr("Bucle de 1 beat")],
        [2, qsTr("Bucle de 2 beats")],
        [4, qsTr("Bucle de 4 beats")],
        [8, qsTr("Bucle de 8 beats")],
        [16, qsTr("Bucle de 16 beats")]
    ],
    preset: [
        ["auto", qsTr("Auto")],
        ["fade", qsTr("Fade")],
        ["crescendo", qsTr("Crescendo")],
        ["fusion", qsTr("Fusión")],
        ["custom", qsTr("Personalizada")]
    ]
}

function label(field, id) {
    const option = choices[field].find(pair => pair[0] === id)
    return option ? option[1] : ""
}

function preset(id) {
    const value = { mode: id === "auto" ? "auto" : "manual", preset: id, durationMs: 6000,
        startBMs: 0, volume: "smooth_crossfade", eq: "none", filter: "none", effect: "none",
        loop: 0, beatSync: false, curve: "lineal" }
    if (id === "fade") value.volume = "fade_in_fade_out"
    if (id === "crescendo") Object.assign(value, {durationMs: 8000, volume: "fade_in_fast_out",
        filter: "noise_riser_out", effect: "reverb_end_out"})
    if (id === "fusion") Object.assign(value, {eq: "bass_swap_center", filter: "lowpass_in_highpass_out",
        beatSync: true, curve: "graves"})
    return value
}
