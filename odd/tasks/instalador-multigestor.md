# Instalador multi-gestor Docker

Actualización del proyecto `dockerinstall`: instalador único con menú interactivo en español y cinco gestores de contenedores para VPS sin interfaz gráfica (acceso por SSH).

## Specs

S1. "todo lo que vea el usuario (texto e información) sea en español" (pedido del usuario).
S2. "quiero crear un menu agradable para el usuario".
S3. Gestores a incluir en esta versión: Portainer, Dockme, Dockhand, Dockge y Arcane. (Komodo fue pedido y luego retirado por el usuario: "ahh Komodo ocupa extras , eliminalo".)
S4. "orientado a servidor sin interfaz grafica (VPS) que se accesa por ssh".
S5. Decisión del usuario: menú implementado con `whiptail`.
S6. Decisión del usuario: un instalador único con menú.
S7. Decisión del usuario: un `compose.yaml` por gestor en `/opt/<gestor>/`.
S8. Decisión del usuario: incluir todos los gestores pedidos en la primera versión.
S9. Addon de consola: "podemos agregar un addons para ver por consola , agrega dtop docker run -v /var/run/docker.sock:/var/run/docker.sock -it ghcr.io/amir20/dtop", reemplazado luego por la instalación con el instalador oficial: "mmm cambiemos la forma de instalar a dtop hazlo desde el sh curl --proto '=https' --tlsv1.2 -LsSf https://github.com/amir20/dtop/releases/latest/download/dtop-installer.sh | sh".

## Tasks

| ID | Specs | Tarea | Ruta | Commit |
| --- | --- | --- | --- | --- |
| T1 | S1, S4, S6 | Documento de feature y espejo en Engram | `odd/tasks/instalador-multigestor.md` | `c7002ae` (último cambio de este doc), `a917147` |
| T2 | S1, S4 | `lib/comun.sh`: colores, log, trap de error, chequeo de root/distro/internet, instalación de Docker + Compose, IP del servidor, chequeo de puertos | `lib/comun.sh` | `a917147`, `ab7ee20`, `127de5e` |
| T3 | S3, S5, S7, S8 | `lib/gestores.sh`: catálogo y despliegue compose de Portainer, Dockge, Dockme, Dockhand y Arcane; estado y desinstalación | `lib/gestores.sh` | `a917147`, `ab7ee20`, `127de5e` |
| T4 | S1, S2, S5, S6 | `install.sh`: menú principal, checklist de gestores, usuario sudo, actualización del sistema, estado, desinstalación y salida; fallback de texto si no hay whiptail | `install.sh` | `a917147`, `ab7ee20` |
| T5 | S1 | README en español con el nuevo instalador, puertos y notas | `README.md` | `a917147`, `ab7ee20` |
| T6 | S1, S4 | Verificación: `bash -n` y `shellcheck` sin errores; pruebas de timeout del daemon Docker y no-regresión | `tests/verificar-instalador.sh` | `ab7ee20`, `127de5e` |
| T7 | S9 | Addon de consola `dtop` en el menú principal | `install.sh` | `a917147`, `ab7ee20` |

Slices entregados (límite de ~400 líneas por slice): `a917147` (instalador base, 1063 líneas) y `ab7ee20` (correcciones del verificador y test, 103 líneas). La forma de entrega (push/PR) queda a decisión del usuario.

## Verificación y revisión RDD (2026-12-17)

**T6 — verificación ejecutada y aprobada:** `tests/verificar-instalador.sh` -> `OK: instalador multi-gestor verificado` (exit 0); `bash -n` limpio en `install.sh`, `lib/comun.sh`, `lib/gestores.sh`, `tests/verificar-instalador.sh`; los 5 compose generados son YAML válido con los 5 servicios esperados (`arcane`, `dockge`, `dockhand`, `dockme`, `portainer`).

**Revisión nativa RDD — bloqueada por el proveedor de revisión:**
- Candidato: rama `feature/instalador-multigestor`, base `31019c27ab1e96b823b04e5d3b60b5db685362a8`, 6 paths, 1157 líneas, tier `high`, lentes `review-risk`, `review-resilience`, `review-readability`, `review-reliability`, presupuesto de corrección 200 líneas.
- `review-readability`: `pi-host-relay-timeout` (120 000 ms, sin primer output).
- `review-risk`: `pi-host-relay-transport-failure` (stream ended without finish_reason, ~300 000 ms, proveedor `bansos/hy4-flash-free`).
- Línea anterior abandonada por disposición del operador (3 linages en `.git/gentle-ai/review-transactions/quarantine/`, `status: committed`, `reason: operator_disposition`).
- Ruta bloqueada: `provider-unavailable`; no se completó ninguna ejecución de revisor. No hay decisión de aprobación ni de corrección.

