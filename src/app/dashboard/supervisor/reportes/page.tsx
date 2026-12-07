'use client';
// Cobranza: reportes enviados del supervisor. Otros rubros: misma pantalla del dueño (lo que puede ver lo decide el servidor)
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { useStaff } from '../../_nucleo/organizacion/staff-context';
import OwnerReports from '../../owner/reportes/page';
import { ReportsHub, type FeedItem } from '../../_nucleo/reportes/reports-view';
import { Loading } from '../../_nucleo/interfaz/fit';

function SupReports() {
  const { t } = useT();
  const [items, setItems] = useState<FeedItem[] | null>(null);
  useEffect(() => { rpc<FeedItem[]>('reports_feed').then((x) => setItems(x ?? [])).catch(() => setItems([])); }, []);
  return (
    <div className="mx-auto max-w-2xl space-y-3">
      <h1 className="text-xl font-extrabold">📈 {t('nav.reports')}</h1>
      <ReportsHub items={items} mode="admin" />
    </div>
  );
}

export default function Page() {
  const { modules } = useStaff();
  if (modules === null) return <Loading />;
  const cobranza = modules.includes('field_collection') && !modules.some((m) => ['retail', 'restaurant', 'workshop'].includes(m));
  return cobranza ? <SupReports /> : <OwnerReports />;
}
