'use client';
import { TablesScreen } from '../../tables';
import { PosTabs } from '../../pos-tabs';

export default function Page() {
  return (
    <div className="space-y-5">
      <PosTabs />
      <TablesScreen manage />
    </div>
  );
}
