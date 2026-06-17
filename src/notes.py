"""Modelo de dominio: la Nota y su jerarquía de errores.

Justificación arquitectónica: el dominio no conoce ni el disco ni el CLI. No
importa `storage` ni `argparse`; recibe los datos que necesita por parámetro
(p. ej. `existing` en `new`). Esta dirección de dependencia —interfaz y
persistencia dependen del dominio, nunca al revés— es lo que permite testear la
lógica de negocio de forma aislada y determinista.
"""
from __future__ import annotations

from dataclasses import asdict, dataclass
from datetime import datetime, timezone


class NoteError(Exception):
    """Raíz de los errores del dominio.

    Existe para que las capas superiores capturen *una* familia de excepciones
    (`except NoteError`) en lugar de enumerar tipos concretos: el CLI traduce
    cualquier `NoteError` a mensaje en stderr + exit code 1 en un solo punto.
    """


class NoteNotFound(NoteError):
    """La operación referencia una nota que no existe.

    Es subclase de `NoteError` a propósito: hereda el manejo genérico del CLI,
    pero permite distinguir el caso "id inexistente" si en el futuro se necesita
    un tratamiento específico.
    """


@dataclass(frozen=True)
class Note:
    """Nota inmutable (`frozen=True`).

    Justificación: la inmutabilidad elimina toda una clase de bugs de aliasing
    (mutaciones inadvertidas de una nota compartida). "Editar" no muta: se
    construye una instancia nueva preservando `id` y `created_at`. La identidad
    de la nota vive en `id`, no en su posición ni en su contenido.
    """

    id: int
    title: str
    body: str
    created_at: str

    @staticmethod
    def new(title: str, body: str, existing: list[dict]) -> "Note":
        """Crea una nota con identidad y sello temporal canónicos.

        El `id` se deriva del máximo existente + 1 en lugar de delegarse a la
        capa de almacenamiento: así la asignación de identidad es una regla del
        dominio, observable y testeable sin disco. `created_at` se fija en UTC e
        ISO-8601 (`timespec="seconds"`) para garantizar un orden temporal
        comparable lexicográficamente entre máquinas y husos horarios.
        """
        next_id = max((n["id"] for n in existing), default=0) + 1
        return Note(
            id=next_id,
            title=title,
            body=body,
            created_at=datetime.now(timezone.utc).isoformat(timespec="seconds"),
        )

    def to_dict(self) -> dict:
        """Proyecta la nota al dict JSON-serializable que consume `storage`.

        Mantiene la frontera dominio↔persistencia explícita: el almacenamiento
        recibe datos planos, nunca instancias del dominio.
        """
        return asdict(self)
