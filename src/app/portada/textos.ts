// Textos de la web pública (portada, cabecera y pie). La web pública va solo en español,
// por eso estos textos viven aquí y no en los diccionarios de idiomas de los paneles.
// Las palabras con guion (check‑in, pre‑cuentas) usan el guion que no se corta (U+2011),
// para que no se partan entre dos líneas en celulares angostos.

export type IconoPortada =
  | 'restaurante' | 'hotel' | 'comercio' | 'cobranza' | 'taller' | 'mixto'
  | 'tiempo' | 'caja' | 'grafico'
  | 'admin' | 'gerente' | 'cajero' | 'mesero' | 'cocina' | 'recepcion' | 'cobrador' | 'tecnico' | 'bodega' | 'contador'
  | 'historial' | 'candado' | 'aislado' | 'nube';

export const NAV = [
  { id: 'rubros', label: 'Rubros' },
  { id: 'como-funciona', label: 'Cómo funciona' },
  { id: 'roles', label: 'Roles' },
  { id: 'seguridad', label: 'Seguridad' },
  { id: 'preguntas', label: 'Preguntas' },
] as const;

export const ACCIONES = {
  iniciarSesion: 'Iniciar sesión',
  probar: 'Probar 7 días gratis',
  irAlPanel: 'Ir a mi panel',
  crearCuenta: 'Crear cuenta gratis',
  menu: 'Menú',
};

export const HERO = {
  etiqueta: 'Gestión integral de negocios por rubro',
  titulo: 'Cada área de tu negocio con su propia operación.',
  tituloResaltado: 'Todo el control en un solo lugar.',
  subtitulo:
    'Restaurantes, hoteles, comercios, cobranza y talleres: cada rubro trabaja con las herramientas de su operación diaria, y cada movimiento se refleja al instante en la caja, el inventario y los reportes del negocio.',
  confianza: 'Sin tarjeta de crédito · 7 días gratis · En computadora, tablet y celular',
};

export type PestanaVista = {
  id: string; nombre: string; icono: IconoPortada;
  indicadores: { label: string; valor: string }[];
  desglose: { label: string; valor: string }[];
};

export const VISTA_PREVIA: { titulo: string; desglose: string; pestanas: PestanaVista[] } = {
  titulo: 'Así se ve la operación del día',
  desglose: 'Desglose',
  pestanas: [
    {
      id: 'restaurante', nombre: 'Restaurante', icono: 'restaurante',
      indicadores: [
        { label: 'Mesas activas', valor: '14' },
        { label: 'Comandas en cocina', valor: '6' },
        { label: 'Caja del turno', valor: '$1,240' },
      ],
      desglose: [
        { label: 'Efectivo', valor: '$620' },
        { label: 'Transferencia / QR', valor: '$410' },
        { label: 'Tarjeta', valor: '$210' },
      ],
    },
    {
      id: 'hotel', nombre: 'Hotel', icono: 'hotel',
      indicadores: [
        { label: 'Ocupación', valor: '78% (28 / 36 hab.)' },
        { label: 'Check‑ins hoy', valor: '5' },
        { label: 'Por cobrar en recepción', valor: '$890' },
      ],
      desglose: [
        { label: 'Habitaciones disponibles', valor: '8' },
        { label: 'En limpieza', valor: '4' },
        { label: 'Cargos a habitación activos', valor: '9' },
      ],
    },
    {
      id: 'comercio', nombre: 'Comercio', icono: 'comercio',
      indicadores: [
        { label: 'Ventas del día', valor: '32' },
        { label: 'Ticket promedio', valor: '$35' },
        { label: 'Total recaudado', valor: '$1,120' },
      ],
      desglose: [
        { label: 'Cajas abiertas', valor: '2' },
        { label: 'Productos bajo mínimo', valor: '4' },
        { label: 'Anulaciones', valor: '0' },
      ],
    },
    {
      id: 'cobranza', nombre: 'Cobranza', icono: 'cobranza',
      indicadores: [
        { label: 'Rutas activas', valor: '4' },
        { label: 'Cobrado hoy', valor: '$1,850' },
        { label: 'Pagos registrados', valor: '62' },
      ],
      desglose: [
        { label: 'Cartera al día', valor: '84%' },
        { label: 'Visitas pendientes hoy', valor: '11' },
        { label: 'Cierres por revisar', valor: '1' },
      ],
    },
  ],
};

