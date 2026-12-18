'use client';
// Farmacia: la receta de un renglón del punto de venta.
// La base decide todo (create_sale exige número y médico si el producto pide receta, y el paciente si es controlado,
// y lo anota en dispensations); aquí solo se escriben los datos antes de vender.
import { useState } from 'react';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { Sheet } from '../../_nucleo/interfaz/sheet';
import type { Rx } from '../../_nucleo/ventas/punto-de-venta/tipos';

/** Datos de la receta: número y médico; en un controlado también el paciente */
export function RxSheet({ name, controlled, value, onSave, onClose }: {
  name: string; controlled: boolean; value: Rx | null | undefined;
  onSave: (rx: Rx) => void; onClose: () => void;
}) {
  const { t } = useT();
  const [no, setNo] = useState(value?.no ?? '');
  const [doctor, setDoctor] = useState(value?.doctor ?? '');
  const [patient, setPatient] = useState(value?.patient ?? '');
  const ok = no.trim() !== '' && doctor.trim() !== '' && (!controlled || patient.trim() !== '');
  const save = (e: React.FormEvent) => {
    e.preventDefault();
    if (!ok) return;
    onSave({ no: no.trim(), doctor: doctor.trim(), ...(controlled ? { patient: patient.trim() } : {}) });
  };
  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <form onSubmit={save} className="space-y-3">
        <div>
          <h2 className="text-lg font-extrabold">℞ {name}</h2>
          <p className={`text-sm ${ui.muted}`}>{controlled ? t('rx.controlledHint') : t('rx.hint')}</p>
        </div>
        <div>
          <label className={ui.label}>{t('rx.number')}</label>
          <input value={no} onChange={(e) => setNo(e.target.value)} maxLength={60} autoFocus className={ui.input} />
        </div>
        <div>
          <label className={ui.label}>{t('rx.doctor')}</label>
          <input value={doctor} onChange={(e) => setDoctor(e.target.value)} maxLength={120} className={ui.input} />
        </div>
        {controlled && (
          <div>
            <label className={ui.label}>{t('rx.patient')}</label>
            <input value={patient} onChange={(e) => setPatient(e.target.value)} maxLength={120} className={ui.input} />
          </div>
        )}
        <button type="submit" disabled={!ok} className={`${ui.btnPrimary} w-full`}>{t('rx.save')}</button>
      </form>
    </Sheet>
  );
}
