'use client';
import { TablesScreen } from '../../_rubros/restaurante/tables';
import { PosTabs } from '../../_nucleo/ventas/pos-tabs';

export default function Page() {
  return (
    <div className="space-y-5">
      <PosTabs />
      <TablesScreen manage />
    </div>
  );
}
