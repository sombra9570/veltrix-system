'use client';
import { Reports } from '../../_nucleo/reportes/informes';
import { useStaffOrg } from '../../_nucleo/reportes/informes';

export default function Page() {
  const orgId = useStaffOrg();
  return <Reports orgId={orgId} mode="review" />;
}
