// Textos legales de Veltrix (solo español, como toda la web pública).
// Antes de cambiar algo importante (precios, plazos, reembolsos) se avisa a los clientes.
export type LegalDoc = { title: string; updated: string; intro: string; sections: { h: string; p: string[] }[] };
export type LegalKind = 'terms' | 'privacy' | 'refunds';

const ACTUALIZADO = 'Diciembre de 2026';
const CONTACTO = 'hola@veltrixsystem.app';

export const LEGAL: Record<LegalKind, LegalDoc> = {
  terms: {
    title: 'Términos y condiciones de uso',
    updated: ACTUALIZADO,
    intro: 'Bienvenido a Veltrix System. Al crear una cuenta, acceder o utilizar nuestra plataforma web o móvil (en adelante, el "Servicio"), aceptas estos Términos y Condiciones. Si utilizas el Servicio en representación de una empresa o negocio, declaras contar con autorización para aceptar estos términos en su nombre.',
    sections: [
      { h: '1. Descripción del Servicio', p: [
        'Veltrix System es una plataforma de gestión operativa y control para negocios de distintos rubros (como restaurantes, hoteles, comercio, cobranza y servicios). El Servicio permite administrar ventas, caja, inventario, operaciones por rol, sucursales y reportes desde un entorno centralizado.',
      ] },
      { h: '2. Registro y seguridad de la cuenta', p: [
        'Debes proporcionar información veraz y actualizada al registrarte.',
        'Eres responsable de mantener la confidencialidad de tus contraseñas y de administrar los permisos de los usuarios que crees dentro de tu cuenta (cajeros, vendedores, meseros, cobradores, entre otros).',
        'Veltrix System no se hace responsable por pérdidas derivadas del uso indebido de credenciales compartidas sin control dentro de tu organización.',
      ] },
      { h: '3. Prueba gratuita y suscripciones', p: [
        'Ofrecemos un periodo de prueba gratuita de 7 días sin requerir tarjeta de crédito al momento del registro.',
        'Al finalizar el periodo de prueba, podrás elegir el plan que mejor se adapte a tu negocio para continuar utilizando la plataforma.',
        'Los planes se facturan de forma periódica (mensual o anual, según la modalidad elegida) y se renuevan automáticamente salvo que canceles antes de la fecha de renovación.',
      ] },
      { h: '4. Propiedad de los datos', p: [
        'Todos los datos operativos, registros de ventas, inventarios, clientes y movimientos ingresados en Veltrix System pertenecen exclusivamente a ti o a tu empresa. Nos otorgas únicamente la autorización necesaria para alojar, procesar y respaldar dicha información con el fin de brindarte el Servicio.',
      ] },
      { h: '5. Uso aceptable', p: [
        'Queda prohibido utilizar la plataforma para actividades ilícitas, intentar vulnerar la seguridad del sistema, acceder a datos de otras empresas o realizar ingeniería inversa sobre el software.',
      ] },
      { h: '6. Disponibilidad y soporte', p: [
        'Trabajamos de forma continua para mantener la plataforma estable y accesible. No obstante, pueden existir interrupciones programadas por mantenimiento o fallos externos de conectividad. En funciones con modo sin conexión, la sincronización se realizará una vez que el dispositivo recupere acceso a internet.',
      ] },
      { h: '7. Modificaciones', p: [
        'Podemos actualizar estos Términos periódicamente. Cuando realicemos cambios relevantes, lo notificaremos dentro de la plataforma o al correo electrónico registrado.',
        `Contacto: ${CONTACTO}`,
      ] },
    ],
  },
  privacy: {
    title: 'Política de privacidad',
    updated: ACTUALIZADO,
    intro: 'En Veltrix System respetamos tu privacidad y protegemos la información de tu negocio y de tu equipo. Esta política explica qué datos recopilamos, cómo los utilizamos y cómo los resguardamos.',
    sections: [
      { h: '1. Información que recopilamos', p: [
        'Datos de registro: nombre, nombre del negocio, correo electrónico, teléfono de contacto y país/moneda.',
        'Datos operativos: registros de ventas, movimientos de caja, inventarios, órdenes, reservas, cartera de cobros y usuarios internos creados por el administrador.',
        'Datos técnicos: información básica del dispositivo, navegador, dirección IP y registros de actividad para seguridad, auditoría y mejora del rendimiento.',
      ] },
      { h: '2. Cómo utilizamos la información', p: [
        'Utilizamos tus datos únicamente para:',
        'Proveer, operar y mantener las funcionalidades de Veltrix System.',
        'Gestionar el acceso por roles y el historial de acciones dentro de tu cuenta.',
        'Brindar soporte técnico y enviar notificaciones importantes sobre el servicio o tu suscripción.',
        'Prevenir fraudes, accesos no autorizados y fallos técnicos.',
      ] },
      { h: '3. Aislamiento y seguridad de los datos', p: [
        'Cada empresa cuenta con su información separada de otros clientes.',
        'Toda comunicación entre tu dispositivo y nuestros servidores viaja mediante conexión cifrada.',
        'Aplicamos controles de acceso por rol y registro de auditoría sobre las operaciones realizadas.',
      ] },
      { h: '4. Compartición con terceros', p: [
        'No vendemos, alquilamos ni comercializamos los datos de tu negocio. Solo utilizamos proveedores tecnológicos de infraestructura y pagos bajo estrictos estándares de seguridad y confidencialidad para el funcionamiento del Servicio.',
      ] },
      { h: '5. Derechos del usuario', p: [
        `Como titular de la cuenta, puedes acceder, actualizar, exportar o solicitar la eliminación de tus datos escribiendo a ${CONTACTO}. Tras la cancelación definitiva de una cuenta, los datos se eliminarán o anonimizarán conforme a nuestros plazos operativos y obligaciones legales.`,
        `Contacto: ${CONTACTO}`,
      ] },
    ],
  },
  refunds: {
    title: 'Política de cancelación y reembolsos',
    updated: ACTUALIZADO,
    intro: 'Queremos que uses Veltrix System con total tranquilidad y claridad desde el primer día.',
    sections: [
      { h: '1. Prueba gratuita de 7 días', p: [
        'Puedes probar Veltrix System durante 7 días sin costo y sin ingresar datos de tarjeta.',
        'Si decides no continuar antes o al finalizar los 7 días, no se realizará ningún cobro.',
      ] },
      { h: '2. Cancelación de suscripción', p: [
        `Puedes cancelar tu suscripción en cualquier momento desde la configuración de tu cuenta o escribiendo a ${CONTACTO}.`,
        'Al cancelar, mantendrás el acceso hasta el final del periodo ya pagado y no se generarán cobros futuros.',
      ] },
      { h: '3. Solicitudes de reembolso', p: [
        'Planes mensuales: debido a que contamos con una prueba gratuita de 7 días para evaluar la plataforma antes de pagar, los pagos mensuales ya procesados no son reembolsables, salvo en casos de cobro duplicado o error técnico atribuible a Veltrix System.',
        `Planes anuales: si adquiriste un plan anual y solicitas la cancelación dentro de los primeros 7 días posteriores al pago inicial, podrás solicitar el reembolso total escribiendo a ${CONTACTO}. Pasado ese plazo, podrás cancelar la renovación futura sin reembolso proporcional del periodo restante.`,
      ] },
      { h: '4. Cómo solicitar un reembolso o aclaración', p: [
        `Envía un correo a ${CONTACTO} indicando el correo registrado en tu cuenta, el nombre de tu negocio y el comprobante o detalle del pago. Nuestro equipo revisará tu solicitud y te responderá en un plazo máximo de 3 días hábiles.`,
      ] },
    ],
  },
};
