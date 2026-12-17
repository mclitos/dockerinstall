Instalador de Docker y Docker Compose · DB Tech
===

Instalador interactivo para servidores Linux (VPS) sin interfaz gráfica, accesibles por SSH.
Instala Docker + Compose y, opcionalmente, uno o varios gestores de contenedores web, además
de un monitor de consola.

## Requisitos

- Debian, Ubuntu o derivados con `apt`.
- Acceso a Internet.
- Usuario con `sudo` (el instalador pide root).

## Inicio rápido

```bash
git clone https://github.com/mclitos/dockerinstall.git
cd dockerinstall
chmod +x install.sh
sudo ./install.sh
```

Si no tenés git:

```bash
apt install git
```

## Menú del instalador

```
1) Instalar/actualizar Docker + Compose
2) Gestores de contenedores (web)
3) Monitor de contenedores en consola (dtop)
4) Crear usuario con sudo
5) Actualizar el sistema
6) Ver estado
7) Desinstalar un gestor
0) Salir
```

El menú usa `whiptail` (se instala junto con Docker). Si no está disponible, cae a un menú
de texto simple. Todo el texto de la interfaz está en español.

## Gestores de contenedores

Cada gestor se despliega con su propio `compose.yaml` en `/opt/<gestor>/` y los datos quedan
en `/opt/<gestor>/data`, así que se puede actualizar, respaldar o desinstalar sin tocar los
demás. Los stacks de compose se guardan en `/opt/stacks`.

| Gestor | Puerto | URL | Descripción |
| --- | --- | --- | --- |
| Portainer | 9443 (HTTPS) y 8000 | `https://IP:9443` | Panel general: contenedores, stacks, redes y volúmenes. |
| Dockge | 5001 | `http://IP:5001` | Gestor de stacks compose, liviano y rápido. |
| Dockme | 5041 | `http://IP:5041` | Fork de Dockge en español con homepage y multi-servidor. |
| Dockhand | 3000 | `http://IP:3000` | Panel completo con métricas, permisos y escaneo de CVEs. |
| Arcane | 3552 | `http://IP:3552` | Gestión Docker moderna con proyectos y agentes. |

Detalles a tener en cuenta:

- **Dockme** necesita la variable `HOSTNAME` (se toma del nombre del servidor) y monta
  `/sys` en solo lectura para las métricas de red.
- **Arcane** guarda su clave de cifrado en `/opt/arcane/.env` (permisos `600`). No la borres:
  sin ella se pierden los datos cifrados.
- **Dockhand** todavía no tiene la interfaz en español; el idioma se elige en su configuración.
- Todos los gestores montan `/var/run/docker.sock`, es decir, tienen control total sobre Docker
  del servidor. Instalá solo los que necesites y protegelos con contraseña.

## Monitor de consola: dtop

La opción 3 del menú instala y abre [dtop](https://github.com/amir20/dtop), un monitor de
contenedores en la terminal, ideal para SSH. Se instala con su instalador oficial:

```bash
curl --proto '=https' --tlsv1.2 -LsSf https://github.com/amir20/dtop/releases/latest/download/dtop-installer.sh | sh
```

Si el instalador lo deja en `~/.local/bin` o `~/.cargo/bin` y no está en el `PATH`, el menú
lo busca ahí y lo ejecuta igual. Se sale con `q`.

## Seguridad recomendada en un VPS

- Abrí solo los puertos que uses, por ejemplo con `ufw`:
  ```bash
  ufw allow 22/tcp
  ufw allow 9443/tcp   # Portainer
  ufw enable
  ```
- Mejor aún: no expongas los paneles a Internet y accedé por túnel SSH o VPN:
  ```bash
  ssh -L 9443:localhost:9443 usuario@servidor
  ```
- Los paneles sin contraseña configurada quedan abiertos a quien llegue al puerto. Configurá
  el login en el primer inicio de cada uno.
- Para HTTPS real detrás de un dominio, usá un proxy inverso (Caddy, Nginx, Traefik).

## Desinstalar

Desde el menú (opción 7) se pueden eliminar los contenedores de un gestor y, opcionalmente,
sus datos. También a mano:

```bash
cd /opt/<gestor> && docker compose down
```

## Estructura del repositorio

```
install.sh            Instalador principal con menú
lib/comun.sh          Funciones comunes: log, verificaciones, Docker
lib/gestores.sh       Catálogo y despliegue de los gestores
odd/tasks/            Documento de especificación y tareas del proyecto
```

## Scripts anteriores

Los scripts originales siguen en el repositorio como referencia: `dockerinstall.sh`,
`dockerinstallnoroot.sh`, `dockerportainerinstall.sh`, `fullinstall.sh` y
`fulldockgeinstall.sh`. Se recomienda usar `install.sh`: reemplaza esa lógica con
verificaciones, un solo camino de instalación y desinstalación.

> Nota: `dockerinstallnoroot.sh` no cumple lo que promete: intenta escribir en
> `/usr/local/bin` y `/etc/bash_completion.d`, rutas que requieren root.

## Notas técnicas

- Docker se instala con el script oficial `https://get.docker.com`.
- Docker Compose se usa como plugin (`docker compose`), que ya viene con Docker; no se
  descarga el binario standalone.
- Las imágenes de cada gestor se actualizan con `docker compose pull` al reinstalar.
- El log de cada sesión queda en `/var/log/dockerinstall-<fecha>.log`.
