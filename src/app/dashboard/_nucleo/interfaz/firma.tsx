'use client';
// Firma dibujada con el dedo o el mouse en el equipo de recepción (consentimientos del gimnasio y de belleza).
import { useEffect, useRef, type PointerEvent } from 'react';
import { ui } from '../../../site-header';

/** Firma dibujada con el dedo o el mouse; devuelve la imagen PNG (o null si está vacía) */
export function SignaturePad({ onChange, label, clearLabel }: { onChange: (png: string | null) => void; label: string; clearLabel: string }) {
  const ref = useRef<HTMLCanvasElement>(null);
  const drawing = useRef(false);
  const dirty = useRef(false);

  useEffect(() => {
    const c = ref.current;
    const g = c?.getContext('2d');
    if (!c || !g) return;
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, c.width, c.height);
    g.strokeStyle = '#0f172a'; g.lineWidth = 2.5; g.lineCap = 'round'; g.lineJoin = 'round';
  }, []);

  const point = (e: PointerEvent<HTMLCanvasElement>) => {
    const c = ref.current as HTMLCanvasElement;
    const r = c.getBoundingClientRect();
    return { x: ((e.clientX - r.left) * c.width) / r.width, y: ((e.clientY - r.top) * c.height) / r.height };
  };
  const down = (e: PointerEvent<HTMLCanvasElement>) => {
    const g = ref.current?.getContext('2d');
    if (!g) return;
    e.currentTarget.setPointerCapture(e.pointerId);
    drawing.current = true;
    const p = point(e);
    g.beginPath(); g.moveTo(p.x, p.y);
  };
  const move = (e: PointerEvent<HTMLCanvasElement>) => {
    const g = ref.current?.getContext('2d');
    if (!g || !drawing.current) return;
    const p = point(e);
    g.lineTo(p.x, p.y); g.stroke();
    dirty.current = true;
  };
  const up = () => {
    if (!drawing.current) return;
    drawing.current = false;
    onChange(dirty.current ? (ref.current as HTMLCanvasElement).toDataURL('image/png') : null);
  };
  const clear = () => {
    const c = ref.current;
    const g = c?.getContext('2d');
    if (!c || !g) return;
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, c.width, c.height);
    dirty.current = false;
    onChange(null);
  };

  return (
    <div className="space-y-1">
      <div className="flex items-center justify-between">
        <span className={ui.label}>{label}</span>
        <button type="button" onClick={clear} className={`text-xs ${ui.muted} hover:underline`}>{clearLabel}</button>
      </div>
      <canvas ref={ref} width={600} height={200} aria-label={label} onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerLeave={up}
        className="h-40 w-full touch-none rounded-xl border border-slate-300 bg-white dark:border-slate-700" />
    </div>
  );
}
