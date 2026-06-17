#!/usr/bin/env bash
# =============================================================================
# env_validator.sh — Puerta de entrada de verificación del arnés
# -----------------------------------------------------------------------------
# JUSTIFICACIÓN ARQUITECTÓNICA
#   En un sistema agéntico la confianza no se declara, se demuestra. Este script
#   es el ÚNICO punto de verdad sobre si el entorno está apto para trabajar. Lo
#   ejecutan tanto los humanos como los subagentes (vía hooks en
#   .claude/settings.json) al arrancar una sesión y antes de declarar cualquier
#   tarea como `done`. Si este script no termina en verde, ninguna decisión
#   aguas abajo es fiable.
#
# CONTRATO DE EJECUCIÓN
#   Modos:
#     (sin flags)      Validación completa: entorno → archivos → datos → tests.
#                      Registra un bloque de auditoría en progress/history.md.
#     --tests-only     Modo rápido para hooks PostToolUse: solo detecta el
#                      intérprete y corre la batería de tests. No escribe en
#                      el historial (evita ruido en cada edición).
#     --help           Muestra este contrato y termina.
#
#   Códigos de salida:
#     0   Entorno apto.
#     1   Validación fallida (ver el reporte de diagnóstico generado).
#     2   Error de uso (flag desconocida).
#
# OBSERVABILIDAD
#   - Log estructurado a stdout: <ts-UTC> | <run_id> | <LEVEL> | <comp> | <msg>.
#   - Bloque de auditoría append-only en progress/history.md (modo completo).
#   - Reporte de diagnóstico en progress/diagnostics/<run_id>.md ante fallo.
# =============================================================================

# `pipefail` es deliberado: sin él, un test roto en `python ... | tee` quedaría
# enmascarado por el código de salida 0 del último comando del pipe. La
# verificación no puede permitirse falsos verdes.
set -u
set -o pipefail

# Forzamos UTF-8 en todo subproceso Python. Sin esto, en Windows el encoding
# por defecto de stdout (cp1252) corrompe los acentos del log estructurado y
# rompe la promesa de un registro homogéneo y parseable.
export PYTHONUTF8=1
export PYTHONIOENCODING=utf-8

# --------------------------------------------------------------------------- #
# Constantes de presentación y de runtime.
# El run_id correlaciona todas las líneas de log de UNA ejecución; es la clave
# primaria que une stdout, el historial y el reporte de diagnóstico.
# --------------------------------------------------------------------------- #
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'; DIM='\033[0;90m'; NC='\033[0m'

START_TS="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
RUN_ID="run-$(date -u +%Y%m%dT%H%M%SZ)-$(printf '%04x' "$((RANDOM))")"
HISTORY_FILE="progress/history.md"
DIAG_DIR="progress/diagnostics"
DIAG_FILE="${DIAG_DIR}/${RUN_ID}.md"

MODE="full"          # full | tests-only
EXIT_CODE=0          # acumulador; cualquier fallo lo eleva a 1
PYTHON=""            # comando del intérprete detectado (puede llevar args)
PYTHON_VERSION=""    # versión legible del intérprete

# Buffers de auditoría. Acumulan eventos para volcarlos al historial y, ante
# fallo, al reporte de diagnóstico, sin reejecutar nada.
EVENT_LOG=""         # log estructurado completo de la ejecución
ERROR_LINES=""       # solo los eventos de severidad ERROR (para el diagnóstico)
PHASE_RESULTS=""     # resumen compacto fase=estado para el bloque de historial
TEST_OUTPUT=""       # salida cruda de la batería de tests (para el diagnóstico)

# --------------------------------------------------------------------------- #
# log_event — emisor estructurado único.
# Toda observabilidad pasa por aquí para garantizar un esquema homogéneo
# (un parser externo puede confiar en el formato). Separa la representación
# humana (stdout coloreado) de la máquina (línea estructurada en buffers).
#   $1 = LEVEL (INFO|WARN|ERROR)  $2 = mensaje
# --------------------------------------------------------------------------- #
log_event() {
  local level="$1" msg="$2"
  local ts line color
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  line="${ts} | ${RUN_ID} | ${level} | env_validator | ${msg}"

  case "$level" in
    INFO)  color="$GREEN" ;;
    WARN)  color="$YELLOW" ;;
    ERROR) color="$RED" ;;
    *)     color="$NC" ;;
  esac

  printf "${color}%-5s${NC} ${DIM}%s${NC} %s\n" "$level" "$RUN_ID" "$msg"
  EVENT_LOG="${EVENT_LOG}${line}"$'\n'
  if [ "$level" = "ERROR" ]; then
    ERROR_LINES="${ERROR_LINES}${line}"$'\n'
    EXIT_CODE=1
  fi
}

