/* Rubros de comida: su inventario son los Insumos (lo que se compra y se gasta con las recetas);
   lo que se vende en el punto de venta vive aparte, en Productos. */
export const FOOD_CATEGORIES = ['restaurant', 'fast_food', 'bakery'];

/** Todos los rubros del negocio son de comida (un negocio mixto con tienda sigue con Inventario) */
export const allFoodCategories = (categories: string[]) => categories.length > 0 && categories.every((c) => FOOD_CATEGORIES.includes(c));
