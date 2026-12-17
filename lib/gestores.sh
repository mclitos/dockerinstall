#!/usr/bin/env bash
# Catálogo y despliegue de los gestores de contenedores.
# Requiere lib/comun.sh cargado antes.

GESTORES=(portainer dockge dockme dockhand arcane)

declare -A GESTOR_NOMBRE=(
  [portainer]="Portainer"
  [dockge]="Dockge"
  [dockme]="Dockme"
  [dockhand]="Dockhand"
  [arcane]="Arcane"
)

# GESTOR_DESCRIPCION se usa en install.sh.
# shellcheck disable=SC2034
declare -A GESTOR_DESCRIPCION=(
  [portainer]="Panel general: contenedores, stacks, redes y volúmenes"
  [dockge]="Gestor de stacks compose, liviano y rápido"
  [dockme]="Fork de Dockge en español con homepage y multi-servidor"
  [dockhand]="Panel completo con métricas, permisos y escaneo de CVEs"
  [arcane]="Gestión Docker moderna con proyectos y agentes"
)

declare -A GESTOR_PUERTO=(
  [portainer]=9443
  [dockge]=5001
  [dockme]=5041
  [dockhand]=3000
  [arcane]=3552
)

declare -A GESTOR_CONTENEDOR=(
  [portainer]=portainer
  [dockge]=dockge
  [dockme]=dockme
  [dockhand]=dockhand
  [arcane]=arcane
)

declare -A GESTOR_PUERTOS_EXTRA=(
  [portainer]="8000"
)

gestor_url() {
  local g=$1
  case $g in
    portainer) printf 'https://%s:%s' "$(ip_servidor)" "${GESTOR_PUERTO[$g]}" ;;
    *) printf 'http://%s:%s' "$(ip_servidor)" "${GESTOR_PUERTO[$g]}" ;;
  esac
}

gestor_instalado() {
  [[ -f "/opt/$1/compose.yaml" ]]
}

gestor_activo() {
  timeout_docker docker ps --format '{{.Names}}' 2>/dev/null | grep -qx "${GESTOR_CONTENEDOR[$1]}"
}

gestor_estado_texto() {
  local g=$1
  if gestor_activo "$g"; then
    printf 'ACTIVO'
  elif gestor_instalado "$g"; then
    printf 'instalado, detenido'
  else
    printf 'no instalado'
  fi
}

# Escribe el compose del gestor, respaldando el anterior si cambió.
_escribir_compose() {
  local g=$1 contenido=$2
  local dir="/opt/$g"
  mkdir -p "$dir"
  if [[ -f "$dir/compose.yaml" ]] && ! printf '%s' "$contenido" | cmp -s - "$dir/compose.yaml"; then
    cp "$dir/compose.yaml" "$dir/compose.yaml.bak.$(date +%Y%m%d-%H%M%S)"
    aviso "Se respaldó el compose anterior de $g."
  fi
  printf '%s\n' "$contenido" >"$dir/compose.yaml"
}

_compose_portainer() {
  _escribir_compose portainer "$(cat <<'YAML'
services:
  portainer:
    image: portainer/portainer-ce:latest
    container_name: portainer
    restart: unless-stopped
    ports:
      - "9443:9443"
      - "8000:8000"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - ./data:/data
YAML
)"
}

_compose_dockge() {
  _escribir_compose dockge "$(cat <<'YAML'
services:
  dockge:
    image: louislam/dockge:1
    container_name: dockge
    restart: unless-stopped
    ports:
      - "5001:5001"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /opt/stacks:/opt/stacks
      - ./data:/app/data
    environment:
      - DOCKGE_STACKS_DIR=/opt/stacks
YAML
)"
}

_compose_dockme() {
  local host
  host=$(hostname)
  _escribir_compose dockme "$(cat <<YAML
services:
  dockme:
    image: ghcr.io/fernandeusto/dockme:latest
    container_name: dockme
    restart: unless-stopped
    environment:
      - HOSTNAME=$host
    ports:
      - "5041:8080"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /sys:/host/sys:ro
      - ./data:/app/data
      - /opt/stacks:/opt/stacks
YAML
)"
}

_compose_dockhand() {
  _escribir_compose dockhand "$(cat <<'YAML'
services:
  dockhand:
    image: fnsys/dockhand:latest
    container_name: dockhand
    restart: unless-stopped
    ports:
      - "3000:3000"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - ./data:/app/data
YAML
)"
}

