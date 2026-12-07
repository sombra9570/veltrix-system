'use client';
import { Reports } from '../../_nucleo/reportes/informes';
import { useOwner } from '../owner-context';

export default function Page() {
  const { orgId } = useOwner();
  return <Reports orgId={orgId} mode="review" owner />;
}