# --------------------------------------------------------------------------- #
# detect_python — descubrimiento defensivo del intérprete.
# JUSTIFICACIÓN: hardcodear `python3` es frágil. En Windows los alias de la
# Microsoft Store (`python`, `python3`) son stubs que NO ejecutan código pero
# están en el PATH; en otros entornos el binario válido es `py` o `python`.
# La única prueba fiable es ejecutar código real y exigir una respuesta
# concreta: por eso probamos `version_info >= (3,9)` y validamos la salida
# exacta, descartando stubs que devuelven vacío o escriben a stderr.
# --------------------------------------------------------------------------- #
detect_python() {
  local candidate probe
  for candidate in "python3" "python" "py -3" "py"; do
    # Word-splitting intencional: "py -3" debe expandirse a dos tokens.
    probe="$($candidate -c 'import sys; print(1 if sys.version_info >= (3, 9) else 0)' 2>/dev/null)"
    if [ "$probe" = "1" ]; then
      PYTHON="$candidate"
      PYTHON_VERSION="$($candidate -c 'import platform; print(platform.python_version())' 2>/dev/null)"
      log_event INFO "Intérprete detectado: '${candidate}' -> Python ${PYTHON_VERSION}"
      PHASE_RESULTS="${PHASE_RESULTS} entorno=OK"
      return 0
    fi
  done
  log_event ERROR "No se encontró un Python >= 3.9 ejecutable (probados: python3, python, py -3, py)"
  PHASE_RESULTS="${PHASE_RESULTS} entorno=FAIL"
  return 1
}

# --------------------------------------------------------------------------- #
# check_base_files — invariante estructural del arnés.
# El arnés ES el sistema: si faltan sus piezas base, los agentes pierden el
# mapa y el estándar de calidad. Validamos presencia antes de tocar lógica.
# --------------------------------------------------------------------------- #
check_base_files() {
  local missing=0 f
  local base_files=(
    "system_protocol.md" "feature_list.json" "progress/current.md"
    "docs/architecture.md" "docs/conventions.md" "docs/verification.md"
    "CHECKPOINTS.md"
  )
  for f in "${base_files[@]}"; do
    if [ ! -f "$f" ]; then
      log_event ERROR "Falta archivo base del arnés: ${f}"
      missing=1
    fi
  done
  if [ "$missing" -eq 0 ]; then
    log_event INFO "Archivos base del arnés presentes (${#base_files[@]}/${#base_files[@]})"
    PHASE_RESULTS="${PHASE_RESULTS} archivos=OK"
  else
    PHASE_RESULTS="${PHASE_RESULTS} archivos=FAIL"
  fi
}

# --------------------------------------------------------------------------- #
# check_feature_list — invariante de alcance ("una feature a la vez").
# Delegamos la validación semántica del JSON a Python (parseo robusto) porque
# bash no debe interpretar estructuras de datos. La regla de negocio crítica
# —como mucho un `in_progress`— se hace cumplir aquí, no en la buena voluntad
# del agente.
# --------------------------------------------------------------------------- #
check_feature_list() {
  local result rc msg
  result="$($PYTHON - <<'PY' 2>&1
import json, sys
try:
    data = json.load(open("feature_list.json", encoding="utf-8"))
    valid = {"pending", "in_progress", "done", "blocked"}
    features = data["features"]
    in_progress = [f for f in features if f["status"] == "in_progress"]
    if len(in_progress) > 1:
        print(f"ERROR|Hay {len(in_progress)} features en in_progress (máximo 1)")
        sys.exit(1)
    for f in features:
        if f["status"] not in valid:
            print(f"ERROR|Estado inválido en feature {f['id']}: {f['status']}")
            sys.exit(1)
    print(f"OK|feature_list.json válido ({len(features)} features)")
except Exception as exc:
    print(f"ERROR|feature_list.json inválido o ilegible: {exc}")
    sys.exit(1)
PY
)"
  rc=$?
  msg="${result#*|}"
  if [ $rc -eq 0 ]; then
    log_event INFO "$msg"
    PHASE_RESULTS="${PHASE_RESULTS} feature_list=OK"
  else
    log_event ERROR "$msg"
    PHASE_RESULTS="${PHASE_RESULTS} feature_list=FAIL"
  fi
}

