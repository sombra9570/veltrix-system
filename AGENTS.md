<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

## Veltrix: pantallas

Toda pantalla nueva o cambiada sigue `BRAND_KIT.md` (sección "Pantallas fluidas") y se comprueba con `scripts/auditoria-fluidez.js` antes de darla por terminada.

## Veltrix: imágenes

Toda imagen que se sube, en cualquier pantalla, rubro o rol, se comprime y se le baja la resolución antes de subirla, con las funciones de `src/app/dashboard/image.ts`: `compressImage` (por defecto lado mayor 1280 px y ~250 KB), `prepareLogo` para logos (también SVG, que se guarda como imagen liviana) y `makeThumb` para miniaturas. Nunca se sube el archivo original. Los buckets solo aceptan WebP/JPEG/PNG de hasta 1 MB.
