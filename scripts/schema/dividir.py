#!/usr/bin/env python3
"""Divide un volcado de pg_dump (--schema-only) en archivos legibles por tema.

Uso:
    python3 scripts/schema/dividir.py volcado.sql supabase/schema

Resultado (solo lectura, para entender el sistema; NO se ejecuta para restaurar):
    supabase/schema/<tema>.sql   tablas, funciones, triggers, políticas y permisos de ese tema
    supabase/schema/INDICE.md    cada objeto y el archivo donde está

Los temas se definen en temas.py. Si un objeto no encaja en ningún tema, va a otros.sql
y aparece en la lista de "sin tema" para agregarlo a temas.py.
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from temas import TEMAS, tema_de  # noqa: E402

# Cada objeto de pg_dump empieza con este encabezado:
#   --
#   -- Name: <nombre>; Type: <TIPO>; Schema: public; Owner: ...
#   --
ENCABEZADO = re.compile(r"^--\n-- Name: (?P<name>.+?); Type: (?P<type>[A-Z ]+); Schema: (?P<schema>[^;]+);.*?\n--\n", re.M)

# Orden de lectura dentro de cada archivo
SECCIONES = [
    ("Tipos", {"TYPE", "DOMAIN"}),
    ("Tablas", {"TABLE", "SEQUENCE", "SEQUENCE OWNED BY", "DEFAULT", "VIEW", "MATERIALIZED VIEW", "RULE"}),
    ("Restricciones e índices", {"CONSTRAINT", "FK CONSTRAINT", "INDEX"}),
    ("Funciones", {"FUNCTION", "PROCEDURE", "AGGREGATE"}),
    ("Triggers", {"TRIGGER"}),
    ("Seguridad por fila (RLS)", {"ROW SECURITY", "POLICY"}),
    ("Permisos (GRANT/REVOKE)", {"ACL", "DEFAULT ACL"}),
    ("Comentarios", {"COMMENT"}),
]


def objeto_base(nombre: str, tipo: str, cuerpo: str) -> str:
    """Nombre de la tabla o función que decide el tema del bloque."""
    n = nombre.strip()
    if tipo in ("FUNCTION", "PROCEDURE", "AGGREGATE"):
        return n.split("(")[0]
    if tipo == "ACL":
        # "FUNCTION foo(uuid)" | "TABLE products" | "SEQUENCE x"
        partes = n.split(" ", 1)
        return partes[1].split("(")[0] if len(partes) > 1 else n
    if tipo == "COMMENT":
        partes = n.split(" ", 1)
        objeto = (partes[1] if len(partes) > 1 else n).split("(")[0]
        return objeto.split(".")[0] if partes[0] == "COLUMN" else objeto
    if tipo == "INDEX":
        m = re.search(r"\bON (?:ONLY )?(?:public\.)?\"?([a-z_0-9]+)\"?", cuerpo)
        return m.group(1) if m else n
    if tipo in ("CONSTRAINT", "FK CONSTRAINT", "TRIGGER", "POLICY", "DEFAULT", "RULE"):
        return n.split(" ", 1)[0]  # "<tabla> <nombre>"
    if tipo.startswith("SEQUENCE"):
        m = re.match(r"(.+?)_[a-z]+_seq$", n)
        return m.group(1) if m else n
    return n


def main(origen: str, destino: str) -> None:
    texto = Path(origen).read_text(encoding="utf-8")
    marcas = list(ENCABEZADO.finditer(texto))
    if not marcas:
        sys.exit("El archivo no parece un volcado de pg_dump")

    por_tema: dict[str, dict[str, list[str]]] = defaultdict(lambda: defaultdict(list))
    indice: dict[str, list[tuple[str, str]]] = defaultdict(list)
    sin_tema: set[str] = set()

    for i, m in enumerate(marcas):
        fin = marcas[i + 1].start() if i + 1 < len(marcas) else len(texto)
        tipo, nombre, esquema = m["type"].strip(), m["name"], m["schema"].strip()
        # Quitar el cierre del volcado y comandos de psql (\restrict, \unrestrict)
        lineas = [l for l in texto[m.end():fin].splitlines()
                  if not l.startswith("\\") and "PostgreSQL database dump complete" not in l]
        while lineas and lineas[-1].strip() in ("", "--"):
            lineas.pop()
        cuerpo = "\n".join(lineas).strip()
        if esquema not in ("public", "-") or not cuerpo:
            continue
        if tipo in ("SCHEMA", "EXTENSION"):
            por_tema["nucleo_base"]["Tipos"].append(f"-- {tipo}: {nombre}\n{cuerpo}\n")
            continue
        base = objeto_base(nombre, tipo, cuerpo)
        tema = "nucleo_base" if base == "public" or tipo == "DEFAULT ACL" else tema_de(base)
        if tema == "otros":
            sin_tema.add(base)
        seccion = next((s for s, tipos in SECCIONES if tipo in tipos), "Otros")
        por_tema[tema][seccion].append(f"-- {tipo}: {nombre}\n{cuerpo}\n")
        if tipo in ("TABLE", "VIEW", "FUNCTION", "TYPE", "MATERIALIZED VIEW"):
            indice[tema].append((tipo, nombre))

    salida = Path(destino)
    salida.mkdir(parents=True, exist_ok=True)
    for viejo in salida.glob("*.sql"):
        viejo.unlink()

    titulos = {clave: titulo for clave, titulo, _ in TEMAS}
    titulos["nucleo_base"] = "Núcleo: esquema y extensiones"
    titulos["otros"] = "Sin tema asignado (agregar en scripts/schema/temas.py)"
    for tema, secciones in sorted(por_tema.items()):
        partes = [
            f"-- {titulos.get(tema, tema)}\n"
            "-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:\n"
            "-- los cambios se hacen con una migración nueva en supabase/migrations/.\n"
        ]
        for nombre_seccion, _ in SECCIONES + [("Otros", set())]:
            bloques = secciones.get(nombre_seccion)
            if bloques:
                partes.append(f"\n-- {'=' * 70}\n-- {nombre_seccion}\n-- {'=' * 70}\n\n" + "\n".join(bloques))
        (salida / f"{tema}.sql").write_text("".join(partes), encoding="utf-8")

    lineas = [
        "# Índice del esquema",
        "",
        "Versión actual de la base de datos, separada por tema. Se genera sola; no se edita a mano.",
        "Cómo se hacen los cambios: ver `docs/CAMBIOS-BASE-DE-DATOS.md`.",
        "",
    ]
    for clave, titulo, _ in TEMAS + [("otros", titulos["otros"], [])]:
        objetos = indice.get(clave)
        if not objetos:
            continue
        lineas += [f"## {titulo} — `{clave}.sql`", ""]
        for tipo, nombre in sorted(objetos, key=lambda x: (x[0], x[1])):
            lineas.append(f"- {tipo.lower()} `{nombre}`")
        lineas.append("")
    (salida / "INDICE.md").write_text("\n".join(lineas), encoding="utf-8")

    total = sum(len(v) for v in indice.values())
    print(f"{total} objetos en {len(por_tema)} archivos")
    if sin_tema:
        print("Sin tema (agregar a temas.py):", " ".join(sorted(sin_tema)))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
