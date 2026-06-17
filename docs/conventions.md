# Convenciones de código

> Homogeneidad extrema. La IA predice mejor cuando el repositorio se parece
> a sí mismo en todas partes.

## Estilo Python

- **Versión:** Python 3.9+ (sintaxis `list[str]` permitida).
- **Formato:** PEP 8. Líneas máximo 100 caracteres.
- **Imports:** stdlib primero, luego locales. Una línea por módulo.
- **Strings:** comillas dobles `"..."` siempre. Comillas simples solo
  para escapar comillas dobles dentro.
- **f-strings** para interpolación. Nada de `.format()` ni `%`.

## Nombres

| Tipo                    | Convención        | Ejemplo               |
|-------------------------|-------------------|-----------------------|
| Módulos                 | `snake_case`      | `notes.py`            |
| Clases                  | `PascalCase`      | `Note`                |
| Funciones / variables   | `snake_case`      | `load_notes`          |
| Constantes              | `UPPER_SNAKE`     | `DEFAULT_NOTES_PATH`  |
| Privadas                | prefijo `_`       | `_atomic_write`       |

## Estructura de archivo

Cada archivo en `src/` empieza con:

```python
"""Una línea describiendo el propósito del módulo."""
from __future__ import annotations

# imports stdlib
import json
import os

# imports locales
from src.notes import Note
```

## Tests

- Un archivo de test por módulo: `tests/test_<módulo>.py`.
- Una clase `Test<Cosa>(unittest.TestCase)` por unidad lógica.
- Cada test usa un `tempfile.TemporaryDirectory()` y limpia tras de sí.
- Nombres de test descriptivos: `test_load_returns_empty_when_file_missing`.

## Manejo de errores

Excepciones del dominio en `src/notes.py`:

```python
class NoteError(Exception):
    """Base para errores del dominio."""

class NoteNotFound(NoteError):
    """Se lanza cuando se busca una nota inexistente."""
```

El CLI captura excepciones del dominio, imprime mensaje a `stderr` y sale
con código 1. Nunca propaga stack traces al usuario.

## Documentación y comentarios

Estándar empresarial: la documentación es un **artefacto de primera clase** que
el revisor evalúa, no un adorno. Se rige por la regla *qué vs. por qué*.

- **Docstrings de módulo y de función público (obligatorio).** No describen el
  *qué* obvio ("suma dos números"), sino la **justificación arquitectónica**: la
  responsabilidad de la capa, el invariante que protege la función y la decisión
  de diseño no evidente. Una línea de propósito + el *por qué* cuando aporta.
- **Comentarios inline (excepcionales).** Solo para un *por qué* no obvio que no
  cabe en un docstring: un workaround documentado, una elección de orden sutil,
  una trampa del runtime. Nunca para narrar línea a línea lo que el código ya
  dice.
- **Prohibido:** comentarios decorativos, banners ASCII dentro de funciones,
  `# TODO`/`# FIXME` sin contexto ni dueño, y comentario que repita el nombre
  del símbolo. Los nombres siguen haciendo el grueso del trabajo.

> Criterio del revisor: un docstring que solo parafrasea la firma se rechaza
> igual que un comentario decorativo. Si no explica una razón, sobra.