**Decisión del usuario:** aceptar la entrega tal cual: push de `feature/instalador-multigestor` y PR #1 abierto (https://github.com/mclitos/dockerinstall/pull/1) sin revisión RDD completada.

**Cierre de la línea colgada (2026-12-17, pedido del usuario):** la línea `review-bfa69b8928779f3f` seguía en estado `reviewing` sin resultados capturados; se abandonó con `operator_disposition` (actor `user`), quedó en cuarentena en `.git/gentle-ai/review-transactions/quarantine/review-bfa69b8928779f3f-1856788654` y `review inspect` confirma que ya no hay autoridad activa (candidato "unreviewed and ready"). No se eliminaron hallazgos (no los había) ni se aprobó nada.

## Log

L1 (pedido original, verbatim):

> hola analiza el projecto

> quiero actualiza este prjecto ya que esta algo viejo , primero haz una auditoria para ver como esta trabajando el projecto ,junto a esto quiero que todo lo que vea el usuario (texto e información) sea en español, además aparte de portainer quiero agregar otros gestores de contenedores como dockme (https://github.com/fernandeusto/dockme) , dockhand (https://dockhand.pro/#quick-start) , Dockge (https://github.com/louislam/dockge) , Arcane (https://github.com/getarcaneapp/arcane) , Komodo (https://github.com/moghtech/komodo) .
> Todo esto es orientado a servidor sin interfaz grafica (VPS) que se accesa por ssh .
>
> quiero crear un menu agradable para el usuario , dame alternativas , si tienes alguna recomendación o algún extras para agregar házmelo saber

L2 (corrección del usuario, verbatim):

> ahh Komodo ocupa extras , eliminalo

L3 (decisiones del usuario):

> 1. ¿Con qué tecnología armamos el menú? — whiptail (recomendado)
> 2. ¿Cómo organizamos el código? — Un instalador único con menú (recomendado)
> 3. ¿Cómo desplegamos cada gestor? — Un compose por gestor en /opt/<gestor> (recomendado)
> 4. ¿Qué gestores incluimos en la primera versión? — Todos los seis

L4 (pedido del usuario, verbatim):

> podemos agregar un addons para ver por consola , agrega dtop docker run -v /var/run/docker.sock:/var/run/docker.sock -it ghcr.io/amir20/dtop

L5 (corrección del usuario, verbatim):

> mmm cambiemos la forma de instalar a dtop hazlo desde el sh curl --proto '=https' --tlsv1.2 -LsSf https://github.com/amir20/dtop/releases/latest/download/dtop-installer.sh | sh

L6 (sesión 2026-12-17, "continua con el projecto"):

> Cierre del feature: verificación T6 aprobada (exit 0, 4 scripts con `bash -n` limpio, 5 compose válidos); revisión nativa RDD bloqueada por el proveedor (`review-readability` timeout, `review-risk` stream failure, proveedor `bansos/hy4-flash-free`); cambios sin commitear son solo modo de archivo (`100644 -> 100755`) en dos scripts legacy, sin contenido. Pendiente: decisión del usuario sobre entrega (push/PR de `feature/instalador-multigestor`).

L7 (sesión 2026-12-17, "el desinstalar un gestor y ver estado se quedan colgados"):

> Arreglo del cuelgue al elegir «Ver estado» (opción 6) y «Desinstalar un gestor» (opción 7) cuando Docker está instalado pero el daemon no responde. Se agregó `timeout_docker()` en `lib/comun.sh` (`DOCKER_TIMEOUT`, default 10s; fallback a ejecución directa si falta `timeout`) y se aplicó a `docker_activo()` (docker info), `cargar_compose()` (docker compose version), `gestor_activo()` (docker ps) y al `compose down` de `desinstalar_gestor()`. Se agregaron pruebas de timeout (daemon colgado → falla en <3s) y de no-regresión (daemon que responde → idéntico) en `tests/verificar-instalador.sh`. Commit `127de5e`, PR #1 actualizado automáticamente.

