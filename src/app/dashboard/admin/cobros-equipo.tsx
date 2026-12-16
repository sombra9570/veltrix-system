'use client';
import { useCallback, useState } from 'react';
import { useLanguage } from '../../language-selector';
import { CobrosBandeja } from './cobros-bandeja';
import { ComprobantesPorRevisar } from './comprobantes-por-revisar';
import { Ficha, type ReminderDraft } from './clientes-panel';
import { RecordatorioModal } from './recordatorio';
import type { BillingAccess } from './cobros-permisos';

// Cobros para el equipo de la plataforma: la misma bandeja y ficha del superadmin,
// con solo las acciones que dan sus permisos de cobros.
export function CobrosEquipo({ access }: { access: BillingAccess }) {
  const { formatMoney } = useLanguage();
  const money = useCallback((n: number) => formatMoney(n), [formatMoney]);
  const [openOrg, setOpenOrg] = useState<string | null>(null);
  const [mail, setMail] = useState<ReminderDraft | null>(null);
  const [msg, setMsg] = useState('');
  const [reload, setReload] = useState(0);
  const changed = () => setReload((n) => n + 1);

  return (
    <div className="space-y-4 text-slate-900 dark:text-white">
      {msg && <p className="text-xs font-semibold text-sky-300">{msg}</p>}
      {openOrg ? (
        <Ficha orgId={openOrg} money={money} access={access} backLabel="← Cobros" onMail={setMail}
          onBack={() => { setOpenOrg(null); changed(); }} onChanged={changed} onPurged={() => setOpenOrg(null)} />
      ) : (
        <>
          {access.proofs && <ComprobantesPorRevisar boxed key={reload} onDecided={changed} />}
          <CobrosBandeja access={access} reloadWith={reload} onMail={setMail} onOpen={setOpenOrg} onChanged={changed} />
        </>
      )}
      {mail && <RecordatorioModal draft={mail} onDraft={setMail} onSent={() => { setMsg('✅ Recordatorio enviado al dueño.'); changed(); }} />}
    </div>
  );
}
