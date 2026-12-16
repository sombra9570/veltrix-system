// Archivos de clientes (bucket privado customer-files): ruta <org>/<cliente>/<tipo>-<hora>.<ext>.
// La foto se comprime antes de subirla (nunca se sube el original) y se ve solo con un enlace temporal.
// Quién puede subir o ver cada archivo lo decide la base (can_upload_customer_file / can_access_customer_file).
import { supabase } from '../../../../lib/supabase';
import { compressImage, extFor } from '../datos/image';

const BUCKET = 'customer-files';

/** Sube la foto comprimida y devuelve su ruta (la que se guarda en la base) */
export async function uploadCustomerFile(orgId: string, customerId: string, file: File, kind: string): Promise<string> {
  const blob = await compressImage(file);
  const path = `${orgId}/${customerId}/${kind}-${Date.now()}.${extFor(blob)}`;
  const { error } = await supabase.storage.from(BUCKET).upload(path, blob, { contentType: blob.type, upsert: false });
  if (error) throw new Error(`PHOTO:${error.message}`);
  return path;
}

/** Enlace temporal (60 s por defecto) para ver un archivo: nunca queda público */
export async function customerFileUrl(path: string, seconds = 60): Promise<string | null> {
  const { data } = await supabase.storage.from(BUCKET).createSignedUrl(path, seconds);
  return data?.signedUrl ?? null;
}
