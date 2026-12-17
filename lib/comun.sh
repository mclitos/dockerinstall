#!/usr/bin/env bash
# Funciones comunes del instalador.
# No ejecuta nada por sí sola: install.sh la carga con `source`.

# ---------------------------------------------------------------------------
# Colores y salida
# ---------------------------------------------------------------------------
if [[ -t 1 ]]; then
  C_ROJO=$'\033[31m'
  C_VERDE=$'\033[32m'
  C_AMARILLO=$'\033[33m'
  C_AZUL=$'\033[34m'
  C_NEGRITA=$'\033[1m'
  C_RESET=$'\033[0m'
else
  C_ROJO='' C_VERDE='' C_AMARILLO='' C_AZUL='' C_NEGRITA='' C_RESET=''
fi

LOG_ARCHIVO="${LOG_ARCHIVO:-/var/log/dockerinstall-$(date +%Y%m%d-%H%M%S).log}"

_escribir_log() {
  printf '%s %s\n' "$(date '+%F %T')" "$*" >>"$LOG_ARCHIVO" 2>/dev/null || true
}

info() {
  printf '%s%s%s\n' "$C_AZUL" "$*" "$C_RESET"
  _escribir_log "[INFO] $*"
}

ok() {
  printf '%s✔ %s%s\n' "$C_VERDE" "$*" "$C_RESET"
  _escribir_log "[OK] $*"
}

aviso() {
  printf '%s⚠ %s%s\n' "$C_AMARILLO" "$*" "$C_RESET"
  _escribir_log "[AVISO] $*"
}

error() {
  printf '%s✘ %s%s\n' "$C_ROJO" "$*" "$C_RESET" >&2
  _escribir_log "[ERROR] $*"
}

morir() {
  error "$*"
  exit 1
}

titulo() {
  printf '\n%s%s%s\n' "$C_NEGRITA" "$*" "$C_RESET"
}

# ---------------------------------------------------------------------------
# Interfaz: whiptail si está disponible, texto plano si no
# ---------------------------------------------------------------------------
hay_whiptail() {
  command -v whiptail >/dev/null 2>&1
}

mostrar_mensaje() {
  local titulo=$1 mensaje=$2
  if hay_whiptail && whiptail --title "$titulo" --ok-button "Aceptar" --msgbox "$mensaje" 20 78; then
    return 0
  fi
  printf '\n== %s ==\n%s\n\n' "$titulo" "$mensaje"
  read -r -p "Enter para continuar..." _ || true
}

confirmar() {
  local mensaje=$1
  if hay_whiptail; then
    whiptail --title "Confirmar" --yes-button "Sí" --no-button "No" --yesno "$mensaje" 14 78
  else
    confirmar_texto "$mensaje"
  fi
}

confirmar_texto() {
  local pregunta=$1 respuesta
  read -r -p "$pregunta [s/N] " respuesta || true
  [[ $respuesta =~ ^[Ss]$ ]]
}

pedir_texto() {
  local titulo=$1 mensaje=$2 valor=''
  if hay_whiptail; then
    valor=$(whiptail --title "$titulo" --ok-button "Aceptar" --cancel-button "Cancelar" --inputbox "$mensaje" 10 70 3>&1 1>&2 2>&3) || return 0
  else
    read -r -p "$mensaje " valor || true
  fi
  printf '%s' "$valor"
}

pedir_clave() {
  local titulo=$1 mensaje=$2 valor=''
  if hay_whiptail; then
    valor=$(whiptail --title "$titulo" --ok-button "Aceptar" --cancel-button "Cancelar" --passwordbox "$mensaje" 10 70 3>&1 1>&2 2>&3) || return 0
  else
    read -r -s -p "$mensaje " valor || true
    echo
  fi
  printf '%s' "$valor"
}

# ---------------------------------------------------------------------------
# Verificaciones del entorno
# ---------------------------------------------------------------------------
requiere_root() {
  if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    morir "Ejecutá este instalador como root: sudo ./install.sh"
  fi
}

requiere_apt() {
  command -v apt-get >/dev/null 2>&1 || morir "Este instalador usa apt-get: requiere Debian, Ubuntu o derivados."
}

