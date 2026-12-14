import { Suspense } from 'react';
import type { Metadata } from 'next';
import { TallerTv } from './taller-tv';

type Props = { params: Promise<{ token: string }> };

// Tablero del taller para una TV del local: no se indexa en buscadores
export const metadata: Metadata = { title: 'Taller', robots: { index: false, follow: false } };

async function Content({ params }: Props) {
  const { token } = await params;
  return <TallerTv token={token} />;
}

export default function WorkshopScreenPage({ params }: Props) {
  return (
    <Suspense fallback={<div className="min-h-dvh bg-slate-950" />}>
      <Content params={params} />
    </Suspense>
  );
}
