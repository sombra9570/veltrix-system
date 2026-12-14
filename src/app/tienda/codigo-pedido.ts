// Código corto de un pedido de la tienda en línea: el mismo que el cliente manda por WhatsApp
// y el que ve el local en su lista de pedidos, para que ambos hablen del mismo pedido.
export const codigoPedido = (requestId: string) => requestId.slice(0, 4).toUpperCase();