export const RUBROS = {
  titulo: 'Cada negocio opera distinto. Tu sistema también debería hacerlo.',
  subtitulo:
    'Activa el módulo diseñado para tu actividad o combina varios en una misma empresa sin duplicar trabajo ni perder el control de tus números.',
  incluye: 'Incluye',
  tarjetas: [
    {
      icono: 'restaurante', titulo: 'Restaurantes y Gastronomía',
      texto: 'Controla salón, barra y cocina sin cuellos de botella. Toma pedidos por mesa, envía comandas al instante y cierra cada turno con claridad.',
      incluye: ['Mapa de mesas', 'Comandas a cocina', 'División de cuentas y propinas', 'Control de insumos y caja'],
    },
    {
      icono: 'hotel', titulo: 'Hoteles y Alojamiento',
      texto: 'Administra reservas, habitaciones y consumos internos desde recepción hasta el check‑out, con visibilidad clara de disponibilidad y saldos.',
      incluye: ['Calendario de reservas', 'Check‑in y check‑out', 'Estado de limpieza por habitación', 'Cargos a habitación'],
    },
    {
      icono: 'comercio', titulo: 'Comercio y Distribución',
      texto: 'Agiliza el punto de venta, mantén el inventario actualizado por sucursal y controla compras, márgenes y movimientos de caja.',
      incluye: ['Punto de venta rápido', 'Control de stock y alertas', 'Múltiples sucursales', 'Compras y proveedores'],
    },
    {
      icono: 'cobranza', titulo: 'Crédito y Cobranza en Campo',
      texto: 'Organiza rutas de cobro, registra abonos al instante y supervisa el cierre diario de cada cobrador con trazabilidad completa.',
      incluye: ['Gestión de cartera y cuotas', 'Rutas asignadas', 'Registro de pagos en campo', 'Cuadre diario por cobrador'],
    },
    {
      icono: 'taller', titulo: 'Servicios y Talleres',
      texto: 'Da seguimiento ordenado a cada orden de trabajo desde el ingreso hasta la entrega, vinculando diagnósticos, repuestos y facturación.',
      incluye: ['Órdenes de servicio', 'Historial por cliente o equipo', 'Consumo de repuestos', 'Estados y cobros'],
    },
    {
      icono: 'mixto', titulo: 'Operación Mixta (Multi‑rubro)',
      texto: 'Ideal para negocios que combinan áreas —como hotel con restaurante o tienda con taller— dentro de una misma plataforma y contabilidad operativa.',
      incluye: ['Módulos combinables', 'Caja unificada o por área', 'Reportes consolidados', 'Permisos por unidad'],
    },
  ] satisfies { icono: IconoPortada; titulo: string; texto: string; incluye: string[] }[],
};

export const CONEXION = {
  titulo: 'Lo que pasa en la operación se refleja al instante en tus números.',
  subtitulo:
    'Evita planillas sueltas, cuadernos y cierres que no cuadran. Cada movimiento operativo alimenta automáticamente la caja, el inventario y los reportes del negocio.',
  pilares: [
    { icono: 'tiempo', titulo: 'Operación en tiempo real', texto: 'Cada pedido, reserva, venta o cobro queda registrado en el momento en que ocurre y por el usuario que lo ejecutó.' },
    { icono: 'caja', titulo: 'Cierres de caja sin sorpresas', texto: 'Controla apertura, ingresos por método de pago, egresos, anulaciones y diferencias por turno o sucursal.' },
    { icono: 'grafico', titulo: 'Visibilidad para tomar decisiones', texto: 'Consulta ventas, cuentas por cobrar, rotación de inventario y rendimiento por área desde cualquier dispositivo.' },
  ] satisfies { icono: IconoPortada; titulo: string; texto: string }[],
};

export const ROLES = {
  titulo: 'Cada persona en tu equipo ve exactamente lo que necesita.',
  subtitulo: 'Asigna roles claros para que cada área trabaje rápido sin exponer información sensible ni permitir modificaciones indebidas.',
  lista: [
    { icono: 'admin', titulo: 'Dueño / Administrador', texto: 'Visión global, reportes consolidados, configuración y auditoría completa.' },
    { icono: 'gerente', titulo: 'Gerente de sucursal', texto: 'Supervisión operativa, cierres, inventario y control del equipo local.' },
    { icono: 'cajero', titulo: 'Cajero', texto: 'Cobros, apertura y cierre de turno, emisión de comprobantes.' },
    { icono: 'mesero', titulo: 'Mesero / Salón', texto: 'Toma de pedidos por mesa, seguimiento de comandas y pre‑cuentas.' },
    { icono: 'cocina', titulo: 'Cocina / Barra', texto: 'Visualización ordenada de comandas por tiempos y estados de preparación.' },
    { icono: 'recepcion', titulo: 'Recepción (Hotel)', texto: 'Reservas, check‑in/check‑out, asignación de habitaciones y cargos.' },
    { icono: 'cobrador', titulo: 'Cobrador en campo', texto: 'Ruta del día, registro de abonos, historial del cliente y cierre de ruta.' },
    { icono: 'tecnico', titulo: 'Técnico / Especialista', texto: 'Diagnóstico, avance de órdenes de trabajo y materiales usados.' },
    { icono: 'bodega', titulo: 'Encargado de inventario', texto: 'Entradas, salidas, traslados entre sucursales y conteos físicos.' },
    { icono: 'contador', titulo: 'Contador / Auditor', texto: 'Consulta de movimientos, cierres, reportes y exportación de datos.' },
  ] satisfies { icono: IconoPortada; titulo: string; texto: string }[],
};

