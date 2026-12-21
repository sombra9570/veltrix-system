// Fechas AAAA-MM-DD y horas de la sucursal, sin pasar por la zona horaria del equipo.

/** Suma días a una fecha AAAA-MM-DD */
export function plusDays(d: string, n: number): string {
  const [y, m, day] = d.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, day + n)).toISOString().slice(0, 10);
}

/** Día de la semana ISO (1 = lunes … 7 = domingo) de una fecha AAAA-MM-DD */
export function isoDow(d: string): number {
  const [y, m, day] = d.split('-').map(Number);
  return ((new Date(Date.UTC(y, m - 1, day)).getUTCDay() + 6) % 7) + 1;
}

/** Hora HH:MM de un instante en la zona horaria de la sucursal */
export function hourIn(iso: string, tz: string): string {
  return new Intl.DateTimeFormat('en-GB', { timeZone: tz, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).format(new Date(iso));
}

/** Fecha AAAA-MM-DD de un instante en la zona horaria de la sucursal */
export function dayIn(iso: string, tz: string): string {
  const p = new Intl.DateTimeFormat('en-CA', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(new Date(iso));
  const g = (t: string) => p.find((x) => x.type === t)?.value ?? '';
  return `${g('year')}-${g('month')}-${g('day')}`;
}

/** Instante (ISO) de una fecha y hora de la sucursal: corrige la diferencia de la zona horaria dos veces por los cambios de horario */
export function instantIn(day: string, time: string, tz: string): string {
  const [y, m, d] = day.split('-').map(Number);
  const [hh, mm] = time.split(':').map(Number);
  const wanted = Date.UTC(y, m - 1, d, hh, mm);
  let guess = wanted;
  for (let i = 0; i < 2; i++) {
    const shown = new Date(guess);
    const p = new Intl.DateTimeFormat('en-GB', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
      .formatToParts(shown);
    const g = (t: string) => Number(p.find((x) => x.type === t)?.value ?? 0);
    const asUtc = Date.UTC(g('year'), g('month') - 1, g('day'), g('hour'), g('minute'));
    guess += wanted - asUtc;
  }
  return new Date(guess).toISOString();
}
