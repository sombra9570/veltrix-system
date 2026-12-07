import { Loading } from './fit';

/**
 * Lo que se ve al instante al tocar otra pantalla del menú, mientras la nueva termina de cargar:
 * el menú queda igual y el contenido cambia de inmediato (no se queda la pantalla anterior).
 */
export function RouteLoading() {
  return (
    <div className="pt-1">
      <Loading />
    </div>
  );
}
