# Arquitectura de Veltrix

Veltrix es un SaaS de gestión para negocios. Muchas organizaciones usan la misma aplicación y la misma base de datos, pero cada una ve
solo sus datos: la separación la hace la base (políticas RLS y funciones que comprueban la organización, la empresa y la sucursal).

## Tecnología

| Parte | Qué se usa |
|---|---|
| Aplicación web | Next.js 16 (App Router) + React 19 + TypeScript + Tailwind, publicada en Vercel |
| Base de datos y acceso | Supabase: PostgreSQL 17, autenticación, almacenamiento de archivos y tiempo real |
| Lógica de negocio | Funciones de PostgreSQL (RPC) con `security definer`; la aplicación las llama con `rpc()` de `src/lib/supabase.ts` |
| Idiomas | 12 idiomas en `src/app/i18n/` (`es.ts` es la referencia) |

Casi toda regla de negocio vive en la base, no en la pantalla: la pantalla muestra y pide; la función decide si se puede.

## Organización de los datos

```
organización (cuenta que paga el plan)
 └─ empresa (razón social, moneda)
     └─ sucursal
         └─ almacén, caja, mesas…
usuarios → membresías (rol por organización, empresa o sucursal)
```

Roles: administrador (dueño), gerente, supervisor, cajero, vendedor, mesero, cocina, almacén, contador, cobrador, repartidor, etc.
Cada rol tiene permisos de **una sola acción** (`perm_catalog`); el administrador los tiene todos y los activa o apaga por rol en
**Permisos**. Cada función de la base comprueba el permiso con `has_perm` o `has_perm_company`.

## Núcleo y rubros

**Núcleo** (común a todos los negocios):
organizaciones, usuarios y permisos · productos y categorías · inventario, compras y proveedores · ventas, pagos, caja y turnos ·
clientes y crédito · gastos, cuentas y reportes · chat y avisos · planes y facturación de Veltrix.

**Rubros** (extensiones que solo usa quien tiene ese rubro):

| Rubro | Qué agrega |
|---|---|
| Restaurante | Mesas, comanda de cocina, recetas e insumos, opciones del plato, reservas, pantalla de pedidos |
| Moda | Prendas con tallas y colores (cada talla y color es un producto del núcleo agrupado por la prenda) |
| Taller | Órdenes de trabajo |
| Cobranza en calle | Rutas, cobradores, supervisores, préstamos, liquidaciones |
| Delivery | Zonas, repartidores, caja del repartidor |
| Tienda virtual | Tienda pública por negocio, menú QR, pedidos online |

Qué rubros tiene un negocio sale de su registro (`organizations.onboarding.categories`) y de sus módulos (`org_modules`).
La lista de rubros está en `src/app/business-catalog.ts`. Los servicios que el dueño enciende o apaga (propinas, tarjeta,
delivery…) están en `org_service` / `src/app/dashboard/org-services.ts`.

## Dónde está cada cosa

| Carpeta | Contenido |
|---|---|
| `src/app/` | Páginas públicas: portada, registro, ingreso, legales, `tienda/[slug]`, `mesa/`, `pantalla/[token]`, `pagar/` |
| `src/app/api/` | Rutas del servidor: IA, cobros (Paddle), notificaciones push, correo, borrado de cuentas, alta de trabajadores |
| `src/app/dashboard/<rol>/` | Pantallas de cada rol (`owner/`, `cashier/`, `waiter/`, `kitchen/`, `collector/`…). Cada carpeta es una ruta de la app. |
| `src/app/dashboard/_nucleo/` | Piezas comunes a todos los rubros: `interfaz/` (marco, menú, carga, hojas), `datos/` (formato, imágenes, tiempo real, sin conexión), `organizacion/` (sesión del trabajador, servicios, marca), `ventas/` (punto de venta, recibos), `inventario/`, `clientes/`, `comunicacion/`, `reportes/`, `ia/` |
| `src/app/dashboard/_rubros/` | Piezas de un solo rubro: `restaurante/`, `delivery/`, `taller/`, `cobranza/`, `tienda-virtual/` |
| `src/app/dashboard/owner/` | Panel del administrador, una carpeta por sección (`productos/`, `inventario/`, `permisos/`, `tienda/`…) |
| `src/lib/` | Cliente de Supabase y utilidades del servidor |
| `supabase/schema/` | Versión actual de la base, por tema (se genera sola) |
| `supabase/migrations/` | Historial de cambios de la base |
| `scripts/` | Herramientas: auditoría de fluidez de pantallas, generación del esquema |
| `docs/` | Este documento y las reglas para cambiar la base |

Otros documentos: `SEGURIDAD.md` (qué ve cada quien), `BRAND_KIT.md` (diseño de pantallas), `PENDIENTES.md`, `AGENTS.md` (reglas de imágenes y pantallas).

Las carpetas que empiezan con `_` no son rutas: Next.js las ignora al armar las direcciones de la app.

## Reglas que se cumplen en todo el código

- Toda imagen se comprime antes de subirla (`src/app/dashboard/image.ts`).
- Ningún texto de pantalla se escribe directo: se usa una clave de i18n.
- Las pantallas siguen `BRAND_KIT.md` y se revisan con `scripts/auditoria-fluidez.js`.
- Los cambios en la base siguen `docs/CAMBIOS-BASE-DE-DATOS.md`.
- Antes de publicar: `npx tsc --noEmit` y la compilación completa (`npm run build`). Sin acceso a Google Fonts se compila con
  `NEXT_FONT_GOOGLE_MOCKED_RESPONSES=scripts/fuentes-simuladas.js npx next build --webpack`.

## Orden pendiente

Esta es la primera etapa del ordenamiento. Falta:
1. Partir las pantallas más largas (`tables.tsx`, `pos.tsx`, `cashier/page.tsx`, `collector/page.tsx`) en piezas de un solo propósito.
