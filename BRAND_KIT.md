# Kit de marca y reglas visuales de Veltrix

Ver en vivo: `/marca` (no aparece en buscadores).

## Colores
Marca `blue-600` (hover `blue-500`, fuerte `blue-700`) · Éxito `emerald-600` · Aviso `amber-500` · Peligro `red-600` · Neutros `slate`. Modo claro y oscuro siempre en pareja (`dark:`).
## Letra
Geist (con Arial de respaldo). Título de página `ui.title` (20 → 24 px, extrabold) · sección `text-lg font-extrabold` · texto `text-sm` · apoyo `text-xs` (mínimo 12 px, nada de `text-[10px]/[11px]`).
## Piezas (usar siempre estas)
- `Card` (`dashboard/shell`): `rounded-2xl`, relleno `p-4` en celular y `p-5` en pantalla grande.
- Botones: `ui.btnPrimary`, `ui.btnGhost`, `ui.btnOk`, `ui.btnDanger` (alto mínimo 44 px en celular).
- `PageTitle`, `Pill` (ok, warn, error, info, neutral), `Loading`, `Empty` (`dashboard/kit`).
## Esquinas, espacios y ancho
Tarjetas `rounded-2xl` · campos y botones `rounded-xl` · píldoras `rounded-full`. Entre bloques `space-y-4`, dentro de listas `space-y-2`. Contenido `max-w-5xl`, formularios `max-w-xl`.
## Equipos modestos y pantallas distintas
Sin desenfoques ni sombras pesadas; sin animación si el equipo pide menos movimiento; campos de 16 px en celular; contenido que nunca se desborda a los lados; se prueba desde 320 px de ancho.
## Pantallas fluidas (obligatorio en toda pantalla, también en las nuevas)
Ninguna pantalla se cuelga, salta, se parte, se pixela ni se sale de los lados, en celular de 320 px, celular común, tablet y computador.
- **Cargando:** nunca "Un momento…" suelto ni cifras en 0 mientras llegan los datos. Usar `Loading` (pantalla), `Loading list` (lista) o `Skel` (un hueco gris del mismo tamaño que lo que va a llegar) de `dashboard/kit`. Lo que aparece después ocupa el mismo lugar: la pantalla no salta.
- **Estados:** distinguir "cargando" de "vacío" (`undefined`/`null` = cargando, `[]` = vacío). Si la carga falla, mostrar el mensaje, no dejar el hueco gris para siempre.
- **Cifras y montos grandes:** `FitText` (una sola línea; la letra se achica si no cabe). Además, `FitGuard` (en `app/layout.tsx`) evita en toda la app que una cifra, título o texto en negrita se parta a la mitad de una palabra.
- **Pantallas internas** (lista → cliente → cuenta, menú de mosaicos → sección): `useScrollMemory(clave)` de `dashboard/scroll-memory`. Cada pantalla nueva empieza arriba y al volver se regresa al mismo punto. En pantallas con lista y detalle lado a lado en computador, usar `useDesk()` para no mover la página ahí.
- **Menús principales de mosaicos:** siempre dentro de `TileGrid` (`dashboard/collector/tiles`). Todo el menú cabe en la pantalla del celular sin bajar (hasta 320 × 568): si no entra con su tamaño normal, los mosaicos se reparten el alto, y con más de 8 pasan a 3 columnas. Las listas, formularios y reportes sí bajan, porque su largo depende de los datos.
- **Registro y asistentes paso a paso:** una pregunta por pantalla, sin deslizar en el celular (probado en 320 × 568, 375 × 667 y 390 × 844). Para celulares bajos están las variantes `short:` (alto ≤ 740 px: menos espacio y letra) y `tiny:` (alto ≤ 600 px: se ocultan las explicaciones largas).
- **Hojas y paneles fijos:** mientras están abiertos, la pantalla de atrás no se mueve (`Sheet` ya lo hace).
- **Avisos que llegan después** (prueba, pagos, retención): no deben empujar lo que ya se ve. Mostrarlos junto con el contenido o dentro de él.
- **Al cambiar un filtro o periodo:** se queda lo anterior (atenuado) hasta que llega lo nuevo; la tarjeta no se encoge.
- **Cuadrículas:** una cuadrícula sin columnas en celular queda en una columna firme (regla de `globals.css`). No usar anchos fijos mayores a 300 px.
- **Imágenes:** con su tamaño fijo y suficiente resolución (logos de 512 px).

**Cómo se comprueba:** abrir la app con el rol a revisar en tamaño celular (360 × 780 y 320 × 640), pegar `scripts/auditoria-fluidez.js` en la consola. Toda pantalla debe salir ✅: salto < 0,05, nada fuera de los lados, ninguna palabra partida, ninguna imagen pixelada, sin errores, sin pausas > 200 ms.
