"""Capa de persistencia: la única frontera del sistema con el disco.

Justificación arquitectónica: aislar todo el I/O en este módulo mantiene a
`notes` (dominio) y `cli` (interfaz) puros y testeables sin tocar el sistema de
archivos. El contrato es deliberadamente estrecho —`load`/`save` sobre listas de
dicts JSON-serializables— para que las capas superiores no dependan de detalles
de almacenamiento.
"""
from __future__ import annotations

import json
import os
import tempfile

DEFAULT_NOTES_PATH = os.environ.get("NOTES_FILE", ".notes.json")


def load(path: str | None = None) -> list[dict]:
    """Lee las notas del disco.

    Un archivo inexistente NO es un error: representa el estado inicial legítimo
    (cero notas) y se modela como lista vacía. Esto evita que cada llamador
    tenga que distinguir "primera ejecución" de "fallo de lectura".
    """
    path = path or DEFAULT_NOTES_PATH
    if not os.path.exists(path):
        return []
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def save(notes: list[dict], path: str | None = None) -> None:
    """Persiste las notas con garantía de atomicidad (escritura todo-o-nada).

    Invariante protegido: `notes.json` nunca queda a medio escribir, ni siquiera
    ante un crash. Se escribe primero a un temporal y se promueve con
    `os.replace`, que es atómico a nivel de sistema operativo. El temporal se
    crea en el MISMO directorio que el destino porque `replace` solo es atómico
    dentro del mismo sistema de archivos. Si algo falla, se limpia el temporal
    para no dejar basura y se propaga la excepción (errores explícitos).
    """
    path = path or DEFAULT_NOTES_PATH
    directory = os.path.dirname(os.path.abspath(path))
    fd, tmp_path = tempfile.mkstemp(prefix=".notes_", suffix=".json", dir=directory)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(notes, f, ensure_ascii=False, indent=2)
        os.replace(tmp_path, path)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise
