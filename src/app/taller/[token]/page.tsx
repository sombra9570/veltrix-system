import { Suspense } from 'react';
import type { Metadata } from 'next';
import { OrdenCliente } from './orden-cliente';

type Props = { params: Promise<{ token: string }> };

// Cada orden tiene su propio enlace: no se indexa en buscadores
export const metadata: Metadata = { title: 'Orden de trabajo', robots: { index: false, follow: false } };

async function Content({ params }: Props) {
  const { token } = await params;
  return <OrdenCliente token={token} />;
}

export default function WorkOrderPage({ params }: Props) {
  return (
    <Suspense fallback={<div className="min-h-dvh bg-slate-50 dark:bg-slate-950" />}>
      <Content params={params} />
    </Suspense>
  );
}
