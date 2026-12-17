#!/usr/bin/env bash
# Instalador interactivo para VPS: Docker, Compose y gestores de contenedores.
# Uso: sudo ./install.sh

set -euo pipefail

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/comun.sh
source "$BASE_DIR/lib/comun.sh"
# shellcheck source=lib/gestores.sh
source "$BASE_DIR/lib/gestores.sh"

trap 'error "Falló un comando en la línea $LINENO. Revisá el log: $LOG_ARCHIVO"' ERR

MENU_ALTO=24
MENU_ANCHO=88
MENU_LISTA=10

# ---------------------------------------------------------------------------
# Menú principal
# ---------------------------------------------------------------------------
menu_principal() {
  if hay_whiptail; then
    whiptail --title "Instalador Docker · $(hostname)" \
      --backtitle "DB Tech · Instalador para VPS" \
      --ok-button "Aceptar" --cancel-button "Salir" \
      --menu "Elegí una opción (flechas + Enter):" \
      "$MENU_ALTO" "$MENU_ANCHO" "$MENU_LISTA" \
      1 "Instalar/actualizar Docker + Compose" \
      2 "Gestores de contenedores (web)" \
      3 "Instalar/abrir monitor de contenedores (dtop)" \
      4 "Crear usuario con sudo" \
      5 "Actualizar el sistema" \
      6 "Ver estado" \
      7 "Desinstalar un gestor" \
      0 "Salir" \
      3>&1 1>&2 2>&3
  else
    titulo "Instalador Docker · $(hostname)"
    printf '%s\n' \
      "1) Instalar/actualizar Docker + Compose" \
      "2) Gestores de contenedores (web)" \
      "3) Instalar/abrir monitor de contenedores (dtop)" \
      "4) Crear usuario con sudo" \
      "5) Actualizar el sistema" \
      "6) Ver estado" \
      "7) Desinstalar un gestor" \
      "0) Salir"
    local opcion
    read -r -p "Opción: " opcion || opcion=0
    printf '%s' "$opcion"
  fi
}

