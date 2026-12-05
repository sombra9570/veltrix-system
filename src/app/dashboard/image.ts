/**
 * Comprime una foto en el mismo teléfono antes de subirla:
 * lado mayor 1280 px, WebP (o JPEG si el navegador no sabe WebP), calidad 0.72, tope ~250 KB.
 * Una foto de 4–5 MB queda en ~80–200 KB y un documento de identidad se sigue leyendo.
 */
export const MAX_UPLOAD_BYTES = 250_000; // los buckets aceptan 1 MB: este es el objetivo de peso, no el límite

export async function compressImage(file: File, maxSide = 1280, quality = 0.72, maxBytes = MAX_UPLOAD_BYTES): Promise<Blob> {
  let bitmap: ImageBitmap | HTMLImageElement;
  try { bitmap = await loadImage(file); } catch { throw new Error('PHOTO_UNREADABLE'); }
  let side = maxSide;
  let q = quality;
  let best: Blob | null = null;
  // Si la foto es muy detallada y pesa demasiado, se baja la calidad y luego el tamaño hasta que quepa
  for (let i = 0; i < 8; i++) {
    const scale = Math.min(1, side / Math.max(bitmap.width, bitmap.height));
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(bitmap.width * scale));
    canvas.height = Math.max(1, Math.round(bitmap.height * scale));
    const ctx = canvas.getContext('2d');
    if (!ctx) throw new Error('PHOTO_UNREADABLE');
    ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    // WebP; si el navegador no lo sabe (Safari), JPEG
    let blob = await toBlob(canvas, 'image/webp', q);
    if (!blob || blob.type !== 'image/webp') {
      // JPEG no tiene transparencia: se pone fondo blanco para que un PNG transparente no quede negro
      ctx.globalCompositeOperation = 'destination-over';
      ctx.fillStyle = '#fff';
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.globalCompositeOperation = 'source-over';
      blob = await toBlob(canvas, 'image/jpeg', q);
    }
    if (!blob) throw new Error('PHOTO_UNREADABLE');
    best = blob;
    if (blob.size <= maxBytes) return blob;
    if (q > 0.55) q -= 0.1; else { side = Math.round(side * 0.8); q = 0.6; }
  }
  if (best && best.size <= 1_000_000) return best;
  throw new Error('PHOTO_TOO_BIG');
}

function toBlob(canvas: HTMLCanvasElement, type: string, quality: number): Promise<Blob | null> {
  return new Promise((resolve) => canvas.toBlob((b) => resolve(b), type, quality));
}

async function loadImage(file: File): Promise<ImageBitmap | HTMLImageElement> {
  if ('createImageBitmap' in window) {
    try {
      // respeta la orientación de la foto del celular
      return await createImageBitmap(file, { imageOrientation: 'from-image' } as ImageBitmapOptions);
    } catch { /* se intenta con <img> */ }
  }
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => { URL.revokeObjectURL(url); resolve(img); };
    img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('image')); };
    img.src = url;
  });
}

export function extFor(blob: Blob) {
  return blob.type === 'image/webp' ? 'webp' : 'jpg';
}

/** Miniatura para listas: ~480 px y menos de 45 KB (nítida en pantallas de celular). La foto grande se baja solo al tocarla. */
export const THUMB_SIDE = 480;
export const THUMB_BYTES = 45_000;
export const makeThumb = (file: File | Blob) => compressImage(file as File, THUMB_SIDE, 0.7, THUMB_BYTES);
/** La miniatura vive junto a la foto, con "-t" antes de la extensión (p-123-1700.webp → p-123-1700-t.webp) */
export const thumbPath = (path: string) => path.replace(/(\.[a-z0-9]+)$/i, '-t$1');
/** Enlace de la miniatura (si la foto es antigua y no la tiene, la pantalla vuelve sola a la foto grande) */
export function storeThumbUrl(path: string | null | undefined) {
  return path ? storeImageUrl(thumbPath(path)) : null;
}

/** Enlace público de una foto de la tienda (bucket público "store-images") */
export function storeImageUrl(path: string | null | undefined) {
  if (!path) return null;
  const base = process.env.NEXT_PUBLIC_SUPABASE_URL ?? '';
  return `${base}/storage/v1/object/public/store-images/${path}`;
}

/**
 * Logo listo para subir, ajustado solo:
 * - recorta los bordes vacíos (transparentes o del color del fondo) para que el logo llene su espacio,
 * - lo deja de 512 px de lado mayor como máximo,
 * - conserva la transparencia (PNG o WebP); si no tiene, WebP o JPEG.
 * Funciona en iPhone (Safari no sabe WebP: usa PNG achicando hasta que pese poco).
 */
/** Formatos de logo que se aceptan: lo que suba el cliente (PNG, JPG, SVG, WebP, HEIC, GIF, BMP, ICO, AVIF, TIFF) */
export const LOGO_ACCEPT = 'image/*,.svg,.svgz,.png,.jpg,.jpeg,.webp,.heic,.heif,.gif,.bmp,.ico,.avif,.tif,.tiff';

