#!/usr/bin/env python3
"""Escribe en supabase/migrations/ cada migración tal como quedó registrada en Supabase.

Uso:
    python3 scripts/schema/exportar_migraciones.py registro.json supabase/migrations

registro.json sale de supabase_migrations.schema_migrations (ver .github/workflows/esquema.yml):
    [{"v": "20261207090904", "n": "productos_modelos_con_categoria", "s": ["sql 1", "sql 2"]}, ...]

Cada archivo se llama <versión>_<nombre>.sql, igual que en el registro, y contiene exactamente
el SQL que se aplicó. Al final lista los archivos de la carpeta que no están en el registro.
"""
import json
import sys
from pathlib import Path


def main(origen: str, destino: str) -> None:
    registro = json.loads(Path(origen).read_text(encoding="utf-8")) or []
    carpeta = Path(destino)
    carpeta.mkdir(parents=True, exist_ok=True)

    esperados = set()
    nuevos = cambiados = 0
    for m in registro:
        nombre = f"{m['v']}_{m['n']}.sql"
        esperados.add(nombre)
        sentencias = [s.strip().rstrip(";") for s in (m.get("s") or []) if s and s.strip()]
        contenido = ";\n\n".join(sentencias) + (";\n" if sentencias else "")
        archivo = carpeta / nombre
        if not archivo.exists():
            nuevos += 1
        elif archivo.read_text(encoding="utf-8") != contenido:
            cambiados += 1
        archivo.write_text(contenido, encoding="utf-8")

    sobrantes = sorted(p.name for p in carpeta.glob("*.sql") if p.name not in esperados)
    print(f"{len(registro)} migraciones en el registro · {nuevos} nuevas · {cambiados} actualizadas")
    if sobrantes:
        print(f"{len(sobrantes)} archivos que no están en el registro de Supabase:")
        for nombre in sobrantes:
            print("  ", nombre)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
