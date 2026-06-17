# system_protocol.md — Protocolo de navegación para agentes de IA

> Punto de entrada para cualquier agente que trabaje en este repositorio.
> NO es una biblia de reglas: es un **mapa** de divulgación progresiva. Lee
> solo lo que necesites, cuando lo necesites.

---

## 1. Antes de empezar (obligatorio)

1. Ejecuta `./env_validator.sh` y verifica que termina con exit code 0. Si
   falla, **detente**: lee el reporte de diagnóstico en
   `progress/diagnostics/<run_id>.md` y resuelve el entorno antes de tocar código.
2. Lee `progress/current.md` para entender el estado de la última sesión.
3. Lee `feature_list.json` y elige **una** tarea con estado `pending`. Nunca
   más de una a la vez.

## 2. Mapa del repositorio

| Archivo / carpeta            | Qué contiene                                              | Cuándo leerlo |
|------------------------------|-----------------------------------------------------------|---------------|
| `feature_list.json`          | Lista de tareas con estado (pending / in_progress / done) | Siempre, al empezar |
| `progress/current.md`        | Estado de la sesión actual                                | Siempre, al empezar |
| `progress/history.md`        | Registro estructurado append-only (timestamp · run_id · severidad) | Si necesitas contexto histórico o auditoría |
| `progress/diagnostics/`      | Reportes de fallo generados por `env_validator.sh`        | Cuando una validación falla |
| `docs/architecture.md`       | Qué significa "hacer un buen trabajo" en este proyecto    | Antes de implementar |
| `docs/conventions.md`        | Reglas de estilo, nombres, estructura y documentación     | Antes de escribir código |
| `docs/verification.md`       | Cómo verificar que tu trabajo funciona                    | Antes de declarar una tarea como `done` |
| `CHECKPOINTS.md`             | Criterios objetivos de "estado final correcto"            | Para auto-evaluarte |
| `env_validator.sh`           | Validación de entorno y verificación ejecutable           | Al empezar y antes de cerrar |
| `.claude/agents/`            | Definiciones de subagentes (líder, implementador, revisor) | Si orquestas trabajo |
| `src/`                       | Código de la aplicación                                   | Para implementar |
| `tests/`                     | Tests automáticos                                         | Para verificar |

## 3. Reglas duras (no negociables)

- **Una sola feature a la vez.** No mezcles cambios de varias tareas en la misma sesión.
- **No declares una tarea `done` sin pruebas verdes.** Ejecuta `./env_validator.sh`
  y asegúrate de que la batería de tests pasa al 100% (exit code 0).
- **Documenta lo que haces** en `progress/current.md` mientras trabajas, no al final.
- **Deja el repositorio limpio** antes de cerrar la sesión (ver §5).
- **Si no sabes algo, búscalo en `docs/`** antes de inventarlo. No asumas APIs,
  rutas ni resultados: verifícalos leyendo el archivo.

## 4. Cómo elegir una tarea

```
1. Abre feature_list.json
2. Filtra por status == "pending"
3. Coge la de menor "id"
4. Cambia su status a "in_progress" y guarda
5. Anota en progress/current.md: feature, hora de inicio, plan breve
```

## 5. Cierre de sesión (lifecycle)

Antes de terminar:

1. Ejecuta `./env_validator.sh` — exit code 0.
2. Si la tarea está acabada: marca `status: "done"` en `feature_list.json`.
3. Registra el cierre de sesión en `progress/history.md` siguiendo el esquema
   estructurado (timestamp UTC · run_id · severidad · componente).
4. Vacía `progress/current.md` dejando solo la plantilla.
5. No dejes archivos temporales, ni `print()` de debug, ni TODOs sin contexto.

## 6. Si te bloqueas

- Relee la sección relevante de `docs/`.
- Si la herramienta no hace lo que esperas, **no inventes un workaround**:
  documenta el bloqueo en `progress/current.md` y para la sesión.
