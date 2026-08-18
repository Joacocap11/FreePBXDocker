# FreePBXDocker

Entorno local reproducible de **FreePBX 17 + Asterisk 21 + MariaDB 10.11** mediante Docker Compose. Está pensado exclusivamente para laboratorio, desarrollo y pruebas: no es una configuración de producción.

## Decisión técnica

FreePBX no publica una imagen Docker oficial. Este proyecto usa `escomputers/freepbx:17-nofail2ban`, fijada por digest, y agrega una capa local pequeña. A agosto de 2026 el proyecto upstream tiene actividad reciente, ofrece FreePBX 17 sobre Debian 12 y separa MariaDB. La capa local espera la base, instala FreePBX automáticamente en el primer arranque y repara los enlaces `fwconsole`/`amportal` al recrear el contenedor.

No se usa `tiredofit/freepbx`: su repositorio fue archivado en julio de 2025 y su versión principal quedó en FreePBX 15. Tampoco se ejecuta el instalador oficial de FreePBX 17 durante cada build: el instalador está diseñado para un host Debian 12 completo, tarda bastante y supone servicios de sistema que vuelven frágil un contenedor. Construir todo desde cero daría más control y soporte multiarquitectura, pero aumentaría considerablemente el mantenimiento de Asterisk, PHP, Node, Apache y los módulos.

La imagen elegida es comunitaria, no cuenta con soporte oficial de Sangoma y solo se publica para `linux/amd64`.

## Arquitectura

```text
Browser / softphones en el host
        | HTTP(S), PJSIP y RTP
        v
  freepbx (FreePBX + Asterisk + Apache/PHP)
        | red bridge privada; host mariadb:3306
        v
  mariadb (sin puertos publicados)
```

`depends_on` espera el healthcheck real de MariaDB. El entrypoint de FreePBX vuelve a comprobar la conexión antes de instalar. No se usan IP internas fijas ni `network_mode: host`. La red Docker tiene una subred configurable para poder declararla de forma estable en los ajustes NAT de FreePBX.

## Versiones fijadas

| Componente | Versión |
|---|---|
| FreePBX | 17.0.21 |
| Asterisk | 21.10.2 |
| Sistema base | Debian 12 (Bookworm) |
| PHP | 8.2.29 |
| Imagen FreePBX | `escomputers/freepbx:17-nofail2ban@sha256:34e65b7a0a02ad9da67315c12bcfd0368a89c3f6d185abf498ae8a48687f0daa` |
| MariaDB | `mariadb:10.11.14` |

## Requisitos

- Docker Engine con el plugin Compose v2 en Linux, o Docker Desktop en macOS.
- Al menos 4 GB de RAM disponibles para Docker y varios GB de disco.
- Puertos del host libres: 8080/tcp, 8443/tcp, 5060/tcp+udp y 10000–10100/udp por defecto.
- En Apple Silicon, capacidad para ejecutar imágenes `linux/amd64` mediante emulación. El primer inicio será más lento.