export const SEGURIDAD = {
  titulo: 'Diseñado para proteger la información y el dinero de tu negocio.',
  garantias: [
    { icono: 'historial', titulo: 'Historial y trazabilidad', texto: 'Cada venta, descuento, anulación o ajuste queda asociado al usuario, fecha y hora en que se realizó.' },
    { icono: 'candado', titulo: 'Protección de registros críticos', texto: 'Los pagos y cierres confirmados no se borran libremente; cualquier corrección requiere permisos y deja rastro.' },
    { icono: 'aislado', titulo: 'Datos aislados por empresa', texto: 'La información de tu negocio está completamente separada y accesible solo para los usuarios que autorices.' },
    { icono: 'nube', titulo: 'Respaldo automático en la nube', texto: 'Accede desde computadora, tablet o celular sin depender de un solo equipo local.' },
  ] satisfies { icono: IconoPortada; titulo: string; texto: string }[],
};

export const PASOS = {
  titulo: 'Empieza a probarlo hoy mismo en 3 pasos.',
  lista: [
    { titulo: 'Crea tu cuenta en 2 minutos', texto: 'Regístrate sin tarjeta de crédito y activa tu prueba gratuita de 7 días.' },
    { titulo: 'Elige tu rubro y configura tu equipo', texto: 'Activa las áreas que usa tu negocio, crea usuarios y define sus permisos.' },
    { titulo: 'Opera y mide resultados en vivo', texto: 'Registra tus primeras operaciones y revisa tus cierres y reportes desde el primer día.' },
  ],
};

export const PREGUNTAS = {
  titulo: 'Preguntas frecuentes',
  lista: [
    {
      p: '¿Qué pasa cuando terminan los 7 días de prueba gratis?',
      r: 'Tú decides si deseas continuar eligiendo el plan acorde al tamaño y módulos de tu negocio. No se realiza ningún cobro automático porque no pedimos tarjeta al registrarte.',
    },
    {
      p: '¿Puedo usar Veltrix System si mi negocio tiene más de un rubro?',
      r: 'Sí. Puedes activar el modo mixto y combinar módulos —por ejemplo, restaurante + hotel, o tienda + taller— dentro de una misma cuenta.',
    },
    {
      p: '¿Funciona desde celular, tablet y computadora?',
      r: 'Sí. Es una plataforma web adaptable que funciona desde navegador en computadoras de escritorio, tablets de punto de venta y teléfonos móviles.',
    },
    {
      p: '¿Qué ocurre si falla la conexión a internet en campo?',
      r: 'En operaciones de cobranza en ruta, los registros quedan guardados localmente y se sincronizan automáticamente en cuanto el dispositivo recupera conexión, evitando duplicados.',
    },
    {
      p: '¿Puedo limitar lo que ve y hace cada empleado?',
      r: 'Sí. Cada usuario entra con su propio rol y permisos específicos para que solo acceda a las funciones autorizadas por ti.',
    },
  ],
};

export const CIERRE = {
  titulo: 'Ordena tu operación y toma el control total de tu negocio.',
  subtitulo: 'Prueba Veltrix System gratis durante 7 días y descubre cómo trabaja cada área conectada en un solo lugar.',
};

export const PIE = {
  marca: 'Gestión integral de negocios por rubro.',
  legales: [
    { href: '/terminos', label: 'Términos y condiciones' },
    { href: '/privacidad', label: 'Política de privacidad' },
    { href: '/reembolsos', label: 'Política de reembolsos' },
  ],
  contacto: 'hola@veltrixsystem.app',
  derechos: (anio: number) => `© ${anio} Veltrix System. Todos los derechos reservados.`,
};