# ---------------------------------------------------------------------------
# Gestores web
# ---------------------------------------------------------------------------
menu_gestores() {
  if ! docker_activo; then
    mostrar_mensaje "Docker no disponible" "Primero instalá Docker desde el menú principal."
    return 0
  fi
  cargar_compose || {
    mostrar_mensaje "Compose no disponible" "Instalá Docker Compose desde el menú principal."
    return 0
  }

  local g estado marca opciones=() seleccion='' seleccionados=() entrada n i
  for g in "${GESTORES[@]}"; do
    estado="no instalado"
    marca=off
    if gestor_activo "$g"; then
      estado="ACTIVO"
      marca=on
    elif gestor_instalado "$g"; then
      estado="instalado, detenido"
      marca=on
    fi
    opciones+=("$g" "${GESTOR_NOMBRE[$g]} · ${GESTOR_DESCRIPCION[$g]} · puerto ${GESTOR_PUERTO[$g]} · $estado" "$marca")
  done

  if hay_whiptail; then
    seleccion=$(whiptail --title "Gestores de contenedores" \
      --ok-button "Instalar" --cancel-button "Cancelar" \
      --checklist "Espacio para marcar, Enter para instalar los seleccionados:" \
      26 96 8 "${opciones[@]}" 3>&1 1>&2 2>&3) || return 0
  else
    titulo "Gestores de contenedores"
    i=1
    for g in "${GESTORES[@]}"; do
      printf '%d) %-10s puerto %-5s %s\n' "$i" "${GESTOR_NOMBRE[$g]}" "${GESTOR_PUERTO[$g]}" \
        "$(gestor_estado_texto "$g")"
      i=$((i + 1))
    done
    read -r -p "Números separados por espacio (Enter para cancelar): " entrada || return 0
    for n in $entrada; do
      if [[ $n =~ ^[0-9]+$ ]] && ((n >= 1 && n <= ${#GESTORES[@]})); then
        seleccionados+=("${GESTORES[$((n - 1))]}")
      fi
    done
  fi

  if [[ -n $seleccion ]]; then
    seleccion=${seleccion//\"/}
    read -r -a seleccionados <<<"$seleccion"
  fi
  if [[ ${#seleccionados[@]} -eq 0 ]]; then
    return 0
  fi

  for g in "${seleccionados[@]}"; do
    desplegar_gestor "$g" || true
  done
  mostrar_mensaje "Gestores instalados" "$(resumen_gestores)"
}

# ---------------------------------------------------------------------------
# Monitor de consola dtop
# ---------------------------------------------------------------------------
abrir_dtop() {
  requiere_root
  local dtop candidato
  dtop=$(command -v dtop 2>/dev/null || true)

  if [[ -z $dtop ]]; then
    requiere_conexion
    info "Instalando dtop desde su instalador oficial..."
    curl --proto '=https' --tlsv1.2 -LsSf \
      https://github.com/amir20/dtop/releases/latest/download/dtop-installer.sh | sh

    for candidato in "$HOME/.local/bin/dtop" "$HOME/.cargo/bin/dtop" /usr/local/bin/dtop; do
      if [[ -x $candidato ]]; then
        dtop=$candidato
        break
      fi
    done
    if [[ -z $dtop ]]; then
      dtop=$(command -v dtop 2>/dev/null || true)
    fi
  fi

  if [[ -z $dtop ]]; then
    aviso "dtop se instaló pero no lo encuentro en el PATH. Cerrá y abrí la sesión SSH de nuevo, o buscá el binario en ~/.local/bin."
    return 1
  fi

  info "Iniciando dtop (usá «q» para salir)..."
  "$dtop"
}

# ---------------------------------------------------------------------------
# Usuario con sudo
# ---------------------------------------------------------------------------
crear_usuario_sudo() {
  requiere_root
  local usuario clave1 clave2 grupos
  usuario=$(pedir_texto "Nuevo usuario" "Nombre del usuario:")
  [[ -n $usuario ]] || return 0

  if ! [[ $usuario =~ ^[a-z_][a-z0-9_-]*$ ]]; then
    mostrar_mensaje "Nombre inválido" "El nombre debe empezar con minúscula o guion bajo y solo puede tener minúsculas, números, guiones y guiones bajos."
    return 0
  fi
  if id "$usuario" >/dev/null 2>&1; then
    mostrar_mensaje "Usuario existente" "El usuario «$usuario» ya existe."
    return 0
  fi

  while true; do
    clave1=$(pedir_clave "Contraseña" "Contraseña para $usuario:")
    clave2=$(pedir_clave "Contraseña" "Repetí la contraseña:")
    if [[ -n $clave1 && $clave1 == "$clave2" ]]; then
      break
    fi
    mostrar_mensaje "Contraseñas" "Las contraseñas no coinciden o están vacías. Probá de nuevo."
  done

  useradd -m -s /bin/bash "$usuario"
  printf '%s:%s\n' "$usuario" "$clave1" | chpasswd
  grupos="sudo"
  if docker_instalado; then
    grupos="sudo,docker"
  fi
  usermod -aG "$grupos" "$usuario"
  ok "Usuario «$usuario» creado y agregado a los grupos: $grupos."
}

# ---------------------------------------------------------------------------
# Sistema
# ---------------------------------------------------------------------------
actualizar_sistema() {
  requiere_root
  requiere_sistema_debian
  if ! confirmar "¿Actualizar todos los paquetes del sistema? Puede tardar y reiniciar servicios."; then
    return 0
  fi
  info "Actualizando el sistema..."
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get -y \
    -o Dpkg::Options::=--force-confdef \
    -o Dpkg::Options::=--force-confold upgrade
  ok "Sistema actualizado."
}

mostrar_estado() {
  local texto
  texto="IP del servidor: $(ip_servidor)"$'\n'
  if docker_instalado; then
    texto+="Docker: $(docker --version)"$'\n'
  else
    texto+="Docker: no instalado"$'\n'
  fi
  if command -v systemctl >/dev/null 2>&1; then
    texto+="Servicio docker: $(systemctl is-active docker 2>/dev/null || true)"$'\n'
  fi
  if cargar_compose; then
    texto+="Compose: ${COMPOSE[*]}"$'\n'
  else
    texto+="Compose: no disponible"$'\n'
  fi
  texto+=$'\nGestores:\n'
  if docker_activo; then
    texto+=$(resumen_gestores)
  else
    texto+="(Docker no responde; no puedo consultar los gestores)"
  fi
  mostrar_mensaje "Estado de la instalación" "$texto"
}

menu_desinstalar() {
  if ! docker_activo; then
    mostrar_mensaje "Docker no disponible" "Docker no está corriendo."
    return 0
  fi
  cargar_compose || return 0

  local g opcion='' opciones=() i entrada
  for g in "${GESTORES[@]}"; do
    if gestor_instalado "$g"; then
      opciones+=("$g" "${GESTOR_NOMBRE[$g]} (puerto ${GESTOR_PUERTO[$g]})")
    fi
  done
  if [[ ${#opciones[@]} -eq 0 ]]; then
    mostrar_mensaje "Desinstalar" "No hay gestores instalados."
    return 0
  fi

  if hay_whiptail; then
    opcion=$(whiptail --title "Desinstalar" --ok-button "Elegir" --cancel-button "Cancelar" \
      --menu "¿Cuál querés desinstalar?" \
      20 78 8 "${opciones[@]}" 3>&1 1>&2 2>&3) || return 0
  else
    i=1
    while [[ $i -lt ${#opciones[@]} ]]; do
      printf '%d) %s\n' "$((i / 2 + 1))" "${opciones[$i]}"
      i=$((i + 2))
    done
    read -r -p "Opción: " entrada || return 0
    if [[ $entrada =~ ^[0-9]+$ ]] && ((entrada >= 1 && entrada * 2 <= ${#opciones[@]})); then
      opcion="${opciones[$((entrada * 2 - 2))]}"
    else
      return 0
    fi
  fi

  confirmar "¿Eliminar los contenedores de ${GESTOR_NOMBRE[$opcion]}?" || return 0
  local borrar=no
  if confirmar "¿Borrar TAMBIÉN los datos de /opt/$opcion? Esta acción no se puede deshacer."; then
    borrar=si
  fi
  desinstalar_gestor "$opcion" "$borrar" || true
}

# ---------------------------------------------------------------------------
# Bucle principal
# ---------------------------------------------------------------------------
# Ejecuta una acción en un subshell: un fallo vuelve al menú en vez de cerrar.
ejecutar_accion() {
  ("$@") || aviso "La acción no se completó. Revisá el mensaje anterior o el log: $LOG_ARCHIVO"
}

main() {
  if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    mostrar_mensaje "Permisos" "Este instalador necesita root. Ejecutalo con:

  sudo ./install.sh"
    exit 1
  fi

  local opcion
  while true; do
    opcion=$(menu_principal) || opcion=0
    case $opcion in
      1) ejecutar_accion instalar_docker ;;
      2) ejecutar_accion menu_gestores ;;
      3) ejecutar_accion abrir_dtop ;;
      4) ejecutar_accion crear_usuario_sudo ;;
      5) ejecutar_accion actualizar_sistema ;;
      6) ejecutar_accion mostrar_estado ;;
      7) ejecutar_accion menu_desinstalar ;;
      0)
        printf '%s\n' "¡Listo! Log de esta sesión: $LOG_ARCHIVO"
        exit 0
        ;;
      *) ;;
    esac
  done
}

main "$@"
