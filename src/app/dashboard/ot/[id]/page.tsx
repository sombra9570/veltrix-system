import { Suspense } from 'react';
import { RouteLoading } from '../../_nucleo/interfaz/route-loading';
import { IrALaOrden } from './ir';

/** QR de la etiqueta del equipo: lleva a la orden en la pantalla del taller de quien escanea */
export default function Page({ params }: { params: Promise<{ id: string }> }) {
  return <Suspense fallback={<RouteLoading />}><IrALaOrden params={params} /></Suspense>;
}
