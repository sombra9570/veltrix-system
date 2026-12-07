# Veltrix

Sistema de gestión para negocios (SaaS multiempresa): ventas, caja, inventario, clientes y crédito, personal y permisos,
con extensiones por rubro (restaurante, moda, taller, cobranza en calle, delivery y tienda virtual).

- Arquitectura y dónde está cada cosa: [`docs/ARQUITECTURA.md`](docs/ARQUITECTURA.md)
- Cómo se cambia la base de datos: [`docs/CAMBIOS-BASE-DE-DATOS.md`](docs/CAMBIOS-BASE-DE-DATOS.md)
- Versión actual de la base, por tema: [`supabase/schema/INDICE.md`](supabase/schema/INDICE.md)
- Seguridad: [`SEGURIDAD.md`](SEGURIDAD.md) · Diseño de pantallas: [`BRAND_KIT.md`](BRAND_KIT.md) · Pendientes: [`PENDIENTES.md`](PENDIENTES.md)

## Desarrollo

```bash
npm install
npm run dev          # http://localhost:3000
npx tsc --noEmit     # revisión de tipos antes de publicar
```

Variables de entorno: las de Supabase (`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`) y las de servidor que se
configuran en Vercel. Cada push a `master` se publica en Vercel.
