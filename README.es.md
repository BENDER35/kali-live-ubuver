<p align="center">
  <img src="./docs/assets/kali-logo.svg" alt="Kali Linux" width="420">
</p>

<h1 align="center">Kali-Live Build-Script</h1>

<p align="center"><em>Constructor de imágenes ISO live de Kali Linux, mediante <code>live-build</code>.</em></p>

Estos son los mismos [build-scripts](https://gitlab.com/kalilinux/build-scripts) que usa el [equipo de Kali](https://www.kali.org/) para generar las imágenes base oficiales de Kali Linux, disponibles en [kali.org/get-kali/](https://www.kali.org/get-kali/), **adaptados para que también funcionen en hosts Ubuntu y basados en Debian**.

Estas imágenes se pueden usar para arrancar Kali en modo live, desde un CD/DVD/Blu-ray/USB/sdCard, así como para ofrecer una instalación básica. Para más personalización durante la instalación, consulta [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer):
- [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer) usa [Simple-CDD](https://wiki.debian.org/Simple-CDD) _(que es un envoltorio de [debian-cd](https://wiki.debian.org/debian-cd))_
- [kali-live](https://gitlab.com/kalilinux/build-scripts/kali-live) usa [live-build](https://live-team.pages.debian.net/live-manual/html/live-manual/index.en.html)

Para más información, consulta: [kali.org/docs/development/live-build-a-custom-kali-iso/](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/), [kali.org/docs/development/generate-updated-kali-iso/](https://www.kali.org/docs/development/generate-updated-kali-iso/) así como [kali.org/docs/development/dojo-mastering-live-build/](https://www.kali.org/docs/development/dojo-mastering-live-build/).

_¡Construye [tu Kali](https://www.kali.org/docs/introduction/kali-linux-image-overview/), hoy!_

> **Idiomas / Languages**
> - Español (este archivo) - [English](./README.md)
> - Cómo funciona / How it works: [Español](./docs/HOW-IT-WORKS.es.md) - [English](./docs/HOW-IT-WORKS.md)

## Sistemas Anfitriones Soportados

El script de compilación se puede ejecutar en:

| SO anfitrión | Estado | Notas |
|--------------|--------|-------|
| **Kali Linux** | ✅ Totalmente soportado | La implementación de referencia, usada por el equipo de Kali |
| **Debian** (bookworm, trixie) | ✅ Soportado | Usa el fork `live-build` de Kali _(o el de la distribución, con `--distro-live-build`)_ |
| **Ubuntu** (22.04 LTS y posteriores) | ✅ Soportado | Usa el fork `live-build` de Kali _(o el de la distribución, con `--distro-live-build`)_ |
| **Derivadas de Debian/Ubuntu** (Parrot, Devuan, ...) | ⚠️ Mejor esfuerzo | Detectadas mediante `ID_LIKE` |
| Otras distribuciones Linux | ❌ No soportado | `live-build` y `debootstrap` están centrados en Debian |

_En todos esos hosts se construyen imágenes de Kali. La distribución anfitriona solo aporta las herramientas._

Existen tres generaciones de `live-build` en circulación, y usan nombres de opciones distintos. Este repositorio detecta, en tiempo de ejecución, qué soporta el `live-build` instalado, y se adapta en consecuencia:

| `live-build` | Versión | Usado por |
|--------------|---------|-----------|
| El fork de Kali | `1:20250814+kali2` y posteriores | Kali Linux, y cualquier host que use el repositorio de Kali |
| Upstream, generación antigua | `20230502` y posteriores | Debian bookworm, Debian trixie |
| Upstream, generación 2025+ | `20250505` y posteriores | Debian sid, Ubuntu 25.10 y posteriores |

> **CONSEJO**
> Para obtener resultados idénticos byte a byte a una imagen construida en Kali, instala el fork `live-build` de Kali en tu host Ubuntu/Debian. `./install-deps.sh` lo hace por ti.

## Requisitos Previos

_Recomendamos compilar en un host basado en Linux, que coincida con la arquitectura deseada._

Hay varias formas de preparar el entorno para usar el build-script de kali-live. Puedes elegir entre:

- `build.sh` - [Compilar directamente en tu máquina](#compilar-desde-el-host)
- `build-in-container.sh` - [Compilar desde dentro de un contenedor](#compilar-desde-dentro-de-un-contenedor) _(como Docker o Podman)_ <!-- Should be able to use other alts, but they are untested -->

Para que `build.sh` funcione, **necesita privilegios de superusuario** (p. ej. `sudo` o un contenedor rootful). Sin embargo, no hace falta KVM.

- - -

Primero instala git, y asegúrate de que el repositorio está clonado localmente:

```console
$ sudo apt-get install --no-install-recommends \
    git ca-certificates
$ git clone https://gitlab.com/essential_repos/kali-live-ubuver.git
$ cd ./kali-live-ubuver/
```

### Configuración Automática (recomendado)

En **Kali Linux, Debian y Ubuntu**, un solo comando instala todo lo que este repositorio necesita:

```console
$ sudo ./install-deps.sh
```

Hará lo siguiente:

- instalará las dependencias de compilación (`live-build`, `debootstrap`, `apt-utils`, `squashfs-tools`, `dosfstools`, `mtools`, `syslinux`, `grub-*`, `qemu-user-binfmt`, ...),
- instalará el keyring del archivo de Kali (necesario para `debootstrap`, para verificar los repositorios de Kali),
- instalará el fork `live-build` de Kali, añadiendo el repositorio de Kali (con pin, para que nunca se adueñe de los paquetes de tu sistema).

> **NOTA**
> El repositorio de Kali se añade con una prioridad de pin de `100`, para que sus paquetes nunca sustituyan a los de tu distribución. `live-build` es la única excepción: tiene prioridad `1001`, porque el fork de Kali es la implementación de referencia para este repositorio.
> El pin se escribe _antes_ de instalar ningún paquete; de lo contrario, APT elegiría la versión de Kali de las dependencias de compilación (p. ej. `grub-efi-amd64-bin`), que entran en conflicto con las de la distribución.

Opciones disponibles:

```console
$ sudo ./install-deps.sh --distro-live-build   # Usar el live-build de la distribución, en lugar del fork de Kali
$ sudo ./install-deps.sh --update              # Ejecutar "apt-get update" antes de instalar
$ ./install-deps.sh --help                    # Mostrar la ayuda
```

Una vez instalado, puedes comprobar que todo está en su sitio:

```console
$ ./build.sh --check
┏━━(Kali Live image)
┃  * Building a Kali Linux Live image for amd64 architecture
┃ # System:
┃  * Build environment is host (bare metal)
┃  * Host architecture is amd64
┃  * Host OS           : Ubuntu 26.04.1 LTS (Resolute Raccoon)
┃  * live-build        : 3.0~a57-1ubuntu54 (modern)
┃ ...
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

 * Host setup looks good - Ubuntu 26.04.1 LTS (Resolute Raccoon), live-build 3.0~a57-1ubuntu54 (modern)
```

### Compilar Desde El Host (Kali)

Para compilar directamente en tu host, con `build.sh`, instala las dependencias de compilación:

```console
$ sudo apt-get install --no-install-recommends \
    live-build \
    apt-utils \
    qemu-user-binfmt
```
<!-- This should match what is in: [Dockerfile](./Dockerfile) & [kali.org/docs/development/live-build-a-custom-kali-iso/](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/)
     ...with the exception of `qemu-user-binfmt` as it is a HOST requirement, not a container one.
     Other build-scripts install qemu-user-binfmt in their ./Dockerfiles, because their ./build.sh copies the interpreter into the rootfs it ships: find_qemu_static(): $ cp -v ${_qemu} ${SCRATCHPAD_DIR}
-->

_NOTA: Dependiendo de la antigüedad de la versión del SO, puede que necesites usar `qemu-user-static` (legacy) en lugar de `qemu-user-binfmt` (modern/current/up-to-date)._

_NOTA: `qemu-user-static`/`qemu-user-binfmt` solo es necesario si compilas para otra arquitectura (p. ej. host amd64, imagen arm64)._
<!-- > chroot: failed to run command '/bin/true': Exec format error   (debootstrap.log) -->

- - -

Ahora ya puedes usar `./build.sh`, que construirá una ISO live de Kali directamente en tu máquina.

### Compilar Desde El Host (basado en Debian, no-Kali)

Si NO usas Kali como SO base, necesitarás instalar el `kali-archive-keyring` de Kali así como el propio `live-build`, para poder descargar los paquetes de Kali.
La forma más rápida de hacerlo es `./install-deps.sh` (ver [Configuración Automática](#configuración-automática-recomendado)), que se encarga de todo, incluyendo añadir el repositorio de Kali.

<details>
<summary>Configuración manual</summary>

Podemos instalar primero las dependencias de `live-build`, antes de traer los paquetes (forkeados) de Kali.

```console
$ sudo apt-get install --no-install-recommends \
    debootstrap cpio apt-utils
```
<!-- Alt: $ sudo apt-get satisfy --no-install-recommends live-build -->

- - -

Ahora los paquetes externos:

```console
$ sudo apt-get install --no-install-recommends \
    wget ca-certificates
$ wget https://http.kali.org/pool/main/k/kali-archive-keyring/kali-archive-keyring_20YY.X_all.deb
$ sudo apt-get install ./kali-archive-keyring_*_all.deb
$
$ wget https://http.kali.org/kali/pool/main/l/live-build/live-build_xxx%2Bkalix_all.deb
$ sudo apt-get install ./live-build_*_all.deb
```
<!-- Alt: $ dpkg -i ./kali-archive-keyring_20YY.X_all.deb
          $ dpkg -i ./live-build_xxx%2Bkalix_all.deb -->

_NOTA: Sustituye `20YY.X` por los valores mostrados [aquí, en `kali-archive-keyring`](https://http.kali.org/pool/main/k/kali-archive-keyring/)._

_NOTA: Sustituye `live-build_xxx%2Bkalix_all.deb` por los valores mostrados [aquí, en el fork de live-build de Kali](https://http.kali.org/kali/pool/main/l/live-build/)._

</details>

- - -

Alternativamente, puedes usar el paquete `live-build` que provides tu propia distribución:

```console
$ sudo apt-get install --no-install-recommends \
    live-build
```

El script de compilación se adaptará entonces a él (ver [Sistemas Anfitriones Soportados](#sistemas-anfitriones-soportados)). Ten en cuenta que la generación 2025+ de `live-build` no conoce el tema GRUB de Kali, por lo que la imagen resultante arrancará con el tema por defecto.

- - -

Ahora ya puedes seguir [Compilar Desde El Host (Kali)](#compilar-desde-el-host-kali) para instalar las dependencias de compilación.

### Compilar Desde Dentro De Un Contenedor

_Omitiremos la configuración del software de contenedores._

Si prefieres compilar desde dentro de un contenedor, necesitas instalar y configurar `docker` o `podman` en tu máquina.

- `docker` requiere que el usuario pertenezca al grupo de Docker, o usar la cuenta root (p. ej. `$ sudo ./build-in-container.sh`).
- `podman` ha sido probado en modo rootful (p. ej. `$ sudo ./build-in-container.sh`). Si se ejecuta sin root, `build-in-container.sh` intentará elevarse con `sudo`, ver [Limitaciones Conocidas](#limitaciones-conocidas). <!-- lb mounts a fresh sysfs (${PWD}/chroot/sys), which clashes with --network host -->

**Docker rootless** necesita un contenedor privilegiado para montar el `sysfs` del chroot. `build-in-container.sh` lo detecta y añade `--privileged` automáticamente _(el contenedor sigue confinado por el espacio de nombres de usuario de rootless)_. También puedes pedirlo explícitamente:

```console
$ ./build-in-container.sh --privileged [...]
```

- - -

`build-in-container.sh` es un envoltorio sobre `build.sh`. Detecta qué motor de contenedores OCI-compatible usar, se encarga de crear la [imagen de contenedor](./Dockerfile) si falta, y luego arranca el contenedor para realizar la compilación desde dentro.

Tienes tres formas de proporcionar la imagen del contenedor:

```console
$ # Opción #1 - Compilación automática (recomendado)
$ ./build-in-container.sh
$ ./build-in-container.sh --force   # Si necesitas reconstruir la imagen desde cero
$
$
$
$ # Opción #2 - Compilación manual
$ docker build -t kali-build/kali-live .
$ # ...O...
$ podman build -t kali-build/kali-live .
$
$
$
$ # Opción #3 - Usar la pregenerada
$ docker pull registry.gitlab.com/kalilinux/build-scripts/kali-live:latest
$ docker tag registry.gitlab.com/kalilinux/build-scripts/kali-live:latest kali-build/kali-live
$ # ...O...
$ podman pull registry.gitlab.com/kalilinux/build-scripts/kali-live:latest
$ podman tag registry.gitlab.com/kalilinux/build-scripts/kali-live:latest kali-build/kali-live
$
$ # ...y luego apunta la compilación a ella:
$ ./build-in-container.sh                                                                      # Construida localmente (automática o manual)
$ IMAGE=registry.gitlab.com/kalilinux/build-scripts/kali-live:latest ./build-in-container.sh   # Pregenerada
```

- - -

La imagen del contenedor está basada en Debian, pero puede estar basada en cualquier imagen de Debian o Ubuntu, usando el argumento de compilación `BASE_IMAGE`:

```console
$ docker build --build-arg BASE_IMAGE=docker.io/ubuntu:24.04 -t kali-build/kali-live .
```

- - -

Si tienes instalados `docker` y `podman`, `build-in-container.sh` usará `podman` por defecto. Para cambiarlo, antepon `CONTAINER=docker` a `./build-in-container.sh`:

```console
$ CONTAINER=docker ./build-in-container.sh [...]
```

- - -

Ahora ya puedes usar `./build-in-container.sh` (en lugar de `./build.sh`), para construir una imagen.

## Ayuda

```console
$ ./build.sh --help
Usage: build.sh [OPTIONS]

Build a Kali Linux Live image.

Build options:
  -a, --arch ARCH              Build an image for this architecture (default: amd64)
                               Supported: amd64 arm64 armhf
  -b, --branch BRANCH          Kali branch used to build the image (default: kali-rolling)
                               Supported: kali-rolling kali-dev kali-last-snapshot
  -k, --keep                   Keep intermediary build artifacts
  -m, --mirror URL             Mirror used to build the image (default: http://http.kali.org/kali)
  -o, --output DIR             Output directory (default: /home/kali/kali-live/output)
  -v, --variant VARIANT        Variant of image to build (default: default)
                               Supported: default e17 everything gnome i3 kde large light lxde mate minimal xfce xfce-everything xfce-large xfce-light
  -x, --version VERSION        What to name the image release as (default: rolling)
  -h, --help                   Show this help and exit

Live options:
  -H, --hostname HOSTNAME      Set system host name (default: kali)
  -P, --packages PKGS          Install extra packages (comma/space separated list)

Host options:
      --check                  Only check the host setup, do not build anything
      --install-deps           Install the build dependencies on this host, then exit

Apt caching proxy:
  Auto-detected: localhost:3142 (apt-cacher-ng), localhost:8000 (squid-deb-proxy).
  If detected and http_proxy is not set, http_proxy is exported automatically.

Supported environment variables:
  http_proxy  HTTP proxy URL, see README.md for details
  DEBUG       Print extra debug output
  Any --flag value can be pre-set via its env var (e.g. ARCH, BUILD_MIRROR, OUT_DIR)

Examples:
  build.sh
  build.sh --branch kali-rolling
  build.sh -b kali-dev -v gnome -a arm64
  build.sh --check
```

_NOTA: Tres flags no comparten el nombre de su variable: `--mirror` es `BUILD_MIRROR`, `--hostname` es `KALI_HOSTNAME` (bash ya define `HOSTNAME`) y `--output` es `OUT_DIR`. Todos los demás flags son su propio nombre, en mayúsculas (p. ej. `--branch` es `BRANCH`)._

<!-- _NOTE: Setting a "--flag" value as an environment variable only really works on the host (e.g. `./build.sh`). `build-in-container.sh` passes `OUT_DIR` through, plus its own `HOST_UID`/`HOST_GID`; every other variable you set is dropped._ -->

Para más información y/o ejemplos, consulta:

- [kali.org/docs/development/live-build-a-custom-kali-iso/](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/)
- [kali.org/docs/development/generate-updated-kali-iso/](https://www.kali.org/docs/development/generate-updated-kali-iso/)
- [kali.org/docs/development/dojo-mastering-live-build/](https://www.kali.org/docs/development/dojo-mastering-live-build/)
- [live-build-config-examples](https://gitlab.com/kalilinux/recipes/live-build-config-examples)
- [kali-preseed-examples](https://gitlab.com/kalilinux/recipes/kali-preseed-examples)
- [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer)

## Compilación + Valores Personalizados

Usa `build.sh` o `build-in-container.sh`, a tu preferencia.
A partir de aquí usaremos `build.sh` por brevedad.

Las opciones por defecto construirán una imagen de [Kali rolling](https://www.kali.org/docs/general-use/kali-branches/), usando la [variante Xfce](https://www.kali.org/docs/general-use/switching-desktop-environments/), para arquitectura AMD64:

```console
$ sudo ./build.sh
┏━━(Kali Live image)
┃  * Building a Kali Linux Live image for amd64 architecture
┃ # System:
┃  * Build environment is host (bare metal)
┃  * Host architecture is amd64
┃  * Host OS           : Ubuntu 26.04.1 LTS (Resolute Raccoon)
┃  * live-build        : 3.0~a57-1ubuntu54 (modern)
┃ # Build:
┃  * Branch              : kali-rolling
┃  * Build mirror        : http://http.kali.org/kali/
┃  * Keep temporary files: false
┃  * Output              : /home/kali/kali-live/output/kali-linux-rolling-live-amd64-<kali-version>.iso
┃  * Variant             : default
┃  * Version             : rolling
┃ # Live:
┃  * Additional packages :
┃  * Hostname            : kali
┃ # Proxy configuration:
┃  * No apt caching proxy detected
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
[...]
```

- - -

Ahora, vamos a compilarla desde la [última versión estable (last snapshot)](https://www.kali.org/docs/general-use/kali-branches/) de Kali (`-b`/`--branch`), usando GNOME como entorno de escritorio (`-v`/`--variant`), y con un hostname personalizado (`-H`/`--hostname`) y paquetes extra instalados.
Podemos instalar paquetes adicionales con la opción `-P`/`--packages`, además de los que la variante trae de serie: usar la opción varias veces (p. ej. `-P pkg1 -P pkg2 ...`), o dar un valor separado por comas o espacios (p. ej. `-P "pkg1,pkg2, pkg3 pkg4"`), o una mezcla de ambas:

```console
$ sudo ./build.sh -b kali-last-snapshot -v gnome -H kali-gnome -P metasploit-framework,nmap
```

- - -

Si queremos una imagen muy ligera, sin entorno de escritorio y sin el conjunto de herramientas por defecto (`-v`/`--variant`), nombrar nosotros mismos esta release (`-x`/`--version`), conservar los artefactos intermedios de compilación (`-k`/`--keep`), descargar desde un [espejo de Kali](https://www.kali.org/docs/community/kali-linux-mirrors/) concreto con `-m`/`--mirror`, así como una salida más verbosa (`DEBUG=1`):

```console
$ sudo DEBUG=1 ./build.sh --variant minimal --version custom --keep --mirror http://kali.download/kali
```

## Configuración de Proxy de Caché

Cuando se compilan imágenes del sistema, es útil tener un mecanismo de caché para no volver a descargar todos los paquetes de Internet una y otra vez.
Para ello, el script intenta detectar proxies de caché conocidos que puedan estar corriendo en el host local. Primero consulta la configuración local de APT `Acquire::http::Proxy`. Si no está definido, luego intenta detectar `apt-cacher-ng` y `squid-deb-proxy` comprobando si hay un servicio escuchando en su puerto por defecto. Este mecanismo no funciona con `approx` (un proxy de caché APT muy conocido), porque se arranca bajo demanda.

_NOTE: Esta detección solo se ejecuta cuando se usa el espejo por defecto. Si pasas tu propio valor `-m/--mirror`, la detección se omite._

Para sobrescribir esta detección, puedes exportar tú mismo la variable de entorno `http_proxy`.
Por ejemplo, si quieres usar un proxy que corre en tu máquina en el puerto `9876`, usa: `export http_proxy=http://127.0.0.1:9876`.
Si quieres asegurarte de que no se usa ningún proxy, usa: `$ http_proxy= ./build.sh`.

Alternativamente, puedes montar un [espejo local de Kali](https://www.kali.org/docs/community/setting-up-a-kali-linux-mirror/).

## Desplegar la Imagen Live

La `.iso` resultante es una imagen híbrida <!-- except armhf, thats img -->: se puede escribir en una unidad USB/sdCard, o grabarse en un CD/DVD/Blu-ray, para arrancar Kali Linux en modo live. Desde dentro de la sesión live, también es posible instalar Kali en disco. Para más personalización durante esa instalación, ver [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer).

### Grabar en una unidad USB (dd)

```console
$ lsblk
$ sudo dd if=output/kali-linux-rolling-live-amd64-<kali-version>.iso of=/dev/<usb-drive> bs=4M status=progress oflag=sync
```

_NOTA: Asegúrate de usar tu dispositivo USB real, como `sdb` en lugar de `<usb-drive>`._

**PRECAUCIÓN: ¡Esto formateará la unidad USB y borrará todo su contenido!**

#### Desde Windows (balenaEtcher / Rufus)

Puedes usar [balenaEtcher](https://etcher.balena.io/) o [Rufus](https://rufus.ie/) para grabar la imagen en la unidad USB. Inicia la herramienta, selecciona el archivo de imagen, selecciona el destino (la unidad USB), y graba.

### Ejecutar en QEMU

Al ser una ISO híbrida, también se puede ejecutar directamente con QEMU:

```console
$ sudo apt-get install --no-install-recommends \
    qemu-system-x86
$ qemu-system-x86_64 \
    -cdrom output/kali-linux-rolling-live-amd64-<kali-version>.iso \
    -enable-kvm \
    -cpu host \
    -m 4096 \
    -smp cores=4
```

## Estructura

- `./build.sh` - el punto de entrada principal _(llama a `lb config`/`lb build` de `live-build`)_
- `./install-deps.sh` - instala las dependencias de compilación _(Kali, Debian, Ubuntu)_
- `./build-in-container.sh` - envuelve `./build.sh` dentro del entorno de contenedor _([`./Dockerfile`](./Dockerfile))_
- `./Dockerfile` - el contenedor auxiliar de compilación _(`live-build`/`apt-utils`)_
- `./auto/` - los scripts hook `config`/`clean` de `live-build`
- `./kali-config/` - el árbol de configuración de `live-build`: `common/` (compartido) más un directorio `variant-*/` por edición/escritorio
- `./docs/` - la documentación "cómo funciona" _([Español](./docs/HOW-IT-WORKS.es.md) / [English](./docs/HOW-IT-WORKS.md))_
- `./packaging/` - el empaquetado del paquete Debian (`deb`) y del archivo de código fuente (`zip`)

## Empaquetado

El propio repositorio se puede empaquetar, para distribuirlo:

```console
$ ./packaging/build-package.sh
```

Genera dos artefactos en `./output/packages/`:

- `kali-live-ubuver_<version>_all.deb` - un paquete Debian, que instala los build-scripts en `/usr/share/kali-live-ubuver/`, además de los envoltorios `kali-live-build` y `kali-live-install-deps` en `/usr/bin/`
- `kali-live-ubuver_<version>.zip` - un archivo de código fuente, con el repositorio completo

La versión por defecto es la del último tag de git:

```console
$ ./packaging/build-package.sh --version 1.0.0
$ ./packaging/build-package.sh --output-dir /tmp/packages
```

### Descargar un paquete publicado

Cada release se publica en la página de Releases de GitLab:

- <https://gitlab.com/essential_repos/kali-live-ubuver/-/releases>

Cada release incluye tres archivos:

| Archivo | Qué es |
|---------|--------|
| `kali-live-ubuver_<version>.zip` | El archivo fuente completo _(scripts, `auto/`, `kali-config/`, `docs/`, `packaging/`)_ |
| `kali-live-ubuver_<version>_all.deb` | El paquete Debian, con los envoltorios `kali-live-build` y `kali-live-install-deps` |
| `kali-live-ubuver_<version>_sha256sum.txt` | Las sumas de comprobación SHA256 de ambos archivos |

Los archivos se adjuntan con enlaces públicos de descarga, así que se pueden bajar sin cuenta de GitLab.
Como GitLab guarda cada archivo en su propia ruta, la forma más fiable de descargarlos es a través de la entrada de la release en la API (sustituye `2026.4` por la etiqueta que quieras):

```console
$ TAG=2026.4.2
$ curl -s "https://gitlab.com/api/v4/projects/essential_repos%2Fkali-live-ubuver/releases/${TAG}" \
    | python3 -c 'import sys, json; [print(l["url"]) for l in json.load(sys.stdin)["assets"]["links"]]' \
    | xargs -n1 wget -q
$ sha256sum -c kali-live-ubuver_${TAG}_sha256sum.txt
```

La propia página de la release lista los mismos enlaces, si prefieres hacer clic:

- <https://gitlab.com/essential_repos/kali-live-ubuver/-/releases>

## Resumen de CI

El pipeline [`./.gitlab-ci.yml`](./.gitlab-ci.yml):

- **`lint`** - `shellcheck`/`yamllint`/`hadolint` sobre los scripts y el Dockerfile
- **`build_push_container`** - construye el contenedor auxiliar de compilación ([`./Dockerfile`](./Dockerfile)) y lo [publica](https://gitlab.com/kalilinux/build-scripts/kali-live/container_registry)

## Limitaciones Conocidas

Hay algunas limitaciones conocidas al usar este build-script:

- [Docker rootless](https://docs.docker.com/engine/security/rootless/) no puede crear nodos de dispositivo (p. ej. `/dev/console`), y el kernel lo prohíbe dentro de un espacio de nombres de usuario. `build-in-container.sh` ejecuta esos contenedores con `--privileged` para que `live-build` pueda montar el `sysfs` del chroot, pero la etapa del Debian-Installer sigue sin poder ejecutarse. Usa un contenedor rootful o compila en el host para imágenes completas; la generación 2025+ de `live-build` desactiva esa etapa, así que las compilaciones solo-imagen sí pueden funcionar
- `podman` rootless requiere `sudo`, ver [Compilar Desde Dentro De Un Contenedor](#compilar-desde-dentro-de-un-contenedor)
- La generación 2025+ de `live-build` no soporta el tema GRUB de Kali, ni una distribución distinta para el chroot y la imagen distribuida _(ver [Sistemas Anfitriones Soportados](#sistemas-anfitriones-soportados))_
- La generación 2025+ de `live-build` construye el initramfs con `initramfs-tools`, en lugar del habitual `dracut` de Kali, porque insiste en instalar el paquete `live-boot` _(que entra en conflicto con `dracut`)_
- Algunas variantes (en especial las completas `default`/`lxde`/`xfce`) se comprimen en un `live/filesystem.squashfs` mayor de 4 GiB. `genisoimage` no puede representar esos archivos en una imagen ISO-9660 estándar, así que el script activa `-allow-limited-size` automáticamente. La ISO resultante sigue arrancando, pero no cumple estrictamente con ISO-9660 y algunas herramientas antiguas pueden rechazarla

_Si encuentras algo, [dínoslo](https://gitlab.com/essential_repos/kali-live-ubuver/-/work_items)!_
