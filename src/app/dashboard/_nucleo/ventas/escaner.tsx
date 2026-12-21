'use client';
import { useEffect, useRef, useState } from 'react';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { Sheet } from '../interfaz/sheet';

/** Lector de códigos del navegador (Chrome en Android y computadora). Safari en iPhone no lo trae. */
type Detector = { detect: (src: HTMLVideoElement) => Promise<{ rawValue: string }[]> };
type DetectorCtor = new (o?: { formats?: string[] }) => Detector;
const detectorCtor = (): DetectorCtor | null =>
  typeof window !== 'undefined' && 'BarcodeDetector' in window ? (window as unknown as { BarcodeDetector: DetectorCtor }).BarcodeDetector : null;

/** El equipo puede leer códigos con la cámara */
export const canScan = () => detectorCtor() !== null;

/** Lee un código de barras con la cámara y lo entrega una sola vez */
export function BarcodeScanner({ onCode, onClose }: { onCode: (code: string) => void; onClose: () => void }) {
  const { t } = useT();
  const video = useRef<HTMLVideoElement>(null);
  // Sin lector en este navegador: se avisa desde el primer dibujo (se abre solo al tocar, siempre en el navegador)
  const [error, setError] = useState(() => !detectorCtor());
  const got = useRef(onCode);
  useEffect(() => { got.current = onCode; }, [onCode]);

  useEffect(() => {
    const Ctor = detectorCtor();
    if (!Ctor) return;
    const detector = new Ctor({ formats: ['ean_13', 'ean_8', 'upc_a', 'upc_e', 'code_128', 'code_39', 'itf', 'qr_code'] });
    let stream: MediaStream | null = null;
    let timer: ReturnType<typeof setTimeout> | null = null;
    let done = false;
    const tick = async () => {
      if (done || !video.current) return;
      try {
        const found = await detector.detect(video.current);
        const code = found.find((f) => f.rawValue.trim())?.rawValue.trim();
        if (code) { done = true; got.current(code); return; }
      } catch { /* cuadro sin imagen todavía */ }
      timer = setTimeout(tick, 250);
    };
    navigator.mediaDevices?.getUserMedia({ video: { facingMode: 'environment' }, audio: false })
      .then(async (s) => {
        if (done) { s.getTracks().forEach((x) => x.stop()); return; }
        stream = s;
        if (video.current) { video.current.srcObject = s; await video.current.play().catch(() => undefined); }
        tick();
      })
      .catch(() => setError(true));
    return () => {
      done = true;
      if (timer) clearTimeout(timer);
      stream?.getTracks().forEach((x) => x.stop());
    };
  }, []);

  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <h2 className="mb-3 font-bold">📷 {t('pos.scan')}</h2>
      {error
        ? <p className={`text-sm ${ui.muted}`}>{t('pos.scanError')}</p>
        : <video ref={video} muted playsInline className="aspect-[4/3] w-full rounded-2xl bg-black object-cover" />}
      <p className={`mt-2 text-xs ${ui.muted}`}>{t('pos.scanHint')}</p>
    </Sheet>
  );
}
