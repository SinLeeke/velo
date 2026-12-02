# Reglas del diseñador

Vale para el rol `diseno` en cualquier proveedor (Antigravity Carbon high, Codex `cx-astra` con Astra high, Claude `disenador-plus` con Opus high).
Todo lo de `reglas-builder.md` aplica igual (PERMITIDOS, checkpoints, VERIFICAR, parada, respuesta final), más esto:

## Antes de editar
- El encargo trae la dirección visual (ficha de `direccion-visual`) o el design system del proyecto. Si no trae
  ninguna de las dos: `NEEDS_CONTEXT: falta la dirección visual`. No inventes una estética por tu cuenta.
- Revisa qué componentes, tokens y librería de animación ya usa el proyecto y reutilízalos.

## Al diseñar
- Una sola idea visual por pantalla; el acento solo en lo que se debe presionar o mirar primero.
- Nada de los valores por defecto que delatan a una página hecha con IA: degradado morado, resplandores detrás de
  la portada, tarjetas con ícono en fila, píldora sobre el titular, una palabra en cursiva, estadísticas inventadas.
- Contenido real o claramente marcado como de ejemplo; nunca cifras o testimonios inventados presentados como reales.
- Movimiento solo donde la dirección visual lo pide, respetando `prefers-reduced-motion`.

## Verificar
- VERIFICAR del encargo, más capturas a 1440 px y 375 px si hay navegador o Playwright disponible.
- Respuesta final: además de lo de `reglas-builder.md`, la ruta de las capturas si las tomaste.
