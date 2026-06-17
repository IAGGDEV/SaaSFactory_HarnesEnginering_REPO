# ejemplo-harness — Notes CLI

Proyecto de ejemplo que demuestra los principios de **Harness Engineering**
aplicados a un CLI minimalista de notas en Python.

> El código de la aplicación es deliberadamente simple. Lo importante de
> este repo no es **qué** hace, sino **cómo** está estructurado para que un
> agente de IA pueda trabajar sobre él de forma autónoma y verificable.

## Cómo está organizado el arnés

| Pilar | Manifestación en este repo |
|-------|----------------------------|
| **1. El repositorio ES el sistema** | `system_protocol.md`, `env_validator.sh`, `feature_list.json`, `progress/`, `docs/` |
| **2. Orquestación multi-agente**    | `.claude/agents/leader.md`, `implementer.md`, `reviewer.md` |
| **3. Supervisión y mejora**         | `CHECKPOINTS.md`, hooks en `.claude/settings.json`, `tests/`, logging estructurado en `progress/history.md` |

## Para empezar

```bash
./env_validator.sh
```

Si termina con exit code 0 ("Entorno apto"), abre `system_protocol.md` y sigue
desde ahí. Si falla, lee el reporte de diagnóstico que deja en
`progress/diagnostics/<run_id>.md`.

## Para usar la app (humanos)

```bash
python3 -m src.cli add "comprar pan" --body "y leche"
python3 -m src.cli list
```

## Probarlo tú mismo con Claude Code

Si te descargas el repo y abres Claude Code en la raíz, ya estás dentro del
arnés: `CLAUDE.md` fuerza al modelo a actuar como `leader` (orquesta, no
edita código).

Receta rápida:

1. `./env_validator.sh` — debe terminar con exit code 0.
2. Abre `feature_list.json` y deja al menos una feature con `status: "pending"`.
   Si todas están en `done`, añade una nueva al final del array o cambia el
   estado de una existente para reabrirla.
3. Lanza Claude Code en la raíz del repo: `claude`.
4. Pídele literalmente: **«implementa la siguiente feature pendiente»**.

Lo que verás en chat:

- El **leader** anuncia el plan, lanza un `implementer` y luego un `reviewer`.
- Por chat **no pasa código** — solo referencias del tipo
  `done -> progress/impl_<feature>.md`. Esa es la regla anti-teléfono-descompuesto.

Dónde queda la traza de cada subagente (esto es la "visualización" persistente):

| Archivo                          | Quién lo escribe | Qué contiene                                        |
|----------------------------------|------------------|-----------------------------------------------------|
| `progress/current.md`            | leader           | Plan vivo de la sesión                              |
| `progress/impl_<feature>.md`     | implementer      | Archivos tocados + output de los tests              |
| `progress/review_<feature>.md`   | reviewer         | Checklist contra `docs/` y `CHECKPOINTS.md`         |
| `feature_list.json`              | implementer      | `pending` → `in_progress` → `done`                  |
| `progress/history.md`            | leader + `env_validator.sh` | Registro estructurado append-only (timestamp · run_id · severidad) |
| `progress/diagnostics/<run_id>.md` | `env_validator.sh` | Autopsia detallada cuando una validación falla   |

Abre `progress/` en tu editor mientras Claude trabaja: cada informe aparece
en cuanto el subagente termina. Así puedes auditar paso a paso quién decidió
qué — el contenido no circula por chat, vive en disco y queda versionado.

## Estructura

```
.
├── system_protocol.md     # Protocolo de navegación para agentes (divulgación progresiva)
├── CHECKPOINTS.md         # Criterios de "estado final correcto"
├── feature_list.json      # Alcance: una feature a la vez
├── env_validator.sh       # Validación de entorno + verificación + diagnóstico
├── progress/
│   ├── current.md         # Sesión activa (estado vivo)
│   ├── history.md         # Registro estructurado append-only (ts · run_id · severidad)
│   └── diagnostics/       # Reportes de fallo por run_id (generados, gitignored)
├── docs/
│   ├── architecture.md    # Qué significa "buen trabajo"
│   ├── conventions.md     # Estilo, nombres, errores, documentación
│   └── verification.md    # Cómo demostrar que funciona
├── .claude/
│   ├── agents/            # Definiciones de líder, implementador, revisor
│   └── settings.json      # Hooks que automatizan la verificación
├── src/
│   ├── storage.py         # Persistencia atómica (JSON)
│   ├── notes.py           # Modelo de dominio
│   └── cli.py             # Interfaz argparse
└── tests/
    ├── test_storage.py
    ├── test_notes.py
    └── test_cli.py
```

## Aprendizajes que ilustra este proyecto

- **Divulgación progresiva** en `system_protocol.md`: el agente no recibe todas
  las reglas de golpe, recibe un mapa para buscarlas bajo demanda.
- **Una feature a la vez** validado por `env_validator.sh` (rechaza más de un
  `in_progress` en `feature_list.json`).
- **Estado en disco**, no en chat: `progress/current.md` y `history.md`
  sobreviven a reinicios y context windows reventadas.
- **Verificación ejecutable**: `env_validator.sh` corre los tests reales, no se
  fía de lo que diga el agente, y detecta el intérprete de Python disponible.
- **Observabilidad estructurada**: cada ejecución emite un log con timestamp,
  `run_id` y severidad; ante un fallo genera un reporte de diagnóstico
  autocontenido antes de abortar.
- **Patrón Líder-Trabajador-Revisor**: el líder no implementa, el
  implementador no se autoaprueba, el revisor no edita código.
- **Anti teléfono-descompuesto**: los subagentes escriben sus resultados
  en archivos y solo devuelven una referencia ligera.
