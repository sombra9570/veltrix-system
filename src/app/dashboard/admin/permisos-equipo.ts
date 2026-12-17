// Permisos del equipo de la plataforma: una sola lista para la pantalla de Configuración y para el servidor que crea las cuentas.
// Cada permiso es una acción; "needs" es el permiso base que la base de datos exige para usarlo (staff_can).

export const FUNCIONES_EQUIPO: Record<string, string> = {
  support: 'Atención al cliente', technical: 'Soporte técnico', billing: 'Cobros y facturación', sales: 'Ventas', accounting: 'Contador',
};

export const PERMISOS_EQUIPO = [
  { group: '🎫 Tickets', items: [
    { key: 'can_reply', label: 'Responde y cierra tickets' },
    { key: 'can_assign', label: 'Asigna tickets' },
  ] },
  { group: '🏢 Clientes', items: [
    { key: 'can_see_orgs', label: 'Ve el nombre y plan de la empresa' },
    { key: 'can_approve_street', label: 'Aprueba cobradores adicionales (cobranza en calle)' },
  ] },
  { group: '🧠 Biblioteca de la IA', items: [
    { key: 'can_edit_knowledge', label: 'Redacta y edita borradores de la biblioteca de la IA' },
    { key: 'can_verify_knowledge', label: 'Verifica, publica y retira entradas de la biblioteca de la IA' },
  ] },
  { group: '💵 Cobros', items: [
    { key: 'can_billing_view', label: 'Ve la bandeja de cobros y el estado de las cuentas' },
    { key: 'can_billing_pay', label: 'Registra pagos', needs: 'can_billing_view' },
    { key: 'can_billing_proofs', label: 'Aprueba o rechaza comprobantes de pago', needs: 'can_billing_view' },
    { key: 'can_billing_void', label: 'Anula el último pago de una cuenta', needs: 'can_billing_view' },
    { key: 'can_billing_remind', label: 'Envía recordatorios de pago al dueño', needs: 'can_billing_view' },
    { key: 'can_billing_notes', label: 'Escribe notas y promesas de pago', needs: 'can_billing_view' },
    { key: 'can_billing_churn', label: 'Registra el motivo de baja', needs: 'can_billing_view' },
  ] },
  { group: '⚠️ Errores de la app', items: [
    { key: 'can_errors_view', label: 'Ve los errores de la app' },
    { key: 'can_errors_review', label: 'Marca un error como revisado con una nota', needs: 'can_errors_view' },
  ] },
] as const;

export type PermisoEquipo = (typeof PERMISOS_EQUIPO)[number]['items'][number]['key'];
export const PERMISOS_EQUIPO_KEYS: PermisoEquipo[] = PERMISOS_EQUIPO.flatMap((g) => g.items.map((i) => i.key));
