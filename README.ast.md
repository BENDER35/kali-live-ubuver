<p align="center">
  <img src="./docs/assets/kali-logo.svg" alt="Kali Linux" width="420">
</p>

<h1 align="center">Kali-Live Build-Script</h1>

<p align="center"><em>Constructor d'imáxenes ISO live de Kali Linux, por mediación de <code>live-build</code>.</em></p>

Estos son los mesmos [build-scripts](https://gitlab.com/kalilinux/build-scripts) que l'[equipu de Kali](https://www.kali.org/) usa pa xenerar les imáxenes base oficiales de Kali Linux, que s'atopen en [kali.org/get-kali/](https://www.kali.org/get-kali/), **adaptaos pa funcionar tamién n'anfitriones Ubuntu y basaos en Debian**.

Estes imáxenes puen usarse pa arrancar Kali en mou live, dende un CD/DVD/Blu-ray/USB/sdCard, amás d'ufiertar una instalación básica. Pa una mayor personalización mientres la configuración, mira [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer):
- [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer) usa [Simple-CDD](https://wiki.debian.org/Simple-CDD) _(que ye un envoltoriu de [debian-cd](https://wiki.debian.org/debian-cd))_
- [kali-live](https://gitlab.com/kalilinux/build-scripts/kali-live) usa [live-build](https://live-team.pages.debian.net/live-manual/html/live-manual/index.en.html)

Pa más información, mira: [kali.org/docs/development/live-build-a-custom-kali-iso/](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/), [kali.org/docs/development/generate-updated-kali-iso/](https://www.kali.org/docs/development/generate-updated-kali-iso/) y tamién [kali.org/docs/development/dojo-mastering-live-build/](https://www.kali.org/docs/development/dojo-mastering-live-build/).

_¡Construyi [el to Kali](https://www.kali.org/docs/introduction/kali-linux-image-overview/), güei!_

> **Llingües**
> - Inglés (esti ficheru) - [Español](./README.es.md)
> - How it works / Cómo funciona: [English](./docs/HOW-IT-WORKS.md) - [Español](./docs/HOW-IT-WORKS.es.md)

## Sistemes anfitriones soportaos

El script de compilación pue executase en:

| Sistema operativu anfitrión | Estáu | Notes |
|---------|--------|-------|
| **Kali Linux** | ✅ Soportao dafechu | La implementación de referencia, usada pol equipu de Kali |
| **Debian** (bookworm, trixie) | ✅ Soportao | Usa'l fork de `live-build` de Kali _(o'l de la distribución, con `--distro-live-build`)_ |
| **Ubuntu** (22.04 LTS y posteriores) | ✅ Soportao | Usa'l fork de `live-build` de Kali _(o'l de la distribución, con `--distro-live-build`)_ |
| **Derivaes de Debian/Ubuntu** (Parrot, Devuan, ...) | ⚠️ Meyor esfuerciu | Detectaes por `ID_LIKE` |
| Otres distribuciones Linux | ❌ Non soportao | `live-build` y `debootstrap` tán centraos en Debian |

_Les imáxenes de Kali constrúyense en caún d'estos anfitriones. La distribución anfitriona apurre namái les ferramientes._

Hai dos generaciones de `live-build` en circulación, y usen nomes d'opciones distintos. Esti repositoriu detecta, en tiempu d'execución, qué soporta'l `live-build` instalao, y adáptase en consecuencia:

| `live-build` | Versión | Usao por |
|---------------|---------|---------|
| El fork de Kali | `1:20250814+kali2` y posteriores | Kali Linux, y cualquier anfitrión que use'l repositoriu de Kali |
| Upstream, xeneración heredada | `20230502` y posteriores | Debian bookworm, Debian trixie |
| Upstream, xeneración 2025+ | `20250505` y posteriores | Debian sid, Ubuntu 25.10 y posteriores |

> **CONSEYU**
> Pa llograr resultaos idénticos byte a byte a una imaxe construyida en Kali, instala'l fork `live-build` de Kali nel to anfitrión Ubuntu/Debian. `./install-deps.sh` fai eso por ti.

## Requisitos previos

_Recomendamos compilar nun anfitrión basáu en Linux, que coincida cola arquitectura deseyada._

Hai varies formes de preparar l'ambiente pa usar el build-script de kali-live. Pues escoyer ente:

- `build.sh` - [Compilar directamente na to máquina](#compilar-dende-lanfitrión-kali)
- `build-in-container.sh` - [Compilar dende dientro d'un contenedor](#compilar-dende-dientro-dun-contenedor) _(como Docker o Podman)_ <!-- Should be able to use other alts, but they are untested -->

Pa que `build.sh` funcione, **riquiere accesu de superusuariu** (p. ex. sudo o un contenedor con root). Sicasí, KVM nun fai falta.

- - -

Primero instala git, y asegúrate de que'l repositoriu ta clonao localmente:

```console
$ sudo apt-get install --no-install-recommends \
    git ca-certificates
$ git clone https://gitlab.com/essential_repos/kali-live-ubuver.git
$ cd ./kali-live-ubuver/
```

### Configuración automática (recomendada)

En **Kali Linux, Debian y Ubuntu**, un solu comandu instala tou lo que necesita esti repositoriu:

```console
$ sudo ./install-deps.sh
```

Va facer lo siguiente:

- instalar les dependencies de compilación (`live-build`, `debootstrap`, `apt-utils`, `squashfs-tools`, `dosfstools`, `mtools`, `syslinux`, `grub-*`, `qemu-user-binfmt`, ...),
- instalar el llaveru de claves del archivu de Kali (necesariu pa `debootstrap`, pa verificar los repositorios de Kali),
- instalar el fork `live-build` de Kali, añadiendo'l repositoriu de Kali (con pin, pa que nunca se dueñe de los paquetes del to sistema).

> **NOTA**
> El repositoriu de Kali añádese con una prioridá de pin de `100`, pa que los sos paquetes nunca sustituyan a los de la to distribución. `live-build` ye la única esceición: tien prioridá `1001`, porque'l fork de Kali ye la implementación de referencia pa esti repositoriu.
> El pin escríbese _enantes_ d'instalar nengún paquete; si non, APT escoyería la versión de Kali de les dependencies de compilación (p. ex. `grub-efi-amd64-bin`), que entren en conflictu coles de la distribución.

Opciones disponibles:

```console
$ sudo ./install-deps.sh --distro-live-build   # Use the distribution's live-build, instead of Kali's fork
$ sudo ./install-deps.sh --update              # Run "apt-get update" first
$ ./install-deps.sh --help                    # Show the help
```

Una vez instalau, puedes comprobar que tou ta nel so sitiu:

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

### Compilar dende l'anfitrión (Kali)

Pa compilar directamente nel to anfitrión, con `build.sh`, instala les dependencies de compilación:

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

_NOTA: Según la antigüedá de la versión del SO, pue que precises usar `qemu-user-static` (heredáu) en llugar de `qemu-user-binfmt` (modernu/actual/actualizáu)._

_NOTA: `qemu-user-static`/`qemu-user-binfmt` namái ye necesariu si compiles pa otra arquitectura (p. ex. anfitrión amd64, imaxe arm64)._
<!-- > chroot: failed to run command '/bin/true': Exec format error   (debootstrap.log) -->

- - -

Ahora yá puedes usar `./build.sh`, que va construyir una ISO live de Kali directamente na to máquina.

### Compilar dende l'anfitrión (basaos en Debian, non Kali)

Si NON usas Kali como SO base, precisarás instalar el `kali-archive-keyring` de Kali, amás del propiu `live-build`, pa poder baxar los paquetes de Kali.
La vía más rápida ye `./install-deps.sh` (mira [Configuración automática](#configuración-automática-recomendada)), que s'encarga de too, incluyíu añedir el repositoriu de Kali.

<details>
<summary>Configuración manual</summary>

Podemos instalar primero les dependencies de `live-build`, enantes de baxar los paquetes del fork de Kali.

```console
$ sudo apt-get install --no-install-recommends \
    debootstrap cpio apt-utils
```
<!-- Alt: $ sudo apt-get satisfy --no-install-recommends live-build -->

- - -

Ahora los paquetes esternos:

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

_NOTA: Sustitúi `20YY.X` polos valores amosaos [equí, en `kali-archive-keyring`](https://http.kali.org/pool/main/k/kali-archive-keyring/)._

_NOTA: Sustitúi `live-build_xxx%2Bkalix_all.deb` polos valores amosaos [equí, nel fork de live-build de Kali](https://http.kali.org/kali/pool/main/l/live-build/)._

</details>

- - -

Como alternativa, puedes usar el paquete `live-build` qu'apurre la to propia distribución:

```console
$ sudo apt-get install --no-install-recommends \
    live-build
```

El script de compilación adáptase entós a él (mira [Sistemes anfitriones soportaos](#sistemes-anfitriones-soportaos)). Ten en cuenta que la generación 2025+ de `live-build` nun conoz el tema GRUB de Kali, polo que la imaxe resultante arranca col tema por defectu.

- - -

Ahora yá puedes siguir [Compilar dende l'anfitrión (Kali)](#compilar-dende-lanfitrión-kali) pa instalar les dependencies de compilación.

### Compilar dende dientro d'un contenedor

_Vamos saltanos la configuración del software de contenedores._

Si prefieres compilar dende dientro d'un contenedor, precisas instalar y configurar `docker` o `podman` na to máquina.

- `docker` rique que l'usuariu se añada al grupu de Docker, o usar la cuenta root (p. ex. `$ sudo ./build-in-container.sh`).
- `podman` probóse con root (p. ex. `$ sudo ./build-in-container.sh`). Si s'executa ensin root, `build-in-container.sh` va intentar elevar se con `sudo`, mira [Limitaciones conocíes](#limitaciones-conocíes). <!-- lb mounts a fresh sysfs (${PWD}/chroot/sys), which clashes with --network host -->

**Docker rootless** precisa un contenedor privilegiáu pa montar el `sysfs` del chroot. `build-in-container.sh` detéctalo y añade `--privileged` automáticamente _(el contenedor sigue confináu pol espaciu de nomes d'usuariu de rootless)_. Tamién pues pidilo explícitamente:

```console
$ ./build-in-container.sh --privileged [...]
```

- - -

`build-in-container.sh` ye un envoltoriu sobre `build.sh`. Detecta qué motor de contenedores compatible con OCI usar, encárgase de crear la [imaxe del contenedor](./Dockerfile) si falta, y arranca'l contenedor pa facer la compilación dende dientro.

Tienes tres formes d'apurrir la imaxe del contenedor:

```console
$ # Option #1 - Automated build (recommended)
$ ./build-in-container.sh
$ ./build-in-container.sh --force   # If you need to rebuild the image from scratch
$
$
$
$ # Option #2 - Manual build
$ docker build -t kali-build/kali-live .
$ # ...OR...
$ podman build -t kali-build/kali-live .
$
$
$
$ # Option #3 - Use the pre-generated
$ docker pull registry.gitlab.com/kalilinux/build-scripts/kali-live:latest
$ docker tag registry.gitlab.com/kalilinux/build-scripts/kali-live:latest kali-build/kali-live
$ # ...OR...
$ podman pull registry.gitlab.com/kalilinux/build-scripts/kali-live:latest
$ podman tag registry.gitlab.com/kalilinux/build-scripts/kali-live:latest kali-build/kali-live
$
$ # ...then point the build at it:
$ ./build-in-container.sh                                                                      # Locally built (automated or manual)
$ IMAGE=registry.gitlab.com/kalilinux/build-scripts/kali-live:latest ./build-in-container.sh   # Pre-generated
```

- - -

La imaxe del contenedor ta basada en Debian, pero pue basase en cualquier imaxe de Debian o Ubuntu, usando l'argumentu de compilación `BASE_IMAGE`:

```console
$ docker build --build-arg BASE_IMAGE=docker.io/ubuntu:24.04 -t kali-build/kali-live .
```

- - -

Si tienes instalaos `docker` y `podman`, `build-in-container.sh` va usar `podman` por defectu. Pa cambiar esto, antepón `CONTAINER=docker` a `./build-in-container.sh`:

```console
$ CONTAINER=docker ./build-in-container.sh [...]
```

- - -

Ahora yá puedes usar `./build-in-container.sh` (en llugar de `./build.sh`) pa construyir una imaxe.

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

_NOTA: Trés flags nun comparten el nome de la so variable: `--mirror` ye `BUILD_MIRROR`, `--hostname` ye `KALI_HOSTNAME` (bash yá define `HOSTNAME`) y `--output` ye `OUT_DIR`. Toos los demás flags son el so propiu nome, en mayúscules (p. ex. `--branch` ye `BRANCH`)._

<!-- _NOTE: Setting a "--flag" value as an environment variable only really works on the host (e.g. `./build.sh`). `build-in-container.sh` passes `OUT_DIR` through, plus its own `HOST_UID`/`HOST_GID`; every other variable you set is dropped._ -->

Pa más información y/o exemplos, mira:

- [kali.org/docs/development/live-build-a-custom-kali-iso/](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/)
- [kali.org/docs/development/generate-updated-kali-iso/](https://www.kali.org/docs/development/generate-updated-kali-iso/)
- [kali.org/docs/development/dojo-mastering-live-build/](https://www.kali.org/docs/development/dojo-mastering-live-build/)
- [live-build-config-examples](https://gitlab.com/kalilinux/recipes/live-build-config-examples)
- [kali-preseed-examples](https://gitlab.com/kalilinux/recipes/kali-preseed-examples)
- [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer)

## Compilación + valores personalizaos

Usa `build.sh` o `build-in-container.sh`, a to gustu.
D'equí pa adelante usaremos `build.sh` por brevedá.

Les opciones por defectu construyirán una imaxe de [Kali rolling](https://www.kali.org/docs/general-use/kali-branches/), usando la [variante Xfce](https://www.kali.org/docs/general-use/switching-desktop-environments/), pa la arquitectura AMD64:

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

Ahora vamos construyila dende la [última versión estable (last snapshot)](https://www.kali.org/docs/general-use/kali-branches/) de Kali (`-b`/`--branch`), usando GNOME como entornu d'escritoriu (`-v`/`--variant`), y con un hostname personalizao (`-H`/`--hostname`) y paquetes extra instalaos.
Podemos instalar paquetes adicionales cola opción `-P`/`--packages`, amás de lo que la variante trai de serie: usar la opción varies vegaes (p. ex. `-P pkg1 -P pkg2 ...`), o dar un valor separao por comas o espacios (p. ex. `-P "pkg1,pkg2, pkg3 pkg4"`), o una amestadura de dambos:

```console
$ sudo ./build.sh -b kali-last-snapshot -v gnome -H kali-gnome -P metasploit-framework,nmap
```

- - -

Si queremos una imaxe bien llixera, ensin entornu d'escritoriu y ensin el conxuntu de ferramientes por defectu (`-v`/`--variant`), nomar nós mesmos esta versión (`-x`/`--version`), caltener los artefactos intermedios de compilación (`-k`/`--keep`), baxar d'un [espeyu de Kali](https://www.kali.org/docs/community/kali-linux-mirrors/) concretu con `-m`/`--mirror`, amás d'una salida más detallada (`DEBUG=1`):

```console
$ sudo DEBUG=1 ./build.sh --variant minimal --version custom --keep --mirror http://kali.download/kali
```

## Configuración del proxy de caché

Al construyir imáxenes del sistema operativu, ye útil tener un mecanismu de caché pa evitar baxar toos los paquetes d'Internet una y otra vez.
Pa eso, el script intenta detectar proxies de caché conocíos que puedan tar funcionando nel anfitrión local. Primero mira la configuración local d'APT `Acquire::http::Proxy`. Si nun ta definida, entós intenta detectar `apt-cacher-ng` y `squid-deb-proxy` comprobando si hai un serviciu escuchando nel so puertu por defectu. Esti mecanismu nun funciona con `approx` (un proxy de caché d'APT bien conocíu), porque s'arranca baxo demanda.

_NOTA: Esta detección namái s'executa cuando s'usa'l espeyu por defectu. Si pasas el to propiu valor `-m/--mirror`, la detección omítese._

Pa anular esta detección, puedes exportar tu mesmu la variable d'ambiente `http_proxy`.
Por exemplu, si quieres usar un proxy que funciona na to máquina nel puertu `9876`, usa: `export http_proxy=http://127.0.0.1:9876`.
Si quieres asegurarte de que nun s'usa nengún proxy, usa: `$ http_proxy= ./build.sh`.

Como alternativa, puedes montar un [espeyu local de Kali](https://www.kali.org/docs/community/setting-up-a-kali-linux-mirror/).

## Desplegar la imaxe live

La `.iso` resultante ye una imaxe híbrida <!-- except armhf, thats img -->: pue escribise nuna unidá USB/sdCard, o grabase nun CD/DVD/Blu-ray, pa arrancar Kali Linux en mou live. Dende dientro de la sesión live, tamién ye posible instalar Kali nel discu. Pa más personalización mientres esa instalación, mira [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer).

### Grabar nuna unidá USB (dd)

```console
$ lsblk
$ sudo dd if=output/kali-linux-rolling-live-amd64-<kali-version>.iso of=/dev/<usb-drive> bs=4M status=progress oflag=sync
```

_NOTA: Asegúrate d'usar el to dispositivu USB real, como `sdb` en llugar de `<usb-drive>`._

**CUIDÁU: ¡Esto va formatear la unidá USB y borrar tolo que tien!**

#### Dende Windows (balenaEtcher / Rufus)

Pues usar [balenaEtcher](https://etcher.balena.io/) o [Rufus](https://rufus.ie/) pa grabar la imaxe na unidá USB. Abre la ferramienta, selecciona'l ficheru d'imaxe, selecciona'l destín (la unidá USB) y graba.

### Executar en QEMU

Al ser una ISO híbrida, tamién pue executase direutamente con QEMU:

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

- `./build.sh` - el puntu d'entrada principal _(llama a `lb config`/`lb build` de `live-build`)_
- `./install-deps.sh` - instala les dependencies de compilación _(Kali, Debian, Ubuntu)_
- `./build-in-container.sh` - envuelve `./build.sh` dientro del ambiente de contenedor auxiliar _(usando [`./Dockerfile`](./Dockerfile))_
- `./Dockerfile` - el contenedor auxiliar de compilación _(`live-build`/`apt-utils`)_
- `./auto/` - los scripts d'enganchu `config`/`clean` de `live-build`
- `./kali-config/` - l'árbol de configuración de `live-build`: `common/` (compartío) más un directoriu `variant-*/` por edición/escritoriu
- `./docs/` - la documentación de "cómo funciona" _([English](./docs/HOW-IT-WORKS.md) / [Español](./docs/HOW-IT-WORKS.es.md))_
- `./packaging/` - l'empaquetáu del paquete Debian (`deb`) y del archivu de códigu fonte (`zip`)

## Empaquetáu

El propiu repositoriu pue empaquetase, pa distribuyilo:

```console
$ ./packaging/build-package.sh
```

Produz dos artefactos en `./output/packages/`:

- `kali-live-ubuver_<version>_all.deb` - un paquete Debian, que instala los build-scripts en `/usr/share/kali-live-ubuver/`, amás de los envoltorios `kali-live-build` y `kali-live-install-deps` en `/usr/bin/`
- `kali-live-ubuver_<version>.zip` - un archivu de códigu fonte, con tol repositoriu

La versión por defectu ye la del últimu tag de git:

```console
$ ./packaging/build-package.sh --version 1.0.0
$ ./packaging/build-package.sh --output-dir /tmp/packages
```

### Baxar una versión empaquetada

Cada versión publícase na páxina de Releases de GitLab:

- <https://gitlab.com/essential_repos/kali-live-ubuver/-/releases>

Cada versión trai tres ficheros:

| Ficheru | Qué ye |
|-------|------------|
| `kali-live-ubuver_<version>.zip` | L'archivu de fonte completu _(scripts, `auto/`, `kali-config/`, `docs/`, `packaging/`)_ |
| `kali-live-ubuver_<version>_all.deb` | El paquete Debian, colos envoltorios `kali-live-build` y `kali-live-install-deps` |
| `kali-live-ubuver_<version>_sha256sum.txt` | Les sumes de comprobación SHA256 de dambos ficheros |

Los ficheros adjúntense con enllaces públicos de descarga, asina que pueden baxase ensin cuenta de GitLab.
Como GitLab guarda cada ficheru na so propia ruta, la forma más fiable de baxalos ye al traviés de la entrada de la versión na API (sustitúi `2026.4` pol tag que quieras):

```console
$ TAG=2026.4.2
$ curl -s "https://gitlab.com/api/v4/projects/essential_repos%2Fkali-live-ubuver/releases/${TAG}" \
    | python3 -c 'import sys, json; [print(l["url"]) for l in json.load(sys.stdin)["assets"]["links"]]' \
    | xargs -n1 wget -q
$ sha256sum -c kali-live-ubuver_${TAG}_sha256sum.txt
```

La propia páxina de la versión llista los mesmos enllaces, si prefieres facer clic:

- <https://gitlab.com/essential_repos/kali-live-ubuver/-/releases>

## Resumen de CI

El pipeline [`./.gitlab-ci.yml`](./.gitlab-ci.yml):

- **`lint`** - `shellcheck`/`yamllint`/`hadolint` sobre los scripts y el Dockerfile
- **`build_push_container`** - construyi'l contenedor auxiliar de compilación ([`./Dockerfile`](./Dockerfile)) y [publícalu](https://gitlab.com/kalilinux/build-scripts/kali-live/container_registry)

## Limitaciones conocíes

Hai delles limitaciones conocíes al usar esti build-script:

- [Docker rootless](https://docs.docker.com/engine/security/rootless/) nun puede crear nodos de dispositivu (p. ex. `/dev/console`), y el kernel prohibe eso dientro d'un espaciu de nomes d'usuariu. `build-in-container.sh` executa esos contenedores con `--privileged` pa que `live-build` pueda montar el `sysfs` del chroot, pero la etapa del Debian-Installer sigue ensin poder executase. Usa un contenedor con root o compila nel anfitrión pa imaxes completes; la xeneración 2025+ de `live-build` desactiva esa etapa, asina que les compilaciones namái d'imaxe sí pueden funcionar
- `podman` rootless rique `sudo`, mira [Compilar dende dientro d'un contenedor](#compilar-dende-dientro-dun-contenedor)
- La xeneración 2025+ de `live-build` nun soporta'l tema GRUB de Kali, nin una distribución distinta pa'l chroot y la imaxe distribuyida _(mira [Sistemes anfitriones soportaos](#sistemes-anfitriones-soportaos))_
- La xeneración 2025+ de `live-build` constrúi l'initramfs con `initramfs-tools`, en llugar del habitual `dracut` de Kali, porque insiste n'instalar el paquete `live-boot` _(que entra en conflictu con `dracut`)_
- Dellos variantes (en particular les completes `default`/`lxde`/`xfce`) comprimen nun `live/filesystem.squashfs` mayor de 4 GiB. `genisoimage` nun puede representar esos ficheros nuna imaxe ISO-9660 estándar, asina que'l script activa `-allow-limited-size` automáticamente. La ISO resultante sigue arrancando, pero nun cumple estrictamente con ISO-9660 y unes poques ferramientes antigües puen refuzala

_Si atopes daqué, [dínoslo](https://gitlab.com/essential_repos/kali-live-ubuver/-/work_items)!_
