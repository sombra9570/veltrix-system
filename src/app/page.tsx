'use client';
import Link from 'next/link';
import { useEffect, useState } from 'react';
import { useVeltrixAuth, homeForRole } from './auth-system';
import { SiteHeader, SiteFooter, ui } from './site-header';
import { SoloEspanol } from './i18n';
import { isInstalledApp } from '../lib/standalone';
import { VistaPrevia } from './portada/vista-previa';
import { IconoCaja } from './portada/iconos';
import { ACCIONES, HERO, RUBROS, CONEXION, ROLES, SEGURIDAD, PASOS, PREGUNTAS, CIERRE } from './portada/textos';

// La web pública va siempre en español
export default function Page() {
  return <SoloEspanol><Portada /></SoloEspanol>;
}

const wrap = 'mx-auto w-full max-w-7xl 2xl:max-w-[1440px] px-4';
const h2 = 'text-center text-2xl font-extrabold tracking-tight text-blue-900 sm:text-3xl dark:text-white';
const sub = `mx-auto mt-3 max-w-2xl text-center ${ui.muted}`;
const card = `rounded-2xl p-5 sm:p-6 ${ui.card}`;
// Cada sección tiene su ancla para los enlaces de la cabecera (con margen para la cabecera fija)
const seccion = `${wrap} scroll-mt-20 py-14`;

