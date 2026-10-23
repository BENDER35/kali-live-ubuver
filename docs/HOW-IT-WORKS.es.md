# Cómo funciona

_Constructor de imágenes ISO live de Kali Linux, mediante `live-build` - un recorrido por las entrañas._

> **Idiomas / Languages**
> - Español (este archivo) - [English](./HOW-IT-WORKS.md)

Este documento explica, paso a paso, qué ocurre cuando ejecutas `./build.sh`
(o `./build-in-container.sh`) para producir una imagen live de Kali Linux.

Para las instrucciones de uso, consulta el [README](../README.es.md).
Para la versión en inglés de este documento, consulta
[HOW-IT-WORKS.md](./HOW-IT-WORKS.md).

---

## Índice

- [La idea general](#la-idea-general)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Fase 0 - Detección del host](#fase-0---detección-del-host)
- [Fase 1 - Limpieza](#fase-1---limpieza)
- [Fase 2 - Configuración (`lb config`)](#fase-2---configuración-lb-config)
- [Fase 3 - Ajustes de configuración](#fase-3---ajustes-de-configuración)
- [Fase 4 - Compilación (`lb build`)](#fase-4---compilación-lb-build)
- [Fase 5 - Empaquetado del artefacto](#fase-5---empaquetado-del-artefacto)
- [Cómo se gestionan las generaciones de `live-build`](#cómo-se-gestionan-las-generaciones-de-live-build)
- [Cómo se aplica el árbol de configuración de Kali](#cómo-se-aplica-el-árbol-de-configuración-de-kali)
- [Cómo se gestionan las diferencias entre distribuciones anfitrionas](#cómo-se-gestionan-las-diferencias-entre-distribuciones-anfitrionas)
- [Dentro de la imagen](#dentro-de-la-imagen)
- [Solución de problemas](#solución-de-problemas)

---

## La idea general

Este repositorio no contiene ningún "truco": es un envoltorio delgado y con
opinado sobre la herramienta [`live-build`](https://live-team.pages.debian.net/live-manual/html/live-manual/index.en.html)
de Debian, más el árbol de configuración `live-build` oficial de Kali.

```
./build.sh
   │
   ├── detect_os()            → ¿qué es el host? (Kali / Debian / Ubuntu)
   ├── detect_live_build()    → ¿qué "live-build" está instalado? (kali / legacy / modern)
   ├── check_os()             → ¿está todo lo necesario realmente ahí?
   │
   ├── lb clean --purge       → borra artefactos de compilaciones anteriores
   │
   ├── lb config …            → genera el árbol ./config/ (llama a ./auto/config)
   │      └── ./auto/config   → las partes específicas de Kali (espejos, keyring, bootloaders…)
   │
   ├── (ajustes)              → hostname, paquetes extra
   │
   ├── lb build               → debootstrap + chroot + squashfs + ISO
   │
   └── mv live-image-*.iso output/kali-linux-<versión>-live-<variante>-<arch>-<versión-kali>.iso
```

El propio `lb build` es una canalización de etapas (`lb bootstrap`, `lb chroot`,
`lb installer`, `lb binary`, `lb source`, `lb squeeze`, `lb iso`, ...), cada
una escribiendo en el directorio `./chroot/` o en `./binary/`.

| Etapa | Qué hace |
|-------|----------|
| `lb bootstrap` | Ejecuta `debootstrap` para crear un sistema de archivos Kali mínimo en `./chroot/` |
| `lb chroot` | Entra en el chroot, instala los paquetes de `./config/package-lists/` y aplica los hooks de `includes.chroot/` |
| `lb installer` | Construye el instalador de Debian (Calibre) usado para la opción de "instalar al disco" |
| `lb binary` | Ensambla la imagen squashfs, el initrd y los archivos del bootloader |
| `lb squeeze` | Comprime el sistema de archivos raíz en `live/filesystem.squashfs` |
| `lb iso` | Construye la ISO híbrida final con `xorriso` (arranque BIOS + UEFI) |

---

## Estructura del repositorio

| Ruta | Propósito |
|------|-----------|
| `./build.sh` | Punto de entrada principal: parsing de argumentos, comprobaciones del host, orquestación |
| `./install-deps.sh` | Instala las dependencias de compilación (Kali, Debian, Ubuntu) |
| `./build-in-container.sh` | Ejecuta `./build.sh` dentro del contenedor auxiliar de compilación |
| `./Dockerfile` | La imagen del contenedor auxiliar (basada en Debian, `BASE_IMAGE` configurable) |
| `./auto/config` | Hook de configuración de `live-build` - el pegamento específico de Kali |
| `./auto/clean` | Hook de limpieza de `live-build` |
| `./kali-config/common/` | Configuración compartida por todas las variantes |
| `./kali-config/variant-*/` | Un directorio por variante (entorno de escritorio / edición) |
| `./docs/` | Esta documentación |
| `./packaging/` | Empaquetado del propio repositorio en `.deb` y `.zip` |
| `./output/` | Donde acaban las imágenes compiladas (ignorado por git) |

### El árbol `kali-config`

Esta es la configuración oficial de `live-build` de Kali, importada tal cual
desde [los build-scripts del equipo de Kali](https://gitlab.com/kalilinux/build-scripts/kali-live).
`live-build` usa un directorio llamado `config/` en el directorio de trabajo
actual, y por eso este repositorio guarda su propio árbol en `kali-config/`
(ignora `config/` por git, ya que lo genera `lb config`).

| Sub-directorio | Qué contiene |
|----------------|--------------|
| `common/bootloaders/` | Menús GRUB y Syslinux, pantallas de splash, el tema GRUB de Kali |
| `common/hooks/` | Scripts ejecutados dentro del chroot en puntos concretos de la compilación |
| `common/includes.binary/` | Archivos copiados a la ISO (p. ej. el menú de arranque de isolinux) |
| `common/includes.chroot/` | Archivos copiados al sistema de archivos raíz (p. ej. `/etc/live/config.conf.d/`) |
| `common/includes.installer/` | Archivos copiados al instalador de Debian |
| `common/package-lists/` | Las listas de paquetes (`*.list.chroot`, `*.list.binary`) |
| `common/preseed/` | Archivo preseed para la instalación desatendida |
| `variant-*/` | La misma estructura, superpuesta sobre `common/` para una variante concreta |

Las variantes disponibles son `default`, `e17`, `everything`, `gnome`, `i3`,
`kde`, `large`, `light`, `lxde`, `mate`, `minimal`, `xfce`, `xfce-everything`,
`xfce-large` y `xfce-light`.

---

## Fase 0 - Detección del host

Antes de nada, `build.sh` averigua sobre qué está corriendo.

### `detect_os()`

Lee `/etc/os-release` (o `/usr/lib/os-release`) y deduce:

- `HOST_OS_ID` — `kali`, `debian`, `ubuntu`, ...
- `HOST_OS_NAME` / `HOST_OS_VERSION` — para mostrarlos por pantalla
- `HOST_OS_FAMILY` — `kali`, `debian` u `other`

Las derivadas se reconocen mediante el campo `ID_LIKE`, así que Parrot o Devuan
se clasifican como `debian`, y los sistemas basados en Kali como `kali`.

> **Nota**
> `os-release` se carga en una **subshell** (`$( . /etc/os-release; ... )`).
> Es deliberado: `os-release` define `VERSION`, `VARIANT`, `ID` y `NAME`, que
> sobrescribirían en silencio las variables propias de `build.sh`.

### `detect_live_build()`

Lee la versión del paquete `live-build` instalado con `dpkg-query` y la
clasifica:

| Sabor | Cómo se reconoce | Generación |
|-------|------------------|------------|
| `kali` | la versión contiene `+kali` | el fork de Kali, basado en la generación antigua |
| `legacy` | existe `/usr/lib/live/build/config` | upstream 2020-2024 |
| `modern` | existe `/usr/lib/live/build/lb_config` | upstream 2025+ |
| `missing` | el paquete no está instalado | — |

### `check_os()`

Valida que el host realmente pueda compilar una imagen:

1. La familia del SO anfitrión debe ser `kali` o `debian` (Debian, Ubuntu y
   derivadas).
2. `live-build` debe estar instalado, y su versión ser lo bastante reciente:
   - fork de Kali: `>= 1:20250814+kali2`
   - generación antigua: `>= 20230502`
   - generación 2025+: `>= 20250505`, **pero solo si la versión parece basada
     en una fecha**. Las distribuciones que reversionan el paquete (Ubuntu
     distribuye `3.0~a57-1ubuntu54`) se aceptan tal cual, porque sus versiones
     no son comparables con las de upstream.
3. Debe existir `/usr/share/keyrings/kali-archive-keyring.gpg` — `debootstrap`
   lo necesita para verificar los repositorios de Kali.
4. Los paquetes base del host deben estar instalados: `apt-utils`,
   `debootstrap`, `cpio`, `ca-certificates`, `wget`.

Puedes ejecutar estas comprobaciones por separado, sin compilar nada:

```console
$ ./build.sh --check
```

---

## Fase 1 - Limpieza

`build.sh` llama a `lb clean --purge` y elimina los directorios generados
(`./config/`, `./chroot/`, `./cache/`, `./local/`, `./binary/`, `./.build/`, ...).

Pasar `--keep` (`-k`) los conserva, lo cual es útil para depurar una
compilación fallida.

El chroot se desmonta (en orden inverso: `sys`, `proc`, `dev/pts`, `dev`) por
el trap de `EXIT`, de modo que una compilación interrumpida no deja montajes
sueltos.

---

## Fase 2 - Configuración (`lb config`)

`build.sh` llama a:

```console
$ lb config -a <arch> --distribution <rama> --parent-mirror-bootstrap <espejo> \
    --mirror-bootstrap <espejo> --mirror-chroot <espejo> \
    --mirror-debian-installer <espejo> -- --variant <variante>
```

El separador `--` es importante: todo lo que va después se pasa al parser de
opciones de `live-build`, mientras que las opciones anteriores las consume
`./auto/config`.

### `./auto/config` - el pegamento de Kali

Esta es la clave del "también funciona en Ubuntu/Debian". El script:

1. **Filtra los argumentos.** Extrae `--arch`/`--architecture`,
   `--distribution` y `--variant`, y reenvía el resto a `live-build`.

2. **Resuelve el nombre de la release.** Descarga
   `<espejo>/dists/<rama>/Release` y lee el campo `Codename:`, de forma que
   `kali-rolling` se convierte en `kali-rolling` y `kali-dev` en `kali-dev`.

3. **Crea el symlink de `debian-cd`.** `live-build` se niega a funcionar con
   una distribución que no conoce, así que se crea un symlink
   `data/debian-cd/<codename> -> sid` (esto es lo que hacen también los
   build-scripts oficiales de Kali).

4. **Detecta las capacidades del `live-build` instalado.**
   ```console
   $ lb config noauto --help
   ```
   La palabra `noauto` es esencial: sin ella, `lb config` volvería a llamar a
   `./auto/config`, y el script se recursaría sobre sí mismo.

   `lb_has_option <opción>` responde entonces "¿soporta este `live-build` esta
   opción?", primero mirando la salida de `--help` y, como plan B, haciendo
   `grep` sobre los scripts instalados (`/usr/lib/live/build/lb_config`,
   `/usr/lib/live/build/config`).

5. **Aplica las opciones específicas de Kali**, entre ellas:

   | Opción | Valor | Por qué |
   |--------|-------|---------|
   | `--mirror-bootstrap` | el espejo de compilación | de dónde se descargan los paquetes |
   | `--mirror-binary` | `http://http.kali.org/kali` | el espejo al que apunta la imagen *distribuida* |
   | `--archive-areas` | `main contrib non-free non-free-firmware` | las suites de Kali |
   | `--keyring-packages` | `kali-archive-keyring` | el keyring, instalado dentro del chroot |
   | `--iso-application` | `Kali Linux` | metadatos de la ISO |
   | `--bootappend-live` | `boot=live components quiet splash noeject` | parámetros del kernel |
   | `--mode` | `debian` | ver más abajo |

6. **Copia el árbol de configuración:**
   ```console
   $ cp -rT kali-config/common config
   $ cp -rTL kali-config/variant-<variante> config
   ```
   Antes borra cualquier archivo que hubiera dejado una ejecución anterior,
   para que una compilación nunca mezcle dos variantes.

7. **Por fin llama a `live-build`:**
   ```console
   $ lb config noauto <opciones…>
   ```

### El truco de `--mode debian`

La generación 2025+ de `live-build` deduce su `--mode` por defecto del SO
*anfitrión*. En un host Ubuntu, eso produciría una imagen con estructura de
Ubuntu. Como siempre construimos una imagen **Kali**, se pasa `--mode debian`
explícitamente para forzar la estructura Debian que Kali espera. Las
generaciones antiguas simplemente ignoran la opción desconocida.

---

## Fase 3 - Ajustes de configuración

Tras `lb config`, `build.sh` aplica los ajustes propios del usuario:

- **Hostname** → se escribe en `config/includes.chroot/etc/live/config.conf.d/zzz-hostname.conf`:
  ```console
  $ printf 'LIVE_HOSTNAME="kali"\n' > config/includes.chroot/etc/live/config.conf.d/zzz-hostname.conf
  ```
- **Paquetes extra** (`-P`/`--packages`) → se escriben en
  `config/package-lists/zzz-packages.list.chroot`, un paquete por línea. Se
  instalan encima de lo que la variante traiga de serie.

El prefijo `zzz-` garantiza que estos archivos se apliquen *al final*, que es
como `live-build` ordena los fragmentos de `includes.chroot/`.

---

## Fase 4 - Compilación (`lb build`)

```console
$ lb build
```

Esta es la parte larga (de decenas de minutos a horas, según la variante y el
espejo). `live-build` ejecuta las etapas descritas en la tabla de
[La idea general](#la-idea-general).

### Compilación cruzada

Cuando la arquitectura objetivo difiere de la del host (por ejemplo `-a arm64`
en un host amd64), `qemu-user-binfmt` aporta los handlers de `binfmt_misc`,
para poder ejecutar los binarios de arquitectura ajena dentro del chroot.

---

## Fase 5 - Empaquetado del artefacto

`live-build` produce `live-image-amd64.hybrid.iso` (o `live-image-arm64.img`
para las variantes solo-imagen). `build.sh` lo mueve a su nombre final:

```
output/kali-linux-<versión>-live-<variante>-<arch>-<versión-kali>.iso
```

- `<versión>` por defecto es el nombre de la rama sin el prefijo `kali-`
  (`rolling`, `dev`, `last_snapshot`), y se puede cambiar con
  `-x`/`--version`.
- `<variante>` es la variante, y `default` se omite del nombre.
- `<versión-kali>` es la versión de Kali que reporta el propio sistema live
  (`VERSION_ID` del `/etc/os-release` de la imagen, por ejemplo `2026.3`).
- Para la arquitectura `armhf`, la salida es un `.img` en lugar de una `.iso`.

Junto a ella se genera un fichero `.sha512sum`, y todo el log de compilación
se guarda como `<salida>.log`.

---

## Cómo se gestionan las generaciones de `live-build`

Esta es la parte que hace que el script funcione en hosts que no son Kali. La
misma funcionalidad se escribe de forma distinta según la generación:

| Característica | Kali / antigua | Generación 2025+ |
|----------------|-----------------|------------------|
| Keyring para `debootstrap` | `--debootstrap-options "--keyring=…"` | `--bootstrap-keyring kali-archive-keyring` |
| Parámetros de arranque failsafe | `--bootappend-live-failsafe` | `--bootappend-failsafe` |
| Separar distribuciones chroot/binario | `--distribution-binary` | _no soportado_ |
| Selección del bootloader | `--bootloaders`, `--uefi-secure-boot` | `--bootloader` |
| Script de debootstrap | `--debootstrap-script` | _no soportado_ |
| Suite "updates" | `--updates false` | `--volatile false` |
| Sistema de init | `systemd` (por defecto) | `systemd` (hay que forzarlo) |

`./auto/config` se encarga de cada uno de ellos con `lb_has_option`, de modo
que el mismo árbol de configuración produce una compilación válida en las
tres generaciones.

Dos diferencias merecen explicación:

> **Nota**
> La suite "updates" no existe en Kali. La generación 2020-2024 llama a esa
> opción `--updates`, mientras que la 2025+ la llama `--volatile`. Sin ella,
> `live-build` añade una suite inexistente `kali-rolling-updates` al
> `sources.list` del chroot, y la compilación falla en `apt-get update`.

> **Nota**
> La generación 2025+ usa `sysvinit` como sistema de init por defecto, lo que
> entra en conflicto con el paquete `systemd-sysv` del chroot de Kali. Se pasa
> `--initsystem systemd` explícitamente para evitarlo.

> **Nota**
> La generación 2025+ instala el paquete `live-boot` dentro del chroot. Ese
> paquete necesita `initramfs-tools`, que entra en conflicto con el `dracut`
> de Kali (ambos proveen el initramfs del kernel). Por eso `./auto/config`
> pide `initramfs-tools` explícitamente, para que `apt` lo escoja por encima
> de `dracut`. La generación Kali/antigua se deja intacta: esta no instala
> `live-boot` en absoluto, y el sistema live de Kali está basado en dracut.

> **Nota**
> `kali-last-snapshot` quiere que el chroot se construya desde el snapshot,
> pero que la imagen distribuida apunte a `kali-rolling`. Solo la generación
> antigua/Kali puede expresarlo (`--distribution-binary kali-rolling`). En la
> generación 2025+ se imprime un aviso y la imagen apuntará al snapshot.

> **Nota**
> La generación 2025+ no conoce el tema GRUB de Kali
> (`kali-config/common/bootloaders/grub-pc/theme/`), así que las imágenes
> construidas con ella arrancan con el tema GRUB por defecto.

---

## Cómo se aplica el árbol de configuración de Kali

`live-build` busca un directorio `config/` en el directorio de trabajo actual.
Como este repositorio necesita publicar su propio árbol en Git, el árbol vive
en `kali-config/` y se copia en el momento de la configuración:

```
kali-config/common/          ─┐
                              ├──►  config/  ──►  usado por "lb build"
kali-config/variant-<name>/  ─┘
```

La copia es una *fusión*: los ficheros de `variant-*` sobrescriben los de
`common/` que tienen la misma ruta. Así es como una variante puede, por
ejemplo, reemplazar el `package-lists/standard.list.chroot` por defecto por
otro más pequeño.

Los ficheros que `live-build` entiende son:

| Ubicación | Efecto |
|-----------|--------|
| `package-lists/*.list.chroot` | paquetes instalados en el chroot |
| `package-lists/*.list.binary` | paquetes instalados en los *binarios* distribuídos |
| `includes.chroot/` | ficheros copiados al sistema de archivos raíz |
| `includes.binary/` | ficheros copiados a la ISO / al sistema de archivos live |
| `includes.installer/` | ficheros copiados al instalador de Debian |
| `bootloaders/` | configuración y temas de GRUB/Syslinux |
| `hooks/` | scripts ejecutados en puntos concretos de la compilación |
| `preseed/` | fichero preseed para la instalación desatendida |

---

## Cómo se gestionan las diferencias entre distribuciones anfitrionas

La distribución anfitriona solo aporta las *herramientas*. El *contenido* de
la imagen es siempre Kali. Para que eso ocurra en un host Debian o Ubuntu:

| Aspecto | Tratamiento |
|---------|-------------|
| Fuentes de paquetes | Se usa el repositorio de Kali, vía `--mirror-bootstrap` y `--mirror-chroot` |
| Firmas del repositorio | `/usr/share/keyrings/kali-archive-keyring.gpg`, instalado por `install-deps.sh` y pasado a `debootstrap` (o `--bootstrap-keyring`) |
| `live-build` no conoce la distribución "kali" | `auto/config` crea un symlink `debian-cd/<codename> -> sid` |
| El `--mode` por defecto de `live-build` sigue al SO anfitrión | Siempre se pasa `--mode debian` |
| El tema GRUB de Kali | Solo lo usa la generación Kali/antigua |
| `qemu-user-binfmt` | Necesario solo para compilación cruzada |

`install-deps.sh` también añade el repositorio de Kali al host con
`Pin-Priority: 100`, para que los paquetes de Kali nunca se impongan sobre los
paquetes del propio host. `live-build` es la única excepción: tiene prioridad
`1001`, porque el fork de Kali es la implementación de referencia para este
repositorio.

El pin se escribe **antes** de instalar ningún paquete. De lo contrario, APT
elegiría la versión de Kali de las dependencias de compilación (p. ej.
`grub-efi-amd64-bin`, `base-files`), que o bien entra en conflicto con las de
la distribución, o bien convierte el host en un sistema Kali sin avisar.

---

## Dentro de la imagen

Una ISO live de Kali es una imagen **híbrida**: arranca desde un CD/DVD, desde
un pendrive, o desde una máquina virtual.

```
├── boot/
│   ├── grub/                 # arranque UEFI (x86_64-efi)
│   └── grub-pc/              # arranque BIOS
├── live/
│   ├── vmlinuz               # el kernel
│   ├── initrd.img            # el initramfs
│   ├── filesystem.squashfs   # el sistema de archivos raíz (comprimido)
│   └── boot.cfg              # la configuración de live-boot
├── isolinux/                 # menú de arranque BIOS (isolinux/syslinux)
└── [Kali]/
    └── ...                   # el instalador de Debian (Calibre)
```

El squashfs se monta como una capa superpuesta en la sesión live: el sistema
es de solo lectura, y cada cambio se escribe en una capa temporal (en RAM, o
en el pendrive cuando se usa `persistence`).

> **Nota**
> Algunas variantes se comprimen en un `live/filesystem.squashfs` mayor de
> 4 GiB. `genisoimage` no puede representar ese archivo en una imagen ISO-9660
> estándar, así que `build.sh` y `./auto/config` exportan
> `GENISOIMAGE_OPTIONS_EXTRA` con `-allow-limited-size`. La compilación termina
> bien y la ISO sigue arrancando, pero no cumple estrictamente con ISO-9660.

---

## Solución de problemas

### "You need the Kali archive keyring"

```console
$ sudo ./install-deps.sh
```

### "You need live-build, but it is not installed"

```console
$ sudo ./install-deps.sh
```

### `lb config` se queja de una distribución desconocida

Este es el symlink de `debian-cd`. `./auto/config` lo crea automáticamente
cuando el directorio de datos de `live-build` es escribible. Cuando no lo es,
imprime el comando a ejecutar manualmente:

```console
$ sudo ln -sf sid /usr/share/live/build/data/debian-cd/kali-rolling
```

### La compilación falla con "Exec format error"

Estás haciendo compilación cruzada y falta `qemu-user-binfmt`:

```console
$ sudo apt-get install --no-install-recommends qemu-user-binfmt
```

### La compilación falla con `mount: /build/chroot/sys: permission denied`

`live-build` monta un `sysfs` nuevo en `chroot/sys`. Un contenedor **rootless**
no puede hacerlo con las capacidades granulares que `build-in-container.sh`
usa normalmente. El envoltorio detecta Docker rootless y cambia a `--privileged`
automáticamente _(el contenedor sigue confinado por el espacio de nombres de
usuario de rootless)_; también puedes pedirlo explícitamente:

```console
$ ./build-in-container.sh --privileged [...]
```

Podman rootless se trata de otra forma: el envoltorio se reejecuta con `sudo`,
así que el contenedor es rootful. Si arrancas el contenedor a mano, añade
`--privileged` también.

### La compilación falla con `cpio: dev/console: Cannot mknod: Operation not permitted`

La etapa del Debian-Installer desempaqueta un initramfs que contiene nodos de
dispositivo. Para crearlos hace falta `CAP_MKNOD` **en el espacio de nombres de
usuario inicial**, y el kernel nunca lo concede dentro de un espacio de
nombres de usuario.

Esto sigue afectando a un contenedor **rootless** (Docker rootless, Podman
rootless), incluso con `--privileged`. La generación 2025+ de `live-build`
desactiva la etapa del Debian-Installer, así que una compilación solo-imagen
_(como `--variant minimal`)_ sí puede funcionar. Para una imagen completa, usa
un contenedor rootful, o compila directamente en el host:

```console
$ sudo ./build.sh --variant minimal
```

### Los paquetes del host fueron sustituidos por los de Kali

El pin de APT no estaba en su sitio cuando se instalaron las dependencias de
compilación. `install-deps.sh` lo escribe antes de instalar nada; si has
modificado el pin a mano, restáuralo y vuelve a ejecutar la configuración:

```console
$ sudo rm -f /etc/apt/preferences.d/kali.pref
$ sudo ./install-deps.sh
```

### Inspeccionar una compilación fallida

Conserva los artefactos y vuelve a ejecutar:

```console
$ sudo ./build.sh --keep --variant minimal
$ sudo chroot ./chroot
$ sudo cat ./chroot/debootstrap/debootstrap.log
```

### Comparar dos compilaciones

La imagen es lo bastante reproducible como para compararla, pero algunos
ficheros siempre difieren (claves de host, índices de paquetes, bases de datos
de `plocate`, ...). Consulta la lista exacta de exclusiones en
`./build-in-container.sh`.

---

## Referencias

- [Manual de live-build](https://live-team.pages.debian.net/live-manual/html/live-manual/index.en.html)
- [Kali: Construir una ISO personalizada](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/)
- [Kali: Dojo - mastering live-build](https://www.kali.org/docs/development/dojo-mastering-live-build/)
- [Build-scripts de Kali](https://gitlab.com/kalilinux/build-scripts)
- [Fork de live-build de Kali](https://gitlab.com/kalilinux/packages/live-build)
