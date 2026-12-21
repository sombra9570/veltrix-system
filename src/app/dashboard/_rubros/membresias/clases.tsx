'use client';
// Gimnasio y academia: clases o grupos del día con su cupo; la lista de cada clase y la asistencia
// (permiso "Tomar asistencia") y, en una clase abierta llena, quienes esperan en la lista de espera.
// El instructor o docente ve y toma lista solo en sus propios grupos.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { mbError, plusDays, word, type MbBranch, type RosterRow, type ScheduleItem } from './tipos';

export function Clases({ branch, onOpen, flash, soloLectura }: {
  branch: MbBranch; onOpen: (id: string) => void; flash: (ok: boolean, text: string) => void; soloLectura: boolean;
}) {
  const { t } = useT();
  const [day, setDay] = useState(branch.today);
  const [list, setList] = useState<{ key: string; rows: ScheduleItem[] | null; err: string } | null>(null);
  const [cls, setCls] = useState<ScheduleItem | null>(null);
  const key = `${branch.id}|${day}`;

  const load = useCallback(() => {
    rpc<ScheduleItem[]>('mb_schedule', { p_branch: branch.id, p_from: day, p_days: 1 })
      .then((rows) => setList({ key, rows: rows ?? [], err: '' }))
      .catch((e) => setList({ key, rows: null, err: mbError((e as Error).message, t) }));
  }, [branch.id, day, key, t]);
  useEffect(() => { load(); }, [load]);

  if (cls) return <Lista cls={cls} branch={branch} onBack={() => { setCls(null); load(); }} onOpen={onOpen} flash={flash} soloLectura={soloLectura} />;

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center gap-2">
        <button type="button" onClick={() => setDay(plusDays(day, -1))} aria-label={t('mb.prevDay')} className={`${ui.btnGhost} !px-3`}>‹</button>
        <input type="date" value={day} onChange={(e) => e.target.value && setDay(e.target.value)} aria-label={t('mb.day')} className={`${ui.input} !w-auto`} />
        <button type="button" onClick={() => setDay(plusDays(day, 1))} aria-label={t('mb.nextDay')} className={`${ui.btnGhost} !px-3`}>›</button>
        {day !== branch.today && <button type="button" onClick={() => setDay(branch.today)} className={`text-sm ${ui.muted} hover:underline`}>{t('mb.today')}</button>}
      </div>
      {list?.key !== key ? <Loading list /> : list.err ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{list.err}</p></Card>
      ) : (list.rows ?? []).length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('mb.noClassesDay')}</p></Card>
      ) : (
        <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
          {(list.rows ?? []).map((c) => (
            <button key={c.group_id} type="button" onClick={() => setCls(c)} className="flex w-full items-start justify-between gap-3 p-3 text-left hover:bg-slate-50 dark:hover:bg-slate-800/40">
              <div className="min-w-0">
                <p className="truncate font-semibold">{c.start_time}–{c.end_time} · {c.name}</p>
                <p className={`text-xs ${ui.muted}`}>{c.staff ?? word(t, branch.kind, 'staff')}{c.course ? ` · ${t('mb.course')}` : ` · ${t('mb.openClass')}`}</p>
              </div>
              <span className="shrink-0 text-right text-xs">
                <b>{t('mb.taken', { n: c.taken, cap: c.capacity })}</b>
                {!!c.waiting && <span className={`block ${ui.muted}`}>⏳ {t('mb.waitingN', { n: c.waiting })}</span>}
                {c.marked && <span className="block text-emerald-700 dark:text-emerald-300">✓ {t('mb.attendanceTaken')}</span>}
              </span>
            </button>
          ))}
        </Card>
      )}
    </div>
  );
}

function Lista({ cls, branch, onBack, onOpen, flash, soloLectura }: {
  cls: ScheduleItem; branch: MbBranch; onBack: () => void; onOpen: (id: string) => void;
  flash: (ok: boolean, text: string) => void; soloLectura: boolean;
}) {
  const { t } = useT();
  const [all, setAll] = useState<RosterRow[] | null>(null);
  const [marks, setMarks] = useState<Record<string, boolean>>({});
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');

  useEffect(() => {
    rpc<RosterRow[]>('mb_roster', { p_group: cls.group_id, p_date: cls.date })
      .then((r) => { setAll(r ?? []); setMarks(Object.fromEntries((r ?? []).filter((x) => !x.waitlist_id).map((x) => [x.membership_id, x.present ?? false]))); })
      .catch((e) => setErr(mbError((e as Error).message, t)));
  }, [cls.group_id, cls.date, t]);

  // Los de la lista de espera vienen al final: no toman asistencia hasta que entran a la clase
  const rows = all?.filter((x) => !x.waitlist_id) ?? null;
  const waiting = all?.filter((x) => !!x.waitlist_id) ?? [];
  const canMark = !soloLectura && !!branch.perms['members.attendance'] && cls.date <= branch.today && cls.date >= plusDays(branch.today, -7);
  const save = async () => {
    if (!rows) return;
    setBusy(true);
    try {
      await rpc('mb_attendance_save', { p_group: cls.group_id, p_date: cls.date, p_marks: rows.map((r) => ({ membership_id: r.membership_id, present: !!marks[r.membership_id] })) });
      flash(true, t('mb.attendanceSaved'));
      onBack();
    } catch (e) { flash(false, mbError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  return (
    <div className="space-y-3">
      <button type="button" onClick={onBack} className={`text-sm ${ui.muted} hover:underline`}>← {word(t, branch.kind, 'groups')}</button>
      <Card className="space-y-1">
        <h3 className="font-bold">{cls.name}</h3>
        <p className={`text-sm ${ui.muted}`}>{cls.date} · {cls.start_time}–{cls.end_time}{cls.staff ? ` · ${cls.staff}` : ''} · {t('mb.taken', { n: cls.taken, cap: cls.capacity })}</p>
      </Card>
      {err ? <Card><p className="text-sm text-red-600 dark:text-red-400">{err}</p></Card> : rows === null ? <Loading list /> : rows.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{cls.course ? t('mb.noEnrolled') : t('mb.noBookings')}</p></Card>
      ) : (
        <>
          <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
            {rows.map((r) => (
              <div key={r.membership_id} className="flex items-center justify-between gap-3 p-3">
                <button type="button" onClick={() => onOpen(r.membership_id)} className="min-w-0 truncate text-left font-semibold hover:underline">{r.name}</button>
                {canMark ? (
                  <label className="flex shrink-0 items-center gap-2 text-sm">
                    <input type="checkbox" checked={!!marks[r.membership_id]} onChange={(e) => setMarks({ ...marks, [r.membership_id]: e.target.checked })} className="h-5 w-5" />
                    {t('mb.present')}
                  </label>
                ) : <span className={`text-sm ${ui.muted}`}>{r.present == null ? '' : r.present ? `✓ ${t('mb.present')}` : t('mb.absent')}</span>}
              </div>
            ))}
          </Card>
          {canMark && <button type="button" disabled={busy} onClick={() => void save()} className={`${ui.btnPrimary} w-full`}>{busy ? t('common.wait') : t('mb.saveAttendance')}</button>}
        </>
      )}
      {waiting.length > 0 && (
        <Card className="space-y-1">
          <h3 className="text-sm font-bold">⏳ {t('mb.waitlist')}</h3>
          {waiting.map((r) => (
            <button key={r.waitlist_id} type="button" onClick={() => onOpen(r.membership_id)} className="block w-full truncate text-left text-sm hover:underline">
              {r.position}. {r.name}
            </button>
          ))}
        </Card>
      )}
    </div>
  );
}