requiere_sistema_debian() {
  if [[ -r /etc/os-release ]]; then
    # shellcheck source=/dev/null
    . /etc/os-release
    DISTRO_ID="${ID:-desconocida}"
    DISTRO_NOMBRE="${PRETTY_NAME:-$DISTRO_ID}"
  else
    morir "No pude leer /etc/os-release: no sé qué distribución estás usando."
  fi
  case "$DISTRO_ID" in
    debian | ubuntu | raspbian | linuxmint | pop | kali | zorin | elementary | devuan)
      ok "Sistema detectado: $DISTRO_NOMBRE"
      ;;
    *)
      morir "Distribución no soportada: $DISTRO_NOMBRE. Este instalador usa apt (Debian/Ubuntu)."
      ;;
  esac
  requiere_apt
}

requiere_conexion() {
  command -v curl >/dev/null 2>&1 || morir "Falta curl. Instalalo con: apt install -y curl"
  if ! curl -fsS --max-time 15 -o /dev/null https://get.docker.com; then
    morir "Sin conexión a Internet (no pude llegar a get.docker.com)."
  fi
}

# ---------------------------------------------------------------------------
# Docker
# ---------------------------------------------------------------------------
COMPOSE=()

docker_instalado() {
  command -v docker >/dev/null 2>&1
}

# Ejecuta un comando de Docker con un límite de tiempo configurable para no
# colgarse cuando el daemon no responde. DOCKER_TIMEOUT se ajusta en tests.
# Si no existe `timeout` (coreutils), ejecuta el comando directamente.
timeout_docker() {
  if command -v timeout >/dev/null 2>&1; then
    timeout "${DOCKER_TIMEOUT:-10}" "$@"
  else
    "$@"
  fi
}

docker_activo() {
  timeout_docker docker info >/dev/null 2>&1
}

cargar_compose() {
  if timeout_docker docker compose version >/dev/null 2>&1; then
    COMPOSE=(docker compose)
    return 0
  fi
  if command -v docker-compose >/dev/null 2>&1; then
    COMPOSE=(docker-compose)
    return 0
  fi
  return 1
}

requiere_docker() {
  docker_instalado || morir "Docker no está instalado. Usá la opción «Instalar/actualizar Docker + Compose»."
  docker_activo || morir "Docker está instalado pero no responde. Probá: systemctl start docker"
  cargar_compose || morir "Docker Compose no está disponible. Usá la opción «Instalar/actualizar Docker + Compose»."
}

instalar_docker() {
  requiere_root
  requiere_sistema_debian
  requiere_conexion

  info "Actualizando índices de paquetes..."
  apt-get update

  info "Instalando dependencias básicas..."
  apt-get install -y ca-certificates curl whiptail

  local tmp
  tmp=$(mktemp)
  info "Descargando el instalador oficial de Docker..."
  curl -fsSL https://get.docker.com -o "$tmp"

  info "Ejecutando el instalador oficial de Docker (puede tardar unos minutos)..."
  sh "$tmp"
  rm -f "$tmp"

  if command -v systemctl >/dev/null 2>&1; then
    systemctl enable --now docker >/dev/null 2>&1 || true
  fi

  if ! docker compose version >/dev/null 2>&1; then
    info "Instalando el plugin de Docker Compose..."
    apt-get install -y docker-compose-plugin ||
      aviso "No pude instalar docker-compose-plugin. Probá: apt install docker-compose-plugin"
  fi

  if docker_activo; then
    ok "Docker $(docker --version | awk '{print $3}' | tr -d ',') instalado y funcionando."
    if cargar_compose; then
      ok "Compose disponible: ${COMPOSE[*]}"
    fi
  else
    aviso "Docker se instaló pero todavía no responde. Revisá: systemctl status docker"
  fi
}

# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------
ip_servidor() {
  local ip
  ip=$(ip -4 route get 1.1.1.1 2>/dev/null |
    awk '{for (i = 1; i <= NF; i++) if ($i == "src") { print $(i + 1); exit }}')
  if [[ -z "$ip" ]]; then
    ip=$(hostname -I 2>/dev/null | awk '{print $1}')
  fi
  printf '%s' "${ip:-127.0.0.1}"
}

puerto_en_uso() {
  local puerto=$1
  if command -v ss >/dev/null 2>&1; then
    ss -ltnH "sport = :$puerto" 2>/dev/null | grep -q .
  elif command -v netstat >/dev/null 2>&1; then
    netstat -ltn 2>/dev/null | awk '{print $4}' | grep -q ":$puerto\$"
  else
    (echo >"/dev/tcp/127.0.0.1/$puerto") >/dev/null 2>&1
  fi
}