function Portada() {
  const { loaded, session } = useVeltrixAuth();
  const [abierta, setAbierta] = useState<number | null>(0);

  // En la app instalada (PWA / APK) se entra directo al panel o a ingresar, sin la portada comercial.
  // Navegación de página completa: la sirve al instante la copia guardada del service worker.
  useEffect(() => {
    if (loaded && isInstalledApp()) window.location.replace(session ? homeForRole(session.role, session.userId) : '/ingresar');
  }, [loaded, session]);

  const conSesion = loaded && !!session;
  const principal = conSesion
    ? <Link href={homeForRole(session.role, session.userId)} className={`${ui.btnPrimary} px-7 py-3`}>{ACCIONES.irAlPanel}</Link>
    : <Link href="/registro" className={`${ui.btnPrimary} px-7 py-3`}>{ACCIONES.probar}</Link>;
  const secundario = !conSesion && <Link href="/ingresar" className={`${ui.btnGhost} px-7 py-3`}>{ACCIONES.iniciarSesion}</Link>;

  return (
    <main className="flex min-h-dvh flex-col">
      <SiteHeader showAuthButtons={!conSesion} />

      {/* 1. PORTADA */}
      <section className={`${wrap} grid grid-cols-[minmax(0,1fr)] items-center gap-10 pt-10 pb-12 sm:pt-14 desk:grid-cols-[minmax(0,1fr)_minmax(0,1.05fr)] desk:pt-20`}>
        <div className="min-w-0 text-center desk:text-start">
          <span className="inline-block rounded-full border border-blue-300 bg-blue-50 px-3 py-1 text-xs font-bold text-blue-700 dark:border-blue-500/30 dark:bg-blue-500/10 dark:text-blue-300">
            {HERO.etiqueta}
          </span>
          <h1 className="mt-5 text-3xl font-extrabold leading-tight tracking-tight text-blue-900 sm:text-4xl xl:text-5xl dark:text-white">
            {HERO.titulo} <span className="text-blue-600 dark:text-blue-500">{HERO.tituloResaltado}</span>
          </h1>
          <p className={`mx-auto mt-5 max-w-xl text-base sm:text-lg desk:mx-0 ${ui.muted}`}>{HERO.subtitulo}</p>
          <div className="mt-8 flex flex-col justify-center gap-3 sm:flex-row desk:justify-start">{principal}{secundario}</div>
          <p className="mt-5 text-xs font-semibold text-slate-500 dark:text-slate-400">{HERO.confianza}</p>
        </div>
        <VistaPrevia />
      </section>

      {/* 2. RUBROS CON SU PROPIA OPERACIÓN */}
      <section id="rubros" className={seccion}>
        <h2 className={h2}>{RUBROS.titulo}</h2>
        <p className={sub}>{RUBROS.subtitulo}</p>
        <div className="mt-10 grid gap-4 md:grid-cols-2 desk:grid-cols-3">
          {RUBROS.tarjetas.map((r) => (
            <article key={r.titulo} className={`${card} flex flex-col`}>
              <div className="flex items-center gap-3">
                <IconoCaja nombre={r.icono} />
                <h3 className="text-lg font-extrabold text-blue-900 dark:text-white">{r.titulo}</h3>
              </div>
              <p className={`mt-3 text-sm ${ui.muted}`}>{r.texto}</p>
              <p className="mt-4 text-xs font-bold uppercase tracking-wide text-blue-700 dark:text-blue-400">{RUBROS.incluye}</p>
              <ul className="mt-2 grid gap-1.5 text-sm">
                {r.incluye.map((x) => (
                  <li key={x} className="flex items-start gap-2"><span className="mt-2 h-1.5 w-1.5 shrink-0 rounded-full bg-blue-600 dark:bg-blue-400" />{x}</li>
                ))}
              </ul>
            </article>
          ))}
        </div>
      </section>

      {/* 3. CÓMO SE CONECTA TODO */}
      <section id="como-funciona" className={seccion}>
        <h2 className={h2}>{CONEXION.titulo}</h2>
        <p className={sub}>{CONEXION.subtitulo}</p>
        <div className="mt-10 grid gap-4 md:grid-cols-3">
          {CONEXION.pilares.map((x) => (
            <div key={x.titulo} className={card}>
              <IconoCaja nombre={x.icono} />
              <h3 className="mt-4 font-extrabold text-blue-900 dark:text-white">{x.titulo}</h3>
              <p className={`mt-2 text-sm ${ui.muted}`}>{x.texto}</p>
            </div>
          ))}
        </div>
      </section>

      {/* 4. ROLES Y PERMISOS */}
      <section id="roles" className={seccion}>
        <h2 className={h2}>{ROLES.titulo}</h2>
        <p className={sub}>{ROLES.subtitulo}</p>
        <ul className="mt-10 grid gap-3 sm:grid-cols-2 desk:grid-cols-3 xl:grid-cols-5">
          {ROLES.lista.map((r) => (
            <li key={r.titulo} className={`rounded-2xl p-4 ${ui.card}`}>
              <div className="flex items-center gap-3">
                <IconoCaja nombre={r.icono} size={20} />
                <p className="font-bold leading-tight text-blue-900 dark:text-white">{r.titulo}</p>
              </div>
              <p className={`mt-3 text-sm ${ui.muted}`}>{r.texto}</p>
            </li>
          ))}
        </ul>
      </section>

      {/* 5. SEGURIDAD Y CONTROL */}
      <section id="seguridad" className={seccion}>
        <div className={`rounded-3xl p-6 sm:p-10 ${ui.card}`}>
          <h2 className={h2}>{SEGURIDAD.titulo}</h2>
          <ul className="mt-10 grid gap-6 sm:grid-cols-2">
            {SEGURIDAD.garantias.map((g) => (
              <li key={g.titulo} className="flex gap-4">
                <IconoCaja nombre={g.icono} />
                <div>
                  <p className="font-extrabold text-blue-900 dark:text-white">{g.titulo}</p>
                  <p className={`mt-1 text-sm ${ui.muted}`}>{g.texto}</p>
                </div>
              </li>
            ))}
          </ul>
        </div>
      </section>

      {/* 6. CÓMO EMPEZAR */}
      <section className={seccion}>
        <h2 className={h2}>{PASOS.titulo}</h2>
        <ol className="mt-10 grid gap-4 md:grid-cols-3">
          {PASOS.lista.map((x, i) => (
            <li key={x.titulo} className={card}>
              <span className="grid h-10 w-10 place-items-center rounded-full bg-blue-600 font-extrabold text-white">{i + 1}</span>
              <p className="mt-4 font-extrabold text-blue-900 dark:text-white">{x.titulo}</p>
              <p className={`mt-2 text-sm ${ui.muted}`}>{x.texto}</p>
            </li>
          ))}
        </ol>
      </section>

      {/* 7. PREGUNTAS FRECUENTES */}
      <section id="preguntas" className="mx-auto w-full max-w-3xl scroll-mt-20 px-4 py-14">
        <h2 className={h2}>{PREGUNTAS.titulo}</h2>
        <ul className="mt-8 space-y-2">
          {PREGUNTAS.lista.map((q, i) => (
            <li key={q.p} className={`overflow-hidden rounded-2xl ${ui.card}`}>
              <button type="button" onClick={() => setAbierta(abierta === i ? null : i)} aria-expanded={abierta === i}
                className="flex w-full cursor-pointer items-center justify-between gap-3 p-4 text-start font-semibold text-blue-900 dark:text-white">
                <span>{q.p}</span><span className="text-lg text-blue-600 dark:text-blue-400" aria-hidden>{abierta === i ? '−' : '+'}</span>
              </button>
              {abierta === i && <p className={`px-4 pb-4 text-sm ${ui.muted}`}>{q.r}</p>}
            </li>
          ))}
        </ul>
      </section>

      {/* 8. CIERRE */}
      <section className={`${wrap} pb-14`}>
        <div className="rounded-3xl bg-blue-600 px-6 py-12 text-center text-white">
          <h2 className="text-2xl font-extrabold sm:text-3xl">{CIERRE.titulo}</h2>
          <p className="mx-auto mt-3 max-w-xl text-sm opacity-90 sm:text-base">{CIERRE.subtitulo}</p>
          <div className="mt-7 flex flex-col justify-center gap-3 sm:flex-row">
            <Link href={conSesion ? homeForRole(session.role, session.userId) : '/registro'}
              className="inline-flex min-h-11 items-center justify-center rounded-xl bg-white px-7 py-3 text-sm font-bold text-blue-700 transition hover:bg-blue-50">
              {conSesion ? ACCIONES.irAlPanel : ACCIONES.crearCuenta}
            </Link>
            {!conSesion && (
              <Link href="/ingresar" className="inline-flex min-h-11 items-center justify-center rounded-xl border border-white/60 px-7 py-3 text-sm font-bold text-white transition hover:bg-white/10">
                {ACCIONES.iniciarSesion}
              </Link>
            )}
          </div>
        </div>
      </section>

      <SiteFooter />
    </main>
  );
}
