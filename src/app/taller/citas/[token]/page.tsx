import { Suspense } from 'react';
import type { Metadata } from 'next';
import { PedirCita } from './pedir-cita';

type Props = { params: Promise<{ token: string }> };

// Enlace de citas de una sucursal (lo comparte el taller): no se indexa en buscadores
export const metadata: Metadata = { title: 'Pedir cita', robots: { index: false, follow: false } };

async function Content({ params }: Props) {
  const { token } = await params;
  return <PedirCita token={token} />;
}

export default function BookingPage({ params }: Props) {
  return (
    <Suspense fallback={<div className="min-h-dvh bg-slate-50 dark:bg-slate-950" />}>
      <Content params={params} />
    </Suspense>
  );
}
