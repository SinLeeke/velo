# Cerebro — Velo

Máximo ~60 líneas. Solo lo que NO se deduce leyendo el código.

## Estado
- 2026-12-01 — Base: main = origin/main = v0.9.3 (08a9218). Épica "Velo premium": Home, shuffle, cola,
  DJ/Mixear, Livi (rediseño + pedidos), tema Glass, animaciones y accesibilidad.
- Rama de trabajo: velo-premium. Glass parcial guardado en rama glass-wip (2 commits de agy-ui-G1), se retoma al final.
- 02-12 00:30: ola 2 verificada SIN commit (Rust verde; QML 302/302): M0 mix, B1 cola/shuffle/búsqueda→radio, L1 sets+voz, H1 Home+Ajustes.
- 02-12 05:55: COMMIT c0a19e0 en rama local `test` (verde: Rust workspace, QML 378/378, contraste 6/6). Hechos además:
  M3a datos, M3b DSP (sin preview), V5 vuelo+Reproduciendo (cuelgue arreglado), P5b pantallas.
- 02-12 17:40: ÉPICA CERRADA en `test` (c66c4c2 M3c, 36897d3 Glass+P5c, 21174b0 M3d preescucha+Q1 autoplay/DJ playlist, T1 transiciones).
  Verde: Rust workspace, QML 407/407, contraste 6/6. Falta el usuario: probar la app, rendimiento, analysis_probe real, merge.
  Frágil: ListView populate/add transitions bloquean crear filas y rompen Tab (PodcastPage usa entrada por delegado).
- Síntomas del usuario (01-12): Livi pone siempre la misma música y el mismo diálogo; Spotify ya no usa solo
  la voz Livi (hay más voces); al reproducir un tema de la búsqueda, la cola = resto de resultados en el mismo
  orden (ni shuffle real ni relacionadas). Ver search.rs:618 (play carga 1 pista) y dj.rs:288-372 (nonce/huella).
- Pedidos extra del usuario (01-12): elegir entre muchas voces del DJ; editor de transiciones (Mixear por
  par de canciones, automático o manual) para armar "playlists épicas"; saludo grande por hora en la Home
  (texto fijo en .orquestar/tareas/home-frases.md); Home y Ajustes coherentes con el resto de la app.
- Temas de color (pedido 01-12): presets con colorimetría cuidada (contraste validado por script), además de Glass.
- Spotify Desktop 1.311 (instalado, WindowsApps) trae en xpui.spa el editor de mezcla de playlists y Prompted
  Playlists; scout-R1-codex extrae los contratos (resultado → base de M1 y P1).
- scout-R1 (01-12): mezcla oficial = transición por par (modos auto/custom/preset; durationBars/Ms, startAMs/BMs,
  speedB, isBeatmatched, bpmA/B; EQ BassCrossfade; looping none…sixteenBeat/halvingEnd), guardada por playlist
  (formatListAttributes "automix.auto_transition_recipe", protobuf base64). Análisis vía extended metadata:
  BEATS, THREEBAND_WAVEFORMS, AUDIO_ATTRIBUTES_V2. Endpoints de escritura y Prompted Playlists (writePrompt)
  están en la capa nativa, no en el JS. Voces y pedidos al DJ: no están en escritorio. Log: logs/scout-R1-codex.log.
- scout-R2 (01-12): Spotify oficial al tocar un tema de búsqueda reproduce SOLO esa URI (featureIdentifier
  "search") y luego sigue el autoplay (radio, provider "autoplay"); ajuste autoPlay; shuffle on/off/smart; cola =
  current/nextUp/queued con add/insert/reorder/remove/clear. Log: logs/scout-R2-codex.log.

## Decisiones
- 2026-12-01 — Prioridades del usuario: las animaciones y el estilo propio son el alma de Velo; rendimiento y poco
  consumo de recursos son requisito (efectos pausados en segundo plano y en Modo rendimiento, sin bucles ociosos).
- 2026-12-01 — Pedidos a Livi: ruta 3 (búsqueda → semillas → radio Apollo) + Livi anuncia con client-tts; no hay endpoint verificado de DJ requests (scout-L0).
- 2026-12-01 — Sin docs TRD/APP-FLOW/TESTING/PLAN — el usuario no eligió ninguno; no volver a preguntar.
- 2026-12-01 — Fallas de Home/shuffle/cola/DJ: las diagnostica un agente con tests que las reproducen; el jefe decide el arreglo.
- 2026-12-01 — Livi: rediseño visual + pedidos por texto si Spotify expone un endpoint (investigar antes de construir).
- 2026-12-01 — Glass: interruptor aparte que se combina con sistema/claro/oscuro; se apaga en Modo rendimiento.
- 2026-12-01 — Paralelo con Codex y Antigravity (pedido del usuario); un solo repo, archivos PERMITIDOS disjuntos.
- 2026-12-01 — velo.bundle del escritorio (07-10) es historia vieja de otro repo; no se integra.
- 2026-12-01 — Tema Glass y temas de color van AL FINAL (usuario): se aplican sobre las pantallas ya rehechas. G1 detenido sin cambios.
- 2026-12-02 — DJ: Spotify ignora nonce/requestId; sets nuevos solo siguiendo next_page_url (huellas en <config>/dj_sets.txt, últimas 8). Voces tts válidas (barrido 1-50, 55-100, 101, 150, 200): 1, 33, 35, 40.

- 2026-12-02 — Mascota Veli: compañera animada DENTRO de la ventana (no escritorio), apagada por defecto, ajuste mascotEnabled; pixel art con pixelfx. Diseño visual siempre con Opus.

## Convenciones no obvias
- Rust: `$env:QMAKE='C:\Qt\6.10.3\msvc2022_64\bin\qmake.exe'; cargo test -p <crate>` (velo-player, velo-services...).
- QML (salida a archivo, en bash no imprime): qmltestrunner -platform offscreen ... -o <ruta>,txt. Antes: `C:\Qt\6.10.3\msvc2022_64\bin\qmltestrunner.exe -import qml/mock -import qml -input qml/preview/tests[/tst_X.qml]`.
- Comentarios del código en inglés en QML, español en Rust; textos de UI en español con qsTr.
- Contraste documentado en Theme.qml (texto ≥4.5:1, bordes ≥3:1); todo tema nuevo lo respeta.
- Movimiento: respetar Reducir movimiento y Modo rendimiento (ver DjHalo.qml, components/motion).
- Skills por tarea (leer ~/.agents/skills/<nombre>/SKILL.md; son de web, aplicar el principio en QML):
  Glass/estilo: apple-design · animación: animate, choreograph, emil-design-eng · auditoría de movimiento:
  find-animation-opportunities, improve-animations, review-animations · rendimiento: animation-performance ·
  bugs: systematic-debugging + test-driven-development · cierre: verification-before-completion · textos de UI: humanizer.

## Cuidado
- crates/player/src/dj.rs usa servicios internos de Spotify (lexicon-session-provider, client-tts); nunca loguear tokens/URLs firmadas/SSML.
- third_party/librespot-connect es vendorizado: no tocar salvo tarea explícita.
