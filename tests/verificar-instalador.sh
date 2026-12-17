#!/usr/bin/env bash
# Verificación estática del instalador multi-gestor.
# Uso: ./tests/verificar-instalador.sh
set -euo pipefail

cd "$(dirname "$0")/.."

echo "== Sintaxis =="
bash -n install.sh lib/comun.sh lib/gestores.sh

if command -v shellcheck >/dev/null 2>&1; then
  echo "== ShellCheck =="
  shellcheck -x install.sh lib/comun.sh lib/gestores.sh
fi

echo "== Catálogo =="
# shellcheck source=lib/comun.sh
source lib/comun.sh
# shellcheck source=lib/gestores.sh
source lib/gestores.sh
[[ "${GESTORES[*]}" == "portainer dockge dockme dockhand arcane" ]]
! grep -qi komodo install.sh lib/comun.sh lib/gestores.sh

echo "== Generación de compose (en un directorio temporal) =="
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
_escribir_compose() { printf '%s\n' "$2" >"$tmp/$1.yaml"; }
_clave_arcane() { printf 'ARCANE_ENCRYPTION_KEY=prueba\n' >"$tmp/arcane.env"; }
mkdir() {
  if [[ $1 == -p && $2 == /opt/* ]]; then
    return 0
  fi
  command mkdir "$@"
}
for generador in _compose_portainer _compose_dockge _compose_dockme _compose_dockhand _compose_arcane; do
  "$generador"
done
unset -f mkdir

for g in "${GESTORES[@]}"; do
  [[ -s "$tmp/$g.yaml" ]] || {
    echo "Falta el compose de $g" >&2
    exit 1
  }
done

if python3 -c 'import yaml' >/dev/null 2>&1; then
  python3 - "$tmp" <<'PY'
import pathlib
import sys

import yaml

for archivo in sorted(pathlib.Path(sys.argv[1]).glob("*.yaml")):
    datos = yaml.safe_load(archivo.read_text())
    assert isinstance(datos, dict) and datos.get("services"), archivo
    print(f"{archivo.name}: YAML válido, servicios={list(datos['services'])}")
PY
else
  echo "python3 con PyYAML no disponible: solo verifico el contenido"
  for g in "${GESTORES[@]}"; do
    grep -q '^services:' "$tmp/$g.yaml"
    grep -q 'image:' "$tmp/$g.yaml"
  done
fi

echo "== dtop y menú =="
grep -q 'dtop-installer.sh | sh' install.sh
! grep -qE 'docker run[^#]*dtop' install.sh
grep -q 'menu_principal' install.sh

echo "== Texto de usuario en español =="
! grep -nE '\b(Install|Please|Select|Continue|Exit|Warning|Cancel)\b' \
  install.sh lib/comun.sh lib/gestores.sh

echo "== Timeout del daemon Docker (daemon colgado) =="
# PATH controlado: /usr/bin:/bin tiene timeout/date/grep/sleep pero no el
# docker-compose de /usr/local/bin, para que el fallback no lo encuentre.
PATH_DOCKER="/usr/bin:/bin"

bin_caido="$tmp/bin_caido"
mkdir -p "$bin_caido"
cat >"$bin_caido/docker" <<'STUB'
#!/usr/bin/env bash
# Simula un daemon que se cuelga: duerme 5s sin responder.
exec sleep 5
STUB
chmod +x "$bin_caido/docker"

# Un chequeo debe fallar (estado != 0) y hacerlo en menos de 3 segundos.
assert_falla_rapido() {
  local nombre=$1 inicio fin
  shift
  inicio=$(date +%s)
  if "$@"; then
    echo "Fallo: $nombre debería fallar con el daemon colgado" >&2
    return 1
  fi
  fin=$(date +%s)
  if (( fin - inicio >= 3 )); then
    echo "Fallo: $nombre tardó $((fin - inicio))s (esperado <3s)" >&2
    return 1
  fi
  echo "$nombre: falló en $((fin - inicio))s (OK)"
}

(
  export PATH="$bin_caido:$PATH_DOCKER"
  export DOCKER_TIMEOUT=1
  assert_falla_rapido "docker_activo" docker_activo
  assert_falla_rapido "cargar_compose" cargar_compose
  assert_falla_rapido "gestor_activo" gestor_activo portainer
)

echo "== Docker que responde: sin regresión =="
bin_resp="$tmp/bin_resp"
mkdir -p "$bin_resp"
cat >"$bin_resp/docker" <<'STUB'
#!/usr/bin/env bash
if [[ ${1:-} == ps ]]; then printf 'portainer\n'; fi
exit 0
STUB
chmod +x "$bin_resp/docker"

(
  export PATH="$bin_resp:$PATH_DOCKER"
  export DOCKER_TIMEOUT=1
  docker_activo || { echo "Fallo: docker_activo con daemon que responde" >&2; exit 1; }
  cargar_compose || { echo "Fallo: cargar_compose con daemon que responde" >&2; exit 1; }
  [[ ${COMPOSE[*]} == "docker compose" ]] || {
    echo "Fallo: COMPOSE = ${COMPOSE[*]} (esperado 'docker compose')" >&2
    exit 1
  }
  gestor_activo portainer || { echo "Fallo: gestor_activo con daemon que responde" >&2; exit 1; }
  echo "Chequeos con daemon que responde: OK"
)

echo "OK: instalador multi-gestor verificado"
