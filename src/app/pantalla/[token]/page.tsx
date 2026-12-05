import { Suspense } from 'react';
import type { Metadata } from 'next';
import { ReadyScreen } from './ready-screen';

type Props = { params: Promise<{ token: string }> };

// Pantalla de pedidos listos para una TV del local: no se indexa en buscadores
export const metadata: Metadata = { title: 'Pedidos', robots: { index: false, follow: false } };

async function Content({ params }: Props) {
  const { token } = await params;
  return <ReadyScreen token={token} />;
}

export default function ScreenPage({ params }: Props) {
  return (
    <Suspense fallback={<div className="min-h-dvh bg-slate-950" />}>
      <Content params={params} />
    </Suspense>
  );
}
