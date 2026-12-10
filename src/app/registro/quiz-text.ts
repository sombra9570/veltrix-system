'use client';
import { useCallback } from 'react';

// Textos del asistente de registro. El registro es parte de la web pública: solo español neutro latinoamericano.
const es = {
  'subtitle': 'Comienza tu prueba gratuita de 7 días sin tarjeta de crédito y adapta la plataforma a la forma en que opera tu negocio.',
  'phone': 'Teléfono / WhatsApp (opcional)',
  'trust': '7 días gratis · Sin tarjeta de crédito · Cancela cuando quieras.',
  'unsure': 'No estoy seguro',
  'help.link': '¿Prefieres que te ayudemos? Déjanos tus datos',
  'step.sells': 'Tu negocio', 'step.rubro': 'Tu rubro', 'step.team': 'Tu equipo', 'step.details': 'Detalles', 'step.summary': 'Tu configuración', 'step.account': 'Tu cuenta',
  'step.of': 'Paso {n} de {total}',
  'price.why': 'Calculamos el plan exacto según tus sucursales y tu equipo. Todos los planes incluyen 7 días gratis sin tarjeta.',
  'sells.q': '¿Cuál es la actividad principal de tu negocio?', 'sells.hint': 'Elige la opción que corresponda.',
  'sells.products': 'Productos', 'sells.products.d': 'Venta de productos, insumos o repuestos.',
  'sells.services': 'Servicios', 'sells.services.d': 'Atención, trabajo o financiamiento: restaurantes, hoteles, reparaciones, citas, préstamos.',
  'sells.both': 'Mixto', 'sells.both.d': 'Vendes productos y también prestas servicios.',
  'biz.q': '¿Cuántos negocios distintos quieres administrar en la plataforma?', 'biz.hint': 'Cada rubro distinto es un negocio distinto (por ejemplo, un restaurante y una ferretería son 2). Varias sucursales del mismo rubro cuentan como 1 solo negocio; las sucursales se indican en la pantalla de rubro.',
  'biz.1': '1', 'biz.2': '2', 'biz.3': '3 o más',
  'br.qn': '¿Cuántas sucursales tiene el negocio {n}?', 'br.hintn': 'Cuenta solo los locales de este negocio.', 'biz.name': 'Negocio {n}',
  'br.q': '¿Cuántos locales o sucursales tienes en total?', 'br.hint': 'Incluye todos los locales de todos tus negocios.',
  'rubro.q1': '¿A qué se dedica tu negocio?', 'rubro.qn': '¿A qué se dedica el negocio {n}?',
  'rubro.hint1': 'Elige un solo grupo: reúne los rubros que se operan con el mismo personal y la misma forma de trabajo. Puedes marcar varios dentro del mismo grupo.',
  'rubro.hintn': 'Cada negocio tiene su propio rubro. Elige un solo grupo.',
  'rubro.lock': 'Este rubro pertenece a otro grupo. Si es otro negocio, agrégalo en "cuántos negocios".',
  'rubro.streetOnly': 'Crédito y cobranza no se combina con ningún otro rubro. Al elegirlo se desmarcan los demás.',
  'rubro.picked': 'Tu panel incluirá', 'rubro.dontKnow': 'No sé cuál elegir',
  'rubro.guideQ': '¿Qué actividades realizas en una jornada normal?', 'rubro.guideHint': 'Elige la que más se parezca y te mostraremos los rubros que corresponden.',
  'rubro.guideBack': 'Ver todos los grupos',
  'rubro.missing': 'Elige al menos un rubro para cada negocio, o pulsa "No sé cuál elegir".',
  'g.gastronomy': 'Restaurante / Cafetería', 'g.commerce': 'Comercio / Tienda', 'g.distribution': 'Distribución a otros negocios',
  'g.workshop': 'Servicios / Taller', 'g.care': 'Atención a personas (citas, clases)', 'g.lending': 'Crédito y cobranza',
  'g.lodging': 'Hotel / Alojamiento', 'g.transport': 'Transporte y mensajería',
  'a.sell': 'Vender en tienda, al por menor o por mayor', 'a.food': 'Preparar comidas y bebidas', 'a.repair': 'Reparar o dar mantenimiento',
  'a.route': 'Distribuir a otros negocios', 'a.loans': 'Prestar dinero y cobrar cuotas', 'a.care': 'Atender a personas con citas o clases',
  'a.stay': 'Alojar huéspedes', 'a.move': 'Transportar personas o paquetes',
  'team.q': '¿Cuántas personas integran tu equipo?', 'team.hint': 'Sin contarte a ti.',
  'team.s0': 'Solo yo', 'team.s1': '1 a 2', 'team.s2': '3 a 6', 'team.s3': '7 a 14', 'team.s4': '15 a 29', 'team.s5': '30 a 49', 'team.s6': '50 a 64',
  'team.solo': 'Trabajarás solo: tendrás todo en una sola pantalla. Al crecer, podrás sumar trabajadores sin perder el control.',
  'team.small': 'Con equipos pequeños conviene que una persona cumpla dos funciones (por ejemplo, cajero y vendedor), así se mantiene el control del dinero. Se configura después en "Equipo".',
  'team.rolesQ': '¿Qué cargos tienes o necesitas?', 'team.rolesHint': 'Marca los cargos que tienes o necesitas. Puedes cambiarlos en cualquier momento.',
  'det.title': 'Preguntas sobre tu operación',
  'det.tables': '¿Atiendes clientes en mesas?', 'det.delivery': '¿Haces pedidos a domicilio o envíos?', 'det.credit': '¿Vendes a crédito o en cuotas?',
  'det.hotelTables': '¿Tienes restaurante o cafetería con mesas?', 'det.roomService': '¿Ofreces servicio a la habitación?',
  'det.invoice': '¿Necesitas emitir facturas?', 'det.ai': '¿Quieres un asistente de orientación?',
  'yes': 'Sí', 'no': 'No', 'later': 'Todavía no sé', 'aiyes': 'Sí, quiero orientación', 'aino': 'No por ahora',
  'det.missing': 'Responde todas las preguntas; si tienes dudas, elige "No estoy seguro".',
  'sum.title': 'Configuración propuesta', 'sum.business': 'Negocio {n}', 'sum.modules': 'Módulos', 'sum.roles': 'Cargos',
  'sum.solo': 'Todo en una sola pantalla, sin trabajadores por ahora', 'sum.extras': 'Complementos', 'sum.none': 'Ninguno por ahora',
  'sum.defaults': 'Valores iniciales (puedes cambiarlos en cualquier momento)',
  'sum.d.sells': 'Se muestran los rubros de productos y servicios.', 'sum.d.biz': 'Empiezas con 1 negocio; podrás agregar otros después.',
  'sum.d.br': 'Empiezas con 1 sucursal; podrás agregar más cuando lo necesites.', 'sum.d.team': 'Se considera un equipo de 2 personas; se ajusta al crecer.',
  'sum.d.tables': 'Las mesas quedan configuradas; si no las usas, se desactivan.', 'sum.d.delivery': 'Los pedidos a domicilio quedan listos para activarlos después.',
  'sum.d.credit': 'Las ventas a crédito no se activan; puedes habilitarlas cuando las necesites.',
  'sum.d.rubro': 'El rubro lo definimos contigo al ingresar.',
  'help.title': 'Asistencia personalizada', 'help.body': 'Marcaste varias veces "No estoy seguro", y es normal: no hace falta tener todo definido. Déjanos tus datos y un asesor de nuestro equipo se comunicará contigo para definir la configuración que necesitas. No genera ningún compromiso.',
  'help.bodyManual': 'Dinos cómo contactarte y un asesor de nuestro equipo te ayudará a definir lo que necesitas.',
  'help.name': 'Nombre completo', 'help.phone': 'Celular (con código de país)', 'help.email': 'Correo electrónico', 'help.place': 'Ciudad y país desde donde nos escribes',
  'help.note': '¿Quieres agregar algún comentario? (opcional)', 'help.send': 'Enviar mis datos', 'help.sending': 'Enviando…', 'help.back': 'Volver al cuestionario',
  'help.ok.title': 'Recibimos tus datos', 'help.ok.body': 'Un asesor se comunicará contigo a la brevedad. Mientras tanto, puedes volver al inicio.', 'help.ok.home': 'Ir al inicio',
  'help.e.name': 'Escribe tu nombre completo.', 'help.e.phone': 'Revisa tu número de celular.', 'help.e.email': 'Revisa tu correo electrónico.',
  'help.e.place': 'Escribe tu ciudad y país.', 'help.e.limit': 'Ya recibimos varias solicitudes tuyas. Espera unos minutos; nos comunicaremos a la brevedad.', 'help.e.generic': 'No pudimos enviar tus datos. Inténtalo de nuevo.',
  'e.emailExists': 'Ya existe una cuenta con este correo. Inicia sesión con él o usa otro correo para crear un negocio nuevo.',
  'e.confirmEmail': 'Te enviamos un correo para confirmar tu cuenta. Ábrelo y después inicia sesión con tu correo y contraseña.',
  'e.generic': 'No pudimos crear tu cuenta. Revisa tu conexión e inténtalo de nuevo; si sigue, escríbenos a hola@veltrixsystem.app.',
  'e.login': 'Iniciar sesión',
  'btn.next': 'Continuar →', 'btn.back': '← Atrás',
  'val.sells': 'Elige la actividad principal de tu negocio.', 'val.biz': 'Elige cuántos negocios quieres administrar.', 'val.br': 'Elige cuántos locales tienes.', 'val.team': 'Elige cuántas personas integran tu equipo.',
} as const;

export type QKey = keyof typeof es;

export function useQ() {
  return useCallback((key: QKey, vars?: Record<string, string | number>) => {
    let s: string = es[key];
    if (vars) for (const [k, v] of Object.entries(vars)) s = s.split(`{${k}}`).join(String(v));
    return s;
  }, []);
}
