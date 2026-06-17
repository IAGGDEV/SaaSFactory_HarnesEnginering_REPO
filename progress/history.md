# Registro estructurado de ejecución y sesiones (append-only)

> Memoria a largo plazo del arnés. Cada entrada es **inmutable** y sigue el
> esquema estructurado:
>
> ```
> ## <timestamp-UTC ISO-8601> · run=<run_id> · level=<INFO|WARN|ERROR> · component=<comp>
> - summary: <una línea>
> - <campos clave: valor adicionales>
> ```
>
> Reglas del registro:
> - **NUNCA** edites entradas anteriores; solo se añade al final.
> - Los bloques `component=env_validator` los escribe el script de forma
>   automática en cada validación completa.
> - Los bloques de sesión (`component=implementer|leader|bootstrap`) los escribe
>   el agente al cerrar.
> - Niveles de severidad: `INFO` = nominal · `WARN` = degradado no bloqueante ·
>   `ERROR` = bloqueo que exige intervención.
> - `run_id` correlaciona la entrada con su log de stdout y, si lo hay, con su
>   reporte en `progress/diagnostics/<run_id>.md`.

---

## 2026-04-20T00:00:00Z · run=legacy-0000-bootstrap · level=INFO · component=bootstrap
- summary: Bootstrap del proyecto: estructura inicial del arnés.
- agent: humano (Martín)
- changes: system_protocol.md, env_validator.sh, feature_list.json, docs/
- verification: env_validator.sh en verde
- closure: entorno listo

## 2026-04-22T00:00:00Z · run=legacy-0001-storage_layer · level=INFO · component=implementer
- summary: Feature 1 (storage_layer) — load()/save() atómicos en JSON.
- agent: implementador #1
- plan: crear src/storage.py con load()/save() atómicos y sus tests
- changes: src/storage.py, tests/test_storage.py
- verification: env_validator.sh en verde, 3 tests
- closure: feature 1 marcada done

## 2026-04-23T00:00:00Z · run=legacy-0002-note_model · level=INFO · component=implementer
- summary: Feature 2 (note_model) — dataclass Note inmutable y serialización.
- agent: implementador #2
- plan: dataclass Note con Note.new(title, body) y serialización a dict
- changes: src/notes.py, tests/test_notes.py
- verification: env_validator.sh en verde
- closure: feature 2 marcada done

## 2026-04-25T00:00:00Z · run=legacy-0003-cli_add_list · level=INFO · component=implementer
- summary: Feature 3 (cli_add_list) — comandos add y list con argparse.
- agent: implementador #3, revisado por reviewer
- plan: src/cli.py con argparse y comandos add/list
- changes: src/cli.py, tests/test_cli.py
- verification: env_validator.sh en verde, 7 tests
- closure: feature 3 marcada done; siguiente: feature 4 (show/delete)

## 2026-04-27T00:00:00Z · run=legacy-0004-cli_show_delete · level=INFO · component=implementer
- summary: Feature 4 (cli_show_delete) — comandos show y delete por id.
- agent: Claude Opus 4.7
- plan: cmd_show y cmd_delete con manejo de NoteNotFound (stderr + exit 1)
- changes: src/cli.py (subcomandos show/delete + captura de NoteError en main), tests/test_cli.py (4 tests)
- verification: env_validator.sh en verde, 14 tests
- closure: feature 4 marcada done; siguiente: feature 5 (search)

## 2026-04-27T00:00:01Z · run=legacy-0005-cli_search · level=INFO · component=implementer
- summary: Feature 5 (cli_search) — búsqueda case-insensitive en título y body.
- agent: Claude Opus 4.6
- plan: cmd_search; sin coincidencias → NoteNotFound (stderr + exit 1)
- changes: src/cli.py (subcomando search), tests/test_cli.py (3 tests)
- verification: env_validator.sh en verde, 17 tests
- closure: feature 5 marcada done

## 2026-04-29T00:00:00Z · run=legacy-0006-cli_edit · level=INFO · component=leader
- summary: Feature 6 (cli_edit) — edición de título y/o cuerpo por id.
- agent: Claude Opus 4.7 (leader → implementer → reviewer)
- plan: cmd_edit con --title/--body opcionales; sin flags → NoteError; id inexistente → NoteNotFound
- changes: src/cli.py (subcomando edit + cmd_edit que reconstruye Note preservando id/created_at), tests/test_cli.py (5 tests)
- verification: env_validator.sh en verde, 22 tests; reviewer APPROVED (progress/review_cli_edit.md)
- closure: feature 6 marcada done

## 2026-06-17T00:00:00Z · run=migration-0001-enterprise-refactor · level=INFO · component=refactor
- summary: Refactor a estándar empresarial del arnés.
- changes: rename agents.md→system_protocol.md, init.sh→env_validator.sh; reescritura determinista de los prompts de leader/implementer/reviewer; logging estructurado (ts·run_id·severidad); generación de reportes de diagnóstico ante fallo; documentación de justificación arquitectónica.
- note: las entradas previas a esta línea son legado normalizado al esquema estructurado; se conservan sus hechos originales y se actualizó solo la nomenclatura de archivos renombrados.
