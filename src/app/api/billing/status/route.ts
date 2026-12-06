// Estado del cobro con tarjeta (Paddle) para la consola del superadmin: ¿están cargadas las claves y los precios?
import { paddle } from '../paddle';

export async function GET() {
  return Response.json({
    card_configured: !!paddle.apiKey && Object.keys(paddle.prices ?? {}).length > 0,
    webhook: !!paddle.webhookSecret,
  });
}
