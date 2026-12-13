import { supabase } from '../../../lib/supabase';

// QR de pago de la ruta del cobrador (bucket privado sale-files).
// La dirección firmada solo se usa dentro del teléfono para mostrar o bajar la imagen; nunca se manda a nadie.

/** Dirección temporal de la imagen del QR de pago, para verla o bajarla en el teléfono */
export async function payQrUrl(path: string, seconds = 300): Promise<string | null> {
  const { data } = await supabase.storage.from('sale-files').createSignedUrl(path, seconds);
  return data?.signedUrl ?? null;
}

// Una sola descarga por QR mientras la app está abierta: al cambiar el QR cambia la ruta del archivo
const pngs = new Map<string, Promise<Blob | null>>();

/** Imagen del QR de pago en PNG, el único formato que el teléfono deja copiar como imagen */
export function payQrPng(path: string): Promise<Blob | null> {
  let p = pngs.get(path);
  if (!p) {
    p = bajarPng(path).catch(() => null);
    pngs.set(path, p);
    void p.then((b) => { if (!b) pngs.delete(path); }); // si falló, se vuelve a intentar al abrir otra ficha
  }
  return p;
}

async function bajarPng(path: string): Promise<Blob | null> {
  const { data } = await supabase.storage.from('sale-files').download(path);
  if (!data) return null;
  if (data.type === 'image/png') return data;
  const bmp = await createImageBitmap(data);
  const canvas = document.createElement('canvas');
  canvas.width = bmp.width; canvas.height = bmp.height;
  const ctx = canvas.getContext('2d');
  if (!ctx) { bmp.close(); return null; }
  ctx.fillStyle = '#ffffff'; // fondo blanco: un QR con transparencia se ve negro en el chat
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(bmp, 0, 0);
  bmp.close();
  return new Promise((ok) => canvas.toBlob((b) => ok(b), 'image/png'));
}

type Forma = 'copiar' | 'compartir' | null;

/** Cómo puede este teléfono pasar la imagen a WhatsApp: copiarla y abrir el chat del número, o la hoja de compartir */
export function formaDeEnvio(): Forma {
  if (typeof window === 'undefined' || typeof navigator === 'undefined') return null;
  const Item = (window as unknown as { ClipboardItem?: typeof ClipboardItem }).ClipboardItem;
  const copia = !!Item && !!navigator.clipboard?.write && (typeof Item.supports !== 'function' || Item.supports('image/png'));
  if (copia) return 'copiar';
  const prueba = new File([new Blob()], 'qr.png', { type: 'image/png' });
  if (navigator.canShare?.({ files: [prueba] })) return 'compartir';
  return null;
}

/**
 * Manda el QR de pago al cliente por WhatsApp.
 * WhatsApp no deja que una app adjunte una imagen a un número: se copia la imagen y se abre el chat de ese número
 * con el texto escrito, y el cobrador la pega y la envía. Donde no se puede copiar una imagen, se abre la hoja de
 * compartir con la imagen y el texto, y el cobrador elige el chat.
 * Debe llamarse directo desde el toque del botón (sin esperas antes), porque el teléfono solo deja copiar y abrir
 * otra app dentro de ese toque.
 */
export function enviarQrPorWhatsApp(png: Blob, phone: string, text: string): void {
  const forma = formaDeEnvio();
  if (forma === 'copiar') {
    void navigator.clipboard.write([new ClipboardItem({ 'image/png': png })]).catch(() => undefined);
    window.open(`https://wa.me/${phone}?text=${encodeURIComponent(text)}`, '_blank', 'noopener');
    return;
  }
  if (forma === 'compartir') {
    void navigator.share({ files: [new File([png], 'qr.png', { type: 'image/png' })], text }).catch(() => undefined);
  }
}