Instalación oficial: [Docker Desktop](https://docs.docker.com/desktop/) para macOS o [Docker Engine](https://docs.docker.com/engine/install/) para Linux. Verificá con:

```bash
docker version
docker compose version
```

## Primer arranque

Desde la raíz del repositorio:

```bash
cp .env.example .env
```

Editá `.env` y cambiá al menos `MYSQL_PASSWORD` y `MYSQL_ROOT_PASSWORD`. Los nombres de base y usuario solo pueden contener letras, números y guion bajo. Luego:

```bash
docker compose up -d --build
docker compose ps
docker compose logs -f freepbx
```

El primer arranque instala FreePBX y puede tardar varios minutos, especialmente en un Mac ARM. Esperá a que `freepbx` figure como `healthy`. Abrí:

- HTTP: <http://localhost:8080>
- HTTPS: <https://localhost:8443> (el navegador puede advertir sobre el certificado local)

La primera visita solicita crear la cuenta administradora de FreePBX.

Los scripts equivalentes son:

```bash
./scripts/start.sh
./scripts/stop.sh
./scripts/restart.sh
./scripts/logs.sh
./scripts/logs.sh freepbx
./scripts/shell.sh
./scripts/configure-network.sh
```

`stop.sh` conserva los datos. **No ejecutes `docker compose down -v` salvo que quieras borrar definitivamente bases, configuración, grabaciones y voicemail.**

## Puertos

| Variable | Valor inicial | Protocolo | Uso |
|---|---:|---|---|
| `FREEPBX_HTTP_PORT` | 8080 | TCP | Interfaz web HTTP |
| `FREEPBX_HTTPS_PORT` | 8443 | TCP | Interfaz web HTTPS |
| `PJSIP_PORT` | 5060 | UDP y TCP | Registro y señalización PJSIP |
| `RTP_PORT_START` – `RTP_PORT_END` | 10000–10100 | UDP | Audio RTP del laboratorio |

No se publica 3306 (MariaDB). Tampoco se publica 5160 porque el MVP usa PJSIP, no el antiguo `chan_sip`. Un rango RTP corto reduce el costo de publicación de puertos en Docker Desktop y alcanza para el laboratorio; debe coincidir con el configurado en FreePBX.

## Persistencia

Docker crea tres volúmenes nombrados:

- `mariadb_data`: bases `asterisk` y `asteriskcdrdb`.
- `freepbx_etc`: configuración de FreePBX/Asterisk y servicios bajo `/etc`.
- `freepbx_var`: interfaz y módulos web, librerías de Asterisk, voicemail, grabaciones y logs bajo `/var`.

Se mantienen `/etc` y `/var` completos porque la imagen comunitaria instala FreePBX en el primer arranque y distribuye su estado entre esos árboles. Montajes más pequeños perderían archivos creados por el instalador al recrear el contenedor. No edites directamente archivos generados (`extensions_additional.conf`, `pjsip.endpoint.conf`, etc.); FreePBX es la fuente de verdad. Para personalizaciones avanzadas usá la GUI o archivos `*_custom.conf` soportados.

Inspección de volúmenes:

```bash
docker volume ls | grep freepbx-docker
docker volume inspect freepbx-docker_mariadb_data
```

## Configurar SIP, RTP y NAT

Antes de registrar softphones, averiguá la IP LAN actual del host. En macOS suele aparecer en Ajustes del Sistema > Red; en Linux podés usar `ip route get 1.1.1.1`. Guardala como `FREEPBX_HOST_ADDRESS` en `.env`. `FREEPBX_DOCKER_SUBNET` fija la red privada del Compose y `FREEPBX_LOCAL_NET` debe tener el mismo valor.

En FreePBX abrí **Settings > Asterisk SIP Settings**:

1. En la configuración general de NAT, establecé **External Address** en la IP LAN del host, por ejemplo `192.168.1.50`. En este laboratorio esa es la dirección alcanzable que Asterisk debe anunciar a dispositivos fuera de Docker.
2. En **Local Networks**, agregá la red interna definida por `FREEPBX_LOCAL_NET`, inicialmente `172.30.0.0/24`. No agregues la LAN física en este modo: los equipos de la LAN deben tratarse como externos al bridge para que Asterisk sustituya su IP interna por la IP del host en SIP/SDP.
3. En **RTP Settings**, configurá inicio `10000` y fin `10100`, o los mismos valores definidos en `.env`.
4. Confirmá que PJSIP escucha en UDP 5060; habilitá transporte TCP solo si lo necesitás.
5. Enviá los cambios con **Submit** y **Apply Config**.

Como alternativa reproducible, después de actualizar esos valores en `.env` ejecutá `./scripts/configure-network.sh`. El script usa el objeto de configuración del módulo SIP Settings y `fwconsole reload`; no edita los archivos generados.

No se editan directamente archivos generados. Esos valores deben quedar administrados por FreePBX y actualizarse si cambia la IP o la red del host.

En macOS los softphones deben apuntar a la IP LAN del Mac, no a la IP interna del contenedor ni a `host.docker.internal`. Docker Desktop hace NAT para los puertos publicados. En Linux también se usa la IP LAN del host. Permití UDP 5060 y el rango RTP en el firewall local. Si hay registro pero no audio, casi siempre existe una discrepancia entre la IP anunciada, `Local Networks`, el rango RTP de la GUI y el rango publicado por Compose.

## Crear dos extensiones y probar una llamada

1. Abrí **Applications > Extensions > Add New PJSIP Extension**.
2. Creá la extensión `1001`, asignale un nombre y una contraseña SIP fuerte en **Secret**.
3. Repetí para `1002` y aplicá la configuración.
4. Configurá dos softphones (por ejemplo Linphone o Zoiper):
   - servidor/dominio: IP LAN del host;
   - puerto: valor de `PJSIP_PORT` (5060 inicialmente);
   - transporte: UDP;
   - usuario/auth ID: `1001` o `1002`;
   - contraseña: el secret de esa extensión.
5. Confirmá los registros y llamá a `1002` desde `1001`.

Para ver los endpoints y contactos:

```bash
docker compose exec freepbx asterisk -rx "pjsip show endpoints"
docker compose exec freepbx asterisk -rx "pjsip show contacts"
```

## Logs y diagnóstico

```bash
docker compose ps
docker compose logs -f
docker compose logs -f freepbx
docker compose logs -f mariadb
docker compose exec freepbx bash
docker compose exec freepbx asterisk -rvvvvv
docker compose exec freepbx fwconsole --version
docker compose exec freepbx fwconsole reload
```

Dentro de la consola de Asterisk son útiles `pjsip show endpoints`, `pjsip show contacts`, `rtp set debug on` y `core set verbose 5`. Salí con `exit`.

## Problemas comunes

- **`freepbx` sigue en `health: starting`:** el primer install puede tardar. Revisá `docker compose logs -f freepbx` y que MariaDB esté `healthy`.
- **Mac ARM muy lento o error de plataforma:** la imagen solo es amd64. Confirmá `FREEPBX_PLATFORM=linux/amd64` y que Docker Desktop permita emulación. Para uso continuo, un host/VM Debian amd64 será más eficiente.
- **El softphone no registra:** usá la IP LAN del host, comprobá usuario/secret, UDP 5060 y el firewall. No uses la IP `172.x` de Docker.
- **Hay llamada pero no audio:** revisá NAT, Local Networks y que FreePBX y `.env` usen exactamente el mismo rango RTP.
- **Puerto ocupado:** cambiá el puerto del lado host en `.env`; si cambiás PJSIP, indicá ese mismo puerto al softphone.
- **Cambiaste credenciales después del primer inicio:** MariaDB solo aplica sus variables al crear un volumen vacío. Cambiá las credenciales dentro de MariaDB o reiniciá el laboratorio borrando volúmenes, aceptando perder todos los datos.
- **Estado de instalación parcial:** conservá los logs antes de actuar. Para un laboratorio descartable, `docker compose down -v` reinicia desde cero y elimina todo el estado.

## Seguridad y alcance

Este proyecto no incluye SBC, alta disponibilidad, Kubernetes, monitoreo, hardening ni una estrategia de backups externa. Los puertos quedan publicados en todas las interfaces del host para permitir softphones de la LAN. Usá contraseñas SIP fuertes, no reenvíes estos puertos desde el router y no expongas este entorno a Internet. Para producción, usá una instalación oficialmente soportada, controles de red, TLS, backups, actualizaciones y monitoreo adecuados.
