#!/usr/bin/env bash
# Corre el ETL completo (etl/main.kjb) sin abrir Spoon.
# Uso:  PDI_HOME=/ruta/a/data-integration ./scripts/run_etl.sh
# La salida queda en logs/etl_AAAAMMDD_HHMMSS.log (logs/ no se versiona).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
: "${PDI_HOME:?Definí PDI_HOME con la carpeta data-integration de PDI}"

# PDI necesita Java 17 en Mac (con una versión más nueva no arranca)
if [ -z "${PENTAHO_JAVA_HOME:-}" ] && [ -x /usr/libexec/java_home ]; then
  PENTAHO_JAVA_HOME="$(/usr/libexec/java_home -v 17 2>/dev/null || true)"
  export PENTAHO_JAVA_HOME
fi

mkdir -p "$REPO/logs"
LOG="$REPO/logs/etl_$(date +%Y%m%d_%H%M%S).log"

echo "Corriendo $REPO/etl/main.kjb — log en $LOG"
"$PDI_HOME/kitchen.sh" -file="$REPO/etl/main.kjb" -level=Basic 2>&1 | tee "$LOG"
exit "${PIPESTATUS[0]}"