export async function prepareLogo(file: File): Promise<{ blob: Blob; ext: string; transparent: boolean }> {
  let src: ImageBitmap | HTMLImageElement;
  // SVG: se dibuja en alta resolución y se guarda como imagen liviana (no se guarda el SVG: puede traer código)
  const isSvg = file.type === 'image/svg+xml' || /\.svgz?$/i.test(file.name || '');
  const isHeic = /image\/hei[cf]/i.test(file.type) || /\.hei[cf]$/i.test(file.name || '');
  try { src = isSvg ? await loadSvg(file) : await loadImage(file); } catch { throw new Error(isHeic ? 'PHOTO_HEIC' : 'PHOTO_UNREADABLE'); }
  const W = src.width, H = src.height;
  if (!W || !H) throw new Error('PHOTO_UNREADABLE');
  // Se analiza en una copia chica (rápido aun con fotos grandes)
  const a = Math.min(1, 600 / Math.max(W, H));
  const cw = Math.max(1, Math.round(W * a)), ch = Math.max(1, Math.round(H * a));
  const c0 = document.createElement('canvas'); c0.width = cw; c0.height = ch;
  const x0 = c0.getContext('2d', { willReadFrequently: true });
  if (!x0) throw new Error('PHOTO_UNREADABLE');
  x0.drawImage(src, 0, 0, cw, ch);
  const px = x0.getImageData(0, 0, cw, ch).data;
  const at = (x: number, y: number) => (y * cw + x) * 4;
  let transparent = false;
  for (let i = 3; i < px.length; i += 4) if (px[i] < 250) { transparent = true; break; }
  // Color de fondo: el de las esquinas (si son parecidas entre sí)
  const corners = [at(0, 0), at(cw - 1, 0), at(0, ch - 1), at(cw - 1, ch - 1)];
  const bg = [0, 1, 2].map((k) => Math.round(corners.reduce((s, i) => s + px[i + k], 0) / 4));
  const cornersSame = corners.every((i) => Math.abs(px[i] - bg[0]) + Math.abs(px[i + 1] - bg[1]) + Math.abs(px[i + 2] - bg[2]) < 60);
  const isBg = (i: number) => px[i + 3] < 16 || (cornersSame && px[i + 3] > 240 && Math.abs(px[i] - bg[0]) + Math.abs(px[i + 1] - bg[1]) + Math.abs(px[i + 2] - bg[2]) < 45);
  let minX = cw, minY = ch, maxX = -1, maxY = -1;
  for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
    if (!isBg(at(x, y))) { if (x < minX) minX = x; if (x > maxX) maxX = x; if (y < minY) minY = y; if (y > maxY) maxY = y; }
  }
  // Recorte con un pequeño margen; si no encontró nada, la imagen entera
  let sx = 0, sy = 0, sw = W, sh = H;
  if (maxX >= minX && maxY >= minY) {
    const pad = Math.round(Math.max(maxX - minX, maxY - minY) * 0.04);
    const bx = Math.max(0, minX - pad), by = Math.max(0, minY - pad);
    const bw = Math.min(cw, maxX + pad + 1) - bx, bh = Math.min(ch, maxY + pad + 1) - by;
    sx = Math.floor(bx / a); sy = Math.floor(by / a); sw = Math.min(W - sx, Math.ceil(bw / a)); sh = Math.min(H - sy, Math.ceil(bh / a));
  }
  const draw = (side: number) => {
    const s = Math.min(1, side / Math.max(sw, sh));
    const cv = document.createElement('canvas');
    cv.width = Math.max(1, Math.round(sw * s)); cv.height = Math.max(1, Math.round(sh * s));
    const ctx = cv.getContext('2d')!;
    if (!transparent) { ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, cv.width, cv.height); }
    ctx.drawImage(src, sx, sy, sw, sh, 0, 0, cv.width, cv.height);
    return cv;
  };
  for (const side of [512, 400, 320, 256, 200]) {
    const cv = draw(side);
    const webp = await toBlob(cv, 'image/webp', 0.9);
    if (webp && webp.type === 'image/webp' && webp.size <= 300_000) return { blob: webp, ext: 'webp', transparent };
    if (transparent) {
      const png = await toBlob(cv, 'image/png', 1);
      if (png && png.size <= 300_000) return { blob: png, ext: 'png', transparent };
    } else {
      const jpg = await toBlob(cv, 'image/jpeg', 0.88);
      if (jpg && jpg.size <= 300_000) return { blob: jpg, ext: 'jpg', transparent };
    }
  }
  throw new Error('PHOTO_TOO_BIG');
}

/** Carga un SVG con un tamaño real (muchos logos SVG solo traen viewBox) para poder dibujarlo nítido */
async function loadSvg(file: File): Promise<HTMLImageElement> {
  const text = await file.text();
  const doc = new DOMParser().parseFromString(text, 'image/svg+xml');
  const svg = doc.documentElement;
  if (!svg || svg.nodeName.toLowerCase() !== 'svg') throw new Error('image');
  const num = (v: string | null) => { const n = parseFloat(v ?? ''); return Number.isFinite(n) && n > 0 ? n : 0; };
  const vb = (svg.getAttribute('viewBox') ?? '').split(/[\s,]+/).map(Number);
  let w = num(svg.getAttribute('width')), h = num(svg.getAttribute('height'));
  if ((!w || !h) && vb.length === 4 && vb[2] > 0 && vb[3] > 0) { w = vb[2]; h = vb[3]; }
  if (!w || !h) { w = 512; h = 512; }
  // Se lleva a 1024 px de lado mayor para que al achicar quede nítido
  const k = 1024 / Math.max(w, h);
  svg.setAttribute('width', String(Math.round(w * k)));
  svg.setAttribute('height', String(Math.round(h * k)));
  if (!svg.getAttribute('viewBox')) svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
  const blob = new Blob([new XMLSerializer().serializeToString(svg)], { type: 'image/svg+xml' });
  const url = URL.createObjectURL(blob);
  try {
    return await new Promise<HTMLImageElement>((resolve, reject) => {
      const img = new Image();
      img.onload = () => resolve(img);
      img.onerror = () => reject(new Error('image'));
      img.src = url;
    });
  } finally { setTimeout(() => URL.revokeObjectURL(url), 1000); }
}
