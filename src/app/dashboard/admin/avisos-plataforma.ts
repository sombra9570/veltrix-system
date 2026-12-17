// Avisos del equipo de la plataforma (platform_events): tipos, grupos de la bandeja y textos. Lo usan la campana y la Bandeja de avisos.

export type AvisoKind = 'lead' | 'company' | 'support_msg' | 'ai_request' | 'app_error' | 'error_review';
export type AvisoGrupo = 'sales' | 'clients' | 'ai' | 'errors';
export type Aviso = { id: string; created_at: string; kind: AvisoKind; ref_id: string | null; title: string; detail: string | null; read_at: string | null; archived_at?: string | null };
export type Bandeja = { unread: number; groups: Partial<Record<AvisoGrupo, number>>; items: Aviso[] };

export const AVISO_KIND: Record<AvisoKind, { icon: string; label: string; href: string }> = {
  lead: { icon: '🆘', label: 'Pide ayuda', href: '/dashboard/admin/soporte?tab=leads' },
  company: { icon: '🏢', label: 'Empresa nueva', href: '/dashboard/admin' },
  ai_request: { icon: '✨', label: 'Solicita Veltrix IA', href: '/dashboard/admin' },
  support_msg: { icon: '💬', label: 'Mensaje de un cliente', href: '/dashboard/admin/soporte' },
  app_error: { icon: '⚠️', label: 'Error en la app', href: '/dashboard/admin/soporte?tab=errors' },
  error_review: { icon: '📝', label: 'Error revisado', href: '/dashboard/admin/soporte?tab=errors' },
};

/** Grupos de la bandeja, en el mismo orden que platform_event_group() de la base. */
export const AVISO_GRUPOS: { id: AvisoGrupo; label: string }[] = [
  { id: 'sales', label: '🏢 Ventas' },
  { id: 'clients', label: '💬 Clientes' },
  { id: 'ai', label: '✨ Veltrix IA' },
  { id: 'errors', label: '⚠️ Errores' },
];

export const BANDEJA_VACIA: Bandeja = { unread: 0, groups: {}, items: [] };

export const hace = (iso: string) => {
  const m = Math.max(0, Math.round((Date.now() - new Date(iso).getTime()) / 60000));
  if (m < 1) return 'ahora';
  if (m < 60) return `hace ${m} min`;
  if (m < 1440) return `hace ${Math.round(m / 60)} h`;
  return `hace ${Math.round(m / 1440)} d`;
};