# --------------------------------------------------------------------------- #
# run_tests — verificación ejecutable.
# La salida se captura íntegra para dos consumidores: el log de éxito (resumen)
# y el reporte de diagnóstico (traza completa) en caso de fallo. Capturar una
# sola vez evita reejecuciones no deterministas.
# --------------------------------------------------------------------------- #
run_tests() {
  local rc ran
  if [ ! -d "tests" ]; then
    log_event WARN "Carpeta tests/ inexistente; no hay verificación ejecutable"
    PHASE_RESULTS="${PHASE_RESULTS} tests=SKIP"
    return 0
  fi

  TEST_OUTPUT="$($PYTHON -m unittest discover -s tests -v 2>&1)"
  rc=$?
  ran="$(printf '%s\n' "$TEST_OUTPUT" | grep -Eo 'Ran [0-9]+ tests' | tail -1)"

  if [ $rc -eq 0 ]; then
    log_event INFO "Batería de tests en verde (${ran:-conteo desconocido})"
    PHASE_RESULTS="${PHASE_RESULTS} tests=OK"
  else
    log_event ERROR "Batería de tests en ROJO (${ran:-ejecución abortada}); ver reporte de diagnóstico"
    PHASE_RESULTS="${PHASE_RESULTS} tests=FAIL"
  fi
}

# --------------------------------------------------------------------------- #
# write_diagnostic_report — autopsia ante fallo (Manejo de Errores).
# JUSTIFICACIÓN: un código de salida 1 no es accionable. Cuando algo se rompe,
# el agente (o el humano) necesita un dossier autocontenido —estado del entorno,
# fase que falló, traza cruda de los tests y remediación sugerida— ANTES de que
# el proceso muera. Esto convierte un fallo opaco en un incidente investigable.
# --------------------------------------------------------------------------- #
write_diagnostic_report() {
  mkdir -p "$DIAG_DIR"
  local end_ts; end_ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  {
    echo "# Reporte de diagnóstico — ${RUN_ID}"
    echo
    echo "> Generado automáticamente por env_validator.sh ante una validación fallida."
    echo "> Severidad del incidente: **ERROR**."
    echo
    echo "## Metadatos de ejecución"
    echo
    echo "| Campo            | Valor |"
    echo "|------------------|-------|"
    echo "| run_id           | \`${RUN_ID}\` |"
    echo "| inicio (UTC)     | ${START_TS} |"
    echo "| fin (UTC)        | ${end_ts} |"
    echo "| código de salida | ${EXIT_CODE} |"
    echo "| modo             | ${MODE} |"
    echo "| fases            | ${PHASE_RESULTS# } |"
    echo
    echo "## Snapshot del entorno"
    echo
    echo "- Intérprete: \`${PYTHON:-no detectado}\` (Python ${PYTHON_VERSION:-?})"
    echo "- SO / kernel: \`$(uname -srm 2>/dev/null || echo desconocido)\`"
    echo "- Directorio de trabajo: \`$(pwd)\`"
    echo
    echo "## Eventos de severidad ERROR"
    echo
    echo '```log'
    printf '%s\n' "${ERROR_LINES:-(sin eventos ERROR registrados)}"
    echo '```'
    echo
    echo "## Traza completa de la batería de tests"
    echo
    echo '```text'
    printf '%s\n' "${TEST_OUTPUT:-(los tests no llegaron a ejecutarse)}"
    echo '```'
    echo
    echo "## Log estructurado de la ejecución"
    echo
    echo '```log'
    printf '%s\n' "$EVENT_LOG"
    echo '```'
    echo
    echo "## Remediación sugerida"
    echo
    echo "1. Localiza el primer evento ERROR de arriba: es la causa raíz; los"
    echo "   posteriores suelen ser efectos en cascada."
    echo "2. Si el fallo es de tests, reproduce en local con:"
    echo "   \`${PYTHON:-python3} -m unittest discover -s tests -v\`."
    echo "3. NO marques ninguna feature como \`done\` mientras este reporte exista"
    echo "   sin resolver. Registra el bloqueo en \`progress/current.md\`."
  } > "$DIAG_FILE"

  log_event ERROR "Reporte de diagnóstico escrito en ${DIAG_FILE}"
}

