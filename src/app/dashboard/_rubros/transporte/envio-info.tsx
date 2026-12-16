'use client';
// Datos de un envío (Mensajería) o flete (Carga por viaje) en el tablero de Delivery
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';

export type Shipment = {
  kind: 'courier' | 'freight'; pickup: string | null; cargo: string; plate: string | null;
  date: string | null; payer: 'sender' | 'recipient' | 'credit'; zone: string | null;
};

export function ShipmentInfo({ s, lang }: { s: Shipment; lang: string }) {
  const { t } = useT();
  const day = s.date ? new Date(`${s.date}T12:00:00`).toLocaleDateString(lang, { day: 'numeric', month: 'short' }) : null;
  return (
    <div className="mt-1 space-y-0.5 text-sm">
      <p className="font-semibold">{s.kind === 'courier' ? `📦 ${t('ship.courier')}` : `🚛 ${t('ship.freight')}`} · {s.cargo}</p>
      {s.pickup && <p>⬆️ {t('ship.pickupAt')}: {s.pickup}</p>}
      <p className={`text-xs ${ui.muted}`}>
        {[s.zone, s.plate, day, t(`ship.payer.${s.payer}` as never)].filter(Boolean).join(' · ')}
      </p>
    </div>
  );
}
