'use client';
import { DeliveryPanel } from '../../_rubros/delivery/delivery';
import { PosTabs } from '../../_nucleo/ventas/pos-tabs';

export default function OwnerDeliveryPage() {
  return (
    <div className="space-y-5">
      <PosTabs />
      <DeliveryPanel />
    </div>
  );
}
