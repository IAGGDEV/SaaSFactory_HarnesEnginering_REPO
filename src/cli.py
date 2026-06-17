"""Capa de interfaz: traduce argv en operaciones de dominio y de vuelta.

Justificación arquitectónica: este módulo es el único que conoce `argparse` y
`stdout`/`stderr`. No contiene lógica de negocio (vive en `notes`) ni de I/O de
almacenamiento (vive en `storage`); se limita a orquestar. Cada handler `cmd_*`
sigue el mismo patrón —cargar, transformar en memoria, guardar— para que el
repositorio se parezca a sí mismo y el modelo predictivo (humano o IA) no tenga
que aprender excepciones. Los errores no se manejan aquí caso por caso: se
lanzan como excepciones de dominio y `main` las embudará en un único punto.
"""
from __future__ import annotations

import argparse
import sys

from src import storage
from src.notes import Note, NoteError, NoteNotFound


def cmd_add(args: argparse.Namespace) -> int:
    """Crea y persiste una nota; emite su id a stdout.

    La asignación del id se delega a `Note.new` (regla de dominio), no al CLI.
    El id impreso es el resultado contractual que un script aguas arriba puede
    capturar para encadenar operaciones.
    """
    notes = storage.load()
    note = Note.new(args.title, args.body, notes)
    notes.append(note.to_dict())
    storage.save(notes)
    print(f"id={note.id}")
    return 0


def cmd_list(args: argparse.Namespace) -> int:
    """Lista todas las notas en formato tabular separado por tabuladores.

    El TSV (`id\\tcreated_at\\ttitle`) se elige por ser amigable a `cut`/`awk`.
    Una lista vacía imprime nada y sale con 0: la ausencia de notas es un estado
    válido, no un error.
    """
    notes = storage.load()
    for n in notes:
        print(f"{n['id']}\t{n['created_at']}\t{n['title']}")
    return 0


def cmd_show(args: argparse.Namespace) -> int:
    """Muestra una nota por id.

    Ante un id inexistente lanza `NoteNotFound` en vez de devolver `None` o
    imprimir vacío: el fallo es explícito y `main` lo convierte en exit code 1,
    de modo que el llamador puede distinguir "no existe" de "existe pero vacía".
    """
    notes = storage.load()
    for n in notes:
        if n["id"] == args.id:
            print(n["title"])
            print(n["created_at"])
            print(n["body"])
            return 0
    raise NoteNotFound(f"no existe la nota con id={args.id}")


def cmd_delete(args: argparse.Namespace) -> int:
    """Elimina una nota por id reconstruyendo la lista por filtrado.

    No muta la lista in situ (coherente con la inmutabilidad del dominio). La
    comparación de longitudes detecta el caso "id inexistente" sin un segundo
    recorrido, y lo eleva a `NoteNotFound` para no borrar silenciosamente nada.
    """
    notes = storage.load()
    remaining = [n for n in notes if n["id"] != args.id]
    if len(remaining) == len(notes):
        raise NoteNotFound(f"no existe la nota con id={args.id}")
    storage.save(remaining)
    print(f"borrada id={args.id}")
    return 0


def cmd_search(args: argparse.Namespace) -> int:
    """Busca por substring (case-insensitive) en título y cuerpo.

    La normalización a minúsculas en ambos lados hace la búsqueda insensible a
    mayúsculas sin alterar los datos. "Sin coincidencias" se modela como
    `NoteNotFound` (exit 1) a propósito: permite a un script ramificar por
    código de salida en lugar de parsear stdout.
    """
    notes = storage.load()
    query = args.query.lower()
    matches = [n for n in notes if query in n["title"].lower() or query in n["body"].lower()]
    if not matches:
        raise NoteNotFound(f"no hay notas que contengan \"{args.query}\"")
    for n in matches:
        print(f"{n['id']}\t{n['created_at']}\t{n['title']}")
    return 0


def cmd_edit(args: argparse.Namespace) -> int:
    """Edita título y/o cuerpo de una nota preservando su identidad.

    Tres decisiones de diseño no obvias: (1) el valor centinela `None` distingue
    "flag omitido" de "fijar a cadena vacía", que es un valor legítimo para
    `--body`; (2) si no se pasa ningún flag se lanza `NoteError` temprano para no
    reescribir la nota sin cambios; (3) "editar" no muta: se construye una `Note`
    nueva preservando `id` y `created_at`, respetando la inmutabilidad del modelo.
    """
    if args.title is None and args.body is None:
        raise NoteError("debes pasar --title y/o --body")
    notes = storage.load()
    for i, n in enumerate(notes):
        if n["id"] == args.id:
            updated = Note(
                id=n["id"],
                title=args.title if args.title is not None else n["title"],
                body=args.body if args.body is not None else n["body"],
                created_at=n["created_at"],
            )
            notes[i] = updated.to_dict()
            storage.save(notes)
            print(f"editada id={args.id}")
            return 0
    raise NoteNotFound(f"no existe la nota con id={args.id}")


def build_parser() -> argparse.ArgumentParser:
    """Define el árbol de subcomandos y los cablea a sus handlers.

    Cada subcomando registra su handler vía `set_defaults(func=...)`. Esto
    convierte a `main` en un despachador genérico y delgado: añadir un comando
    no toca `main`, solo este constructor (principio open/closed).
    """
    parser = argparse.ArgumentParser(prog="notes", description="CLI minimalista de notas.")
    sub = parser.add_subparsers(dest="command", required=True)

    p_add = sub.add_parser("add", help="Añadir una nota.")
    p_add.add_argument("title")
    p_add.add_argument("--body", default="")
    p_add.set_defaults(func=cmd_add)

    p_list = sub.add_parser("list", help="Listar todas las notas.")
    p_list.set_defaults(func=cmd_list)

    p_show = sub.add_parser("show", help="Mostrar una nota por id.")
    p_show.add_argument("id", type=int)
    p_show.set_defaults(func=cmd_show)

    p_delete = sub.add_parser("delete", help="Borrar una nota por id.")
    p_delete.add_argument("id", type=int)
    p_delete.set_defaults(func=cmd_delete)

    p_search = sub.add_parser("search", help="Buscar notas por palabra.")
    p_search.add_argument("query")
    p_search.set_defaults(func=cmd_search)

    p_edit = sub.add_parser("edit", help="Editar una nota por id.")
    p_edit.add_argument("id", type=int)
    p_edit.add_argument("--title", default=None)
    p_edit.add_argument("--body", default=None)
    p_edit.set_defaults(func=cmd_edit)

    return parser


def main(argv: list[str] | None = None) -> int:
    """Punto de entrada: despacha al handler y embuda los errores de dominio.

    Único lugar donde se capturan `NoteError` (y sus subclases): se imprime el
    mensaje a `stderr` y se devuelve exit code 1. Centralizar aquí el manejo
    garantiza que el usuario jamás vea un stack trace y que todo fallo de dominio
    tenga un contrato de salida uniforme, sin repetir try/except en cada handler.
    """
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except NoteError as exc:
        print(str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
