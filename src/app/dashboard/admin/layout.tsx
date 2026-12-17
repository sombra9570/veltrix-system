'use client';
import { VerificacionDosPasos } from './verificacion';

// Toda la consola de la plataforma (Consola, Soporte, Bandeja de avisos, Contador) pasa por la verificación en dos pasos
export default function AdminLayout({ children }: { children: React.ReactNode }) {
  return <VerificacionDosPasos>{children}</VerificacionDosPasos>;
}