# --------------------------------------------------------------------------- #
# append_history — bloque de auditoría append-only en el historial estructurado.
# Cada ejecución completa deja una entrada inmutable, correlacionable por run_id,
# con marca de tiempo y severidad. Es la memoria a largo plazo del arnés:
# sobrevive a reinicios y a ventanas de contexto reventadas.
# --------------------------------------------------------------------------- #
append_history() {
  local level summary
  if [ "$EXIT_CODE" -eq 0 ]; then
    level="INFO";  summary="Validación de entorno superada; el repositorio está apto para trabajar."
  else
    level="ERROR"; summary="Validación de entorno FALLIDA; trabajo bloqueado hasta resolver el incidente."
  fi
  {
    echo
    echo "## ${START_TS} · run=${RUN_ID} · level=${level} · component=env_validator"
    echo "- summary: ${summary}"
    echo "- interpreter: ${PYTHON:-no detectado} (Python ${PYTHON_VERSION:-?})"
    echo "- phases:${PHASE_RESULTS}"
    echo "- exit_code: ${EXIT_CODE}"
    if [ "$EXIT_CODE" -ne 0 ]; then
      echo "- diagnostic: ${DIAG_FILE}"
    fi
  } >> "$HISTORY_FILE"
}

# --------------------------------------------------------------------------- #
# parse_args — contrato de invocación explícito.
# --------------------------------------------------------------------------- #
parse_args() {
  case "${1:-}" in
    "")            MODE="full" ;;
    --tests-only)  MODE="tests-only" ;;
    --help|-h)
      # Imprime el bloque de documentación de cabecera (omite el shebang y
      # corta en la primera línea no comentada).
      awk 'NR==1 && /^#!/ {next} /^#/ {sub(/^# ?/, ""); print; next} {exit}' "$0"
      exit 0 ;;
    *)
      printf "${RED}[uso]${NC} flag desconocida: %s (usa --help)\n" "$1" >&2
      exit 2 ;;
  esac
}

# --------------------------------------------------------------------------- #
# main — orquestación de fases con cortocircuito ante prerequisitos rotos.
# El intérprete es prerequisito de las fases que lo usan: si no hay Python,
# no tiene sentido intentar validar el JSON ni los tests, así que abortamos
# pronto con un diagnóstico claro en lugar de encadenar fallos confusos.
# --------------------------------------------------------------------------- #
main() {
  parse_args "$@"
  log_event INFO "Inicio de validación (modo=${MODE})"

  if ! detect_python; then
    write_diagnostic_report
    [ "$MODE" = "full" ] && append_history
    log_event ERROR "Entorno NO apto. Abortando."
    exit 1
  fi

  if [ "$MODE" = "tests-only" ]; then
    run_tests
    [ "$EXIT_CODE" -ne 0 ] && write_diagnostic_report
    exit $EXIT_CODE
  fi

  check_base_files
  check_feature_list
  run_tests

  if [ "$EXIT_CODE" -eq 0 ]; then
    log_event INFO "Entorno apto. Puedes empezar a trabajar."
  else
    write_diagnostic_report
    log_event ERROR "Entorno NO apto. Resuelve el incidente antes de avanzar."
  fi

  append_history
  exit $EXIT_CODE
}

main "$@"