# Arcane necesita una clave de cifrado; se guarda en /opt/arcane/.env (chmod 600).
_clave_arcane() {
  local archivo=/opt/arcane/.env clave
  if [[ -f $archivo ]] && grep -q '^ARCANE_ENCRYPTION_KEY=.' "$archivo"; then
    return 0
  fi
  info "Generando la clave de cifrado de Arcane..."
  clave=$(docker run --rm ghcr.io/getarcaneapp/manager:latest /app/arcane generate secret 2>/dev/null |
    tr -d '[:space:]') || clave=''
  if [[ -z $clave ]]; then
    clave=$(openssl rand -hex 16)
  fi
  printf 'ARCANE_ENCRYPTION_KEY=%s\n' "$clave" >"$archivo"
  chmod 600 "$archivo"
}

_compose_arcane() {
  mkdir -p /opt/arcane
  _clave_arcane
  _escribir_compose arcane "$(cat <<'YAML'
services:
  arcane:
    image: ghcr.io/getarcaneapp/manager:latest
    container_name: arcane
    restart: unless-stopped
    ports:
      - "3552:3552"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - ./data:/app/data
      - /opt/stacks:/opt/stacks
    environment:
      - ARCANE_ENCRYPTION_KEY=${ARCANE_ENCRYPTION_KEY}
      - ARCANE_PROJECTS_DIRECTORY=/opt/stacks
YAML
)"
}

desplegar_gestor() {
  local g=$1
  requiere_root
  requiere_docker

  mkdir -p "/opt/$g" /opt/stacks

  case $g in
    portainer) _compose_portainer ;;
    dockge) _compose_dockge ;;
    dockme) _compose_dockme ;;
    dockhand) _compose_dockhand ;;
    arcane) _compose_arcane ;;
    *) morir "Gestor desconocido: $g" ;;
  esac

  local puerto=${GESTOR_PUERTO[$g]} extra ocupados=()
  if puerto_en_uso "$puerto"; then
    ocupados+=("$puerto")
  fi
  for extra in ${GESTOR_PUERTOS_EXTRA[$g]:-}; do
    if puerto_en_uso "$extra"; then
      ocupados+=("$extra")
    fi
  done
  if [[ ${#ocupados[@]} -gt 0 ]] && ! gestor_activo "$g"; then
    if ! confirmar "Los puertos ${ocupados[*]} ya están ocupados por otro servicio. ¿Continuar igual con ${GESTOR_NOMBRE[$g]}?"; then
      aviso "Instalación de ${GESTOR_NOMBRE[$g]} cancelada."
      return 1
    fi
  fi

  info "Descargando imagen y levantando ${GESTOR_NOMBRE[$g]}..."
  if ! (cd "/opt/$g" && "${COMPOSE[@]}" pull --quiet); then
    aviso "No pude actualizar la imagen de ${GESTOR_NOMBRE[$g]}; intento levantar la existente."
  fi
  if ! (cd "/opt/$g" && "${COMPOSE[@]}" up -d); then
    error "No pude levantar ${GESTOR_NOMBRE[$g]}. Revisá el log: $LOG_ARCHIVO"
    return 1
  fi
  ok "${GESTOR_NOMBRE[$g]} disponible en $(gestor_url "$g")"
}

desinstalar_gestor() {
  local g=$1 borrar_datos=${2:-no}
  local dir="/opt/$g"
  requiere_root
  requiere_docker

  if [[ ! -d $dir ]]; then
    aviso "No hay nada instalado en $dir."
    return 1
  fi

  if [[ -f "$dir/compose.yaml" ]]; then
    info "Deteniendo y eliminando los contenedores de ${GESTOR_NOMBRE[$g]}..."
    (cd "$dir" && timeout_docker "${COMPOSE[@]}" down --remove-orphans) ||
      aviso "No pude bajar el stack de ${GESTOR_NOMBRE[$g]}; revisá el log."
  fi

  if [[ $borrar_datos == si ]]; then
    rm -rf "$dir"
    ok "Se borró $dir, incluidos sus datos."
  else
    ok "Contenedores de ${GESTOR_NOMBRE[$g]} eliminados. Los datos siguen en $dir."
  fi
}

resumen_gestores() {
  local g
  for g in "${GESTORES[@]}"; do
    if gestor_activo "$g"; then
      printf '✔ %-10s activo     %s\n' "${GESTOR_NOMBRE[$g]}" "$(gestor_url "$g")"
    elif gestor_instalado "$g"; then
      printf '- %-10s detenido   (instalado en /opt/%s)\n' "${GESTOR_NOMBRE[$g]}" "$g"
    else
      printf '. %-10s no instalado\n' "${GESTOR_NOMBRE[$g]}"
    fi
  done
}
