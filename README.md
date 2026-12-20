<p align="center">
  <img src="./docs/assets/kali-logo.svg" alt="Kali Linux" width="420">
</p>

<h1 align="center">Kali-Live Build-Script</h1>

<p align="center"><em>Kali Linux live ISO builder, via <code>live-build</code>.</em></p>

These are the same [build-scripts](https://gitlab.com/kalilinux/build-scripts) that the [Kali team](https://www.kali.org/) uses to generate the official Kali Linux base images, found on [kali.org/get-kali/](https://www.kali.org/get-kali/), **adapted to also run on Ubuntu and Debian-based hosts**.

These images can be used to live boot into Kali, from a CD/DVD/Blu-ray/USB/sdCard, as well as offering a basic installation. For more customization during setup, see [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer):
- [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer) uses [Simple-CDD](https://wiki.debian.org/Simple-CDD) _(which is a wrapper for [debian-cd](https://wiki.debian.org/debian-cd))_
- [kali-live](https://gitlab.com/kalilinux/build-scripts/kali-live) uses [live-build](https://live-team.pages.debian.net/live-manual/html/live-manual/index.en.html)

For more information, please see: [kali.org/docs/development/live-build-a-custom-kali-iso/](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/), [kali.org/docs/development/generate-updated-kali-iso/](https://www.kali.org/docs/development/generate-updated-kali-iso/) as well as [kali.org/docs/development/dojo-mastering-live-build/](https://www.kali.org/docs/development/dojo-mastering-live-build/).

_Build [your Kali](https://www.kali.org/docs/introduction/kali-linux-image-overview/), today!_

> **Languages / Idiomas**
> - English (this file) - [Español](./README.es.md)
> - How it works / Cómo funciona: [English](./docs/HOW-IT-WORKS.md) - [Español](./docs/HOW-IT-WORKS.es.md)

## Supported Host Systems

The build script can be run on:

| Host OS | Status | Notes |
|---------|--------|-------|
| **Kali Linux** | ✅ Fully supported | The reference implementation, used by the Kali team |
| **Debian** (bookworm, trixie) | ✅ Supported | Uses Kali's `live-build` fork _(or the distribution's, with `--distro-live-build`)_ |
| **Ubuntu** (22.04 LTS and newer) | ✅ Supported | Uses Kali's `live-build` fork _(or the distribution's, with `--distro-live-build`)_ |
| **Debian/Ubuntu derivatives** (Parrot, Devuan, ...) | ⚠️ Best effort | Detected through `ID_LIKE` |
| Other Linux distributions | ❌ Not supported | `live-build` and `debootstrap` are Debian-centric |

_Kali images are built, on every one of those hosts. The host distribution only provides the tooling._

Two `live-build` generations exist in the wild, and they use different option names. This repository detects, at runtime, what the installed `live-build` supports, and adapts itself accordingly:

| `live-build` | Version | Used by |
|---------------|---------|---------|
| Kali's fork | `1:20250814+kali2` and newer | Kali Linux, and any host using Kali's repository |
| Upstream, legacy generation | `20230502` and newer | Debian bookworm, Debian trixie |
| Upstream, 2025+ generation | `20250505` and newer | Debian sid, Ubuntu 25.10 and newer |

> **TIP**
> For results that are byte-for-byte identical to a Kali-built image, install Kali's own `live-build` fork on your Ubuntu/Debian host. `./install-deps.sh` does that for you.

## Prerequisites

_We recommend building on a Linux-based host, which matches the desired architecture._

There are various ways to get ready to use kali-live build-script. You can either:

- `build.sh` - [Build straight from your machine](#build-from-the-host)
- `build-in-container.sh` - [Build from within a container](#build-from-within-a-container) _(such as Docker or Podman)_ <!-- Should be able to use other alts, but they are untested -->

For `build.sh` to work, it **will require super user access** (e.g. sudo or a rootful container). However, KVM isn't required.

- - -

First install git, and make sure that the repository is cloned locally:

```console
$ sudo apt-get install --no-install-recommends \
    git ca-certificates
$ git clone https://gitlab.com/essential_repos/kali-live-ubuver.git
$ cd ./kali-live-ubuver/
```

### Automatic Setup (recommended)

On **Kali Linux, Debian and Ubuntu**, one command installs everything this repository needs:

```console
$ sudo ./install-deps.sh
```

It will:

- install the build dependencies (`live-build`, `debootstrap`, `apt-utils`, `squashfs-tools`, `dosfstools`, `mtools`, `syslinux`, `grub-*`, `qemu-user-binfmt`, ...),
- install the Kali archive keyring (needed by `debootstrap`, to verify the Kali repositories),
- install Kali's own `live-build` fork, adding Kali's repository (pinned, so it never takes over your system's packages).

> **NOTE**
> Kali's repository is added with a pin priority of `100`, so that Kali's packages never replace your distribution's ones. `live-build` is the only exception: it is pinned at `1001`, because Kali's fork is the reference implementation for this repository.
> The pin is written _before_ any package is installed, otherwise APT would pick Kali's version of the build dependencies (e.g. `grub-efi-amd64-bin`), which conflicts with the distribution's ones.

Available options:

```console
$ sudo ./install-deps.sh --distro-live-build   # Use the distribution's live-build, instead of Kali's fork
$ sudo ./install-deps.sh --update              # Run "apt-get update" first
$ ./install-deps.sh --help                    # Show the help
```

Once installed, you can check that everything is in place:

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

### Build From The Host (Kali)

To build directly on your host, with `build.sh`, install the build dependencies:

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

_NOTE: Depending on the age of the OS version, you may need to use `qemu-user-static` (legacy) rather than `qemu-user-binfmt` (modern/current/up-to-date)._

_NOTE: `qemu-user-static`/`qemu-user-binfmt` is only required if you are building cross-architecture (e.g. amd64 host, building an arm64 image)._
<!-- > chroot: failed to run command '/bin/true': Exec format error   (debootstrap.log) -->

- - -

Now you can use `./build.sh`, which will build a Kali live ISO straight on your machine.

### Build From The Host (Debian-based, non-Kali)

If you are NOT using Kali as the base OS, you will need to install Kali's `kali-archive-keyring` as well as `live-build` itself, in order to fetch Kali's packages.
The quickest way to do so is `./install-deps.sh` (see [Automatic Setup](#automatic-setup-recommended)), which takes care of everything, including adding Kali's repository.

<details>
<summary>Manual setup</summary>

We can install the dependencies of `live-build` first, before pulling down Kali's (forked) packages.

```console
$ sudo apt-get install --no-install-recommends \
    debootstrap cpio apt-utils
```
<!-- Alt: $ sudo apt-get satisfy --no-install-recommends live-build -->

- - -

Now for external packages:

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

_NOTE: Replace `20YY.X` with the values shown [here, in `kali-archive-keyring`](https://http.kali.org/pool/main/k/kali-archive-keyring/)._

_NOTE: Replace `live-build_xxx%2Bkalix_all.deb` with the values shown [here, in Kali's fork of live-build](https://http.kali.org/kali/pool/main/l/live-build/)._

</details>

- - -

Alternatively, you can use the `live-build` package that your own distribution provides:

```console
$ sudo apt-get install --no-install-recommends \
    live-build
```

The build script will then adapt itself to it (see [Supported Host Systems](#supported-host-systems)). Note that the 2025+ generation of `live-build` does not know about Kali's GRUB theme, so the resulting image boots with the default theme.

- - -

Now you can follow [Build From The Host (Kali)](#build-from-the-host-kali) to install build dependencies.

### Build From Within A Container

_We will skip over setting up any container software._

If you prefer to build from within a container, you will need to install and configure either `docker` or `podman` on your machine.

- `docker` requires the user to be added to the Docker group, or using the root account (e.g. `$ sudo ./build-in-container.sh`).
- `podman` has been tested with rootful (e.g. `$ sudo ./build-in-container.sh`). If run rootless, `build-in-container.sh` will attempt to elevate itself via `sudo`, see [Known Limitations](#known-limitations). <!-- lb mounts a fresh sysfs (${PWD}/chroot/sys), which clashes with --network host -->

**Rootless Docker** needs a privileged container to mount the chroot's `sysfs`. `build-in-container.sh` detects this and adds `--privileged` automatically _(the container is still confined by the rootless user namespace)_. You can also request it explicitly:

```console
$ ./build-in-container.sh --privileged [...]
```

- - -

`build-in-container.sh` is a wrapper on top of `build.sh`. It detects which OCI-compliant container engine to use, takes care of creating the [container image](./Dockerfile) if missing, and then it starts the container to perform the build from within.

You have three ways to provide the container image:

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

The container image is based on Debian, but it can be based on any Debian or Ubuntu image, using the `BASE_IMAGE` build argument:

```console
$ docker build --build-arg BASE_IMAGE=docker.io/ubuntu:24.04 -t kali-build/kali-live .
```

- - -

If you have both `docker` and `podman` installed, `build-in-container.sh` will default to using `podman`. To change this, prefix `CONTAINER=docker` before `./build-in-container.sh`:

```console
$ CONTAINER=docker ./build-in-container.sh [...]
```

- - -

Now you can use `./build-in-container.sh` (rather than `./build.sh`), to build an image.

## Help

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

_NOTE: Three flags do not share their variable's name: `--mirror` is `BUILD_MIRROR`, `--hostname` is `KALI_HOSTNAME` (bash already sets `HOSTNAME`) and `--output` is `OUT_DIR`. Every other flag is its own name, upper-cased (e.g. `--branch` is `BRANCH`)._

<!-- _NOTE: Setting a "--flag" value as an environment variable only really works on the host (e.g. `./build.sh`). `build-in-container.sh` passes `OUT_DIR` through, plus its own `HOST_UID`/`HOST_GID`; every other variable you set is dropped._ -->

For more information and/or examples, please see:

- [kali.org/docs/development/live-build-a-custom-kali-iso/](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/)
- [kali.org/docs/development/generate-updated-kali-iso/](https://www.kali.org/docs/development/generate-updated-kali-iso/)
- [kali.org/docs/development/dojo-mastering-live-build/](https://www.kali.org/docs/development/dojo-mastering-live-build/)
- [live-build-config-examples](https://gitlab.com/kalilinux/recipes/live-build-config-examples)
- [kali-preseed-examples](https://gitlab.com/kalilinux/recipes/kali-preseed-examples)
- [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer)

## Build + Custom Values

Use either `build.sh` or `build-in-container.sh`, at your preference.
From this point we will use `build.sh` for brevity.

The default options will build a [Kali rolling](https://www.kali.org/docs/general-use/kali-branches/) image, using [Xfce variant](https://www.kali.org/docs/general-use/switching-desktop-environments/), for AMD64 architecture:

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

Now, we are going to build it from the [last stable release (last snapshot)](https://www.kali.org/docs/general-use/kali-branches/) of Kali (`-b`/`--branch`), using GNOME as the desktop environment (`-v`/`--variant`), and with a custom hostname (`-H`/`--hostname`) and extra packages installed.
We can install additional packages with the `-P`/`--packages` option, on top of whatever the variant normally pulls in: either use it several times (e.g. `-P pkg1 -P pkg2 ...`), or give a comma/space separated value (e.g. `-P "pkg1,pkg2, pkg3 pkg4"`), or a mix of both:

```console
$ sudo ./build.sh -b kali-last-snapshot -v gnome -H kali-gnome -P metasploit-framework,nmap
```

- - -

If we want a very lightweight, headless image with no desktop environment and no default toolset (`-v`/`--variant`), naming this release ourselves (`-x`/`--version`), keep the intermediary build artifacts around afterwards (`-k`/`--keep`), pull from a specific [Kali mirror](https://www.kali.org/docs/community/kali-linux-mirrors/) using `-m`/`--mirror`, as well as more verbose output (`DEBUG=1`):

```console
$ sudo DEBUG=1 ./build.sh --variant minimal --version custom --keep --mirror http://kali.download/kali
```

## Caching Proxy Configuration

When building OS images, it is useful to have a caching mechanism in place, to avoid downloading all the packages from the Internet, again and again.
To this effect, the build script attempts to detect known caching proxies that would be running on the local host. It first refers to the local APT configuration `Acquire::http::Proxy`. If not set, it then tries to detect `apt-cacher-ng` and `squid-deb-proxy` by checking if a service is listening on their default port. This mechanism doesn't work for `approx` (a well-known APT caching proxy), as it's auto-started on demand.

_NOTE: This detection only runs when using the default mirror. If you pass your own `-m/--mirror` value, detection is skipped._

To override this detection, you can export the environment variable `http_proxy` yourself.
For example, if you want to use a proxy that is running on your machine on the port `9876`, use: `export http_proxy=http://127.0.0.1:9876`.
If you want to make sure that no proxy is used, use: `$ http_proxy= ./build.sh`.

Alternatively, you can set up a [local Kali mirror](https://www.kali.org/docs/community/setting-up-a-kali-linux-mirror/).

## Deploy Live Image

The resulting `.iso` is a hybrid image <!-- except armhf, thats img -->: it can be written to a USB/sdCard drive, or burned to a CD/DVD/Blu-ray, to boot Kali Linux live. From within the live session, it's also possible to install Kali to disk. For more customization during that install, see [kali-installer](https://gitlab.com/kalilinux/build-scripts/kali-installer).

### Flash to a USB drive (dd)

```console
$ lsblk
$ sudo dd if=output/kali-linux-rolling-live-amd64-<kali-version>.iso of=/dev/<usb-drive> bs=4M status=progress oflag=sync
```

_NOTE: Make sure to use your actual USB device, such as `sdb` instead of `<usb-drive>`._

**CAUTION: This will format the USB drive and erase all its contents!**

#### From Windows (balenaEtcher / Rufus)

You can use [balenaEtcher](https://etcher.balena.io/) or [Rufus](https://rufus.ie/) to flash the image onto the USB drive. Start the tool, select the image file, select the target (the USB drive), then flash.

### Running in QEMU

Being a hybrid ISO, it can also be run directly with QEMU:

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

## Structure

- `./build.sh` - the main entrypoint _(calls `live-build`'s `lb config`/`lb build`)_
- `./install-deps.sh` - installs the build dependencies _(Kali, Debian, Ubuntu)_
- `./build-in-container.sh` - wraps `./build.sh` inside the build-helper container environment _(using [`./Dockerfile`](./Dockerfile))_
- `./Dockerfile` - the build-helper container _(`live-build`/`apt-utils`)_
- `./auto/` - `live-build`'s own `config`/`clean` hook scripts
- `./kali-config/` - the `live-build` config tree: `common/` (shared) plus one `variant-*/` directory per desktop/edition
- `./docs/` - the "how it works" documentation _([English](./docs/HOW-IT-WORKS.md) / [Español](./docs/HOW-IT-WORKS.es.md))_
- `./packaging/` - the Debian package (`deb`) and source archive (`zip`) packaging

## Packaging

The repository itself can be packaged, for distribution:

```console
$ ./packaging/build-package.sh
```

It produces two artifacts in `./output/packages/`:

- `kali-live-ubuver_<version>_all.deb` - a Debian package, installing the build-scripts in `/usr/share/kali-live-ubuver/`, plus the `kali-live-build` and `kali-live-install-deps` wrappers in `/usr/bin/`
- `kali-live-ubuver_<version>.zip` - a source archive, with the whole repository

The version defaults to the latest git tag:

```console
$ ./packaging/build-package.sh --version 1.0.0
$ ./packaging/build-package.sh --output-dir /tmp/packages
```

### Download a packaged release

Every release is published on the GitLab Releases page:

- <https://gitlab.com/essential_repos/kali-live-ubuver/-/releases>

Each release ships three assets:

| Asset | What it is |
|-------|------------|
| `kali-live-ubuver_<version>.zip` | The complete source archive _(scripts, `auto/`, `kali-config/`, `docs/`, `packaging/`)_ |
| `kali-live-ubuver_<version>_all.deb` | The Debian package, with the `kali-live-build` and `kali-live-install-deps` wrappers |
| `kali-live-ubuver_<version>_sha256sum.txt` | The SHA256 checksums of both files |

The assets are attached with public download links, so they can be fetched without a GitLab account.
Because GitLab stores each asset under its own path, the most reliable way to download them is through the release's API entry (replace `2026.4` with the tag you want):

```console
$ TAG=2026.4.2
$ curl -s "https://gitlab.com/api/v4/projects/essential_repos%2Fkali-live-ubuver/releases/${TAG}" \
    | python3 -c 'import sys, json; [print(l["url"]) for l in json.load(sys.stdin)["assets"]["links"]]' \
    | xargs -n1 wget -q
$ sha256sum -c kali-live-ubuver_${TAG}_sha256sum.txt
```

The release page itself lists the same links, if you prefer to click through:

- <https://gitlab.com/essential_repos/kali-live-ubuver/-/releases>

## CI Overview

The [`./.gitlab-ci.yml`](./.gitlab-ci.yml) pipeline:

- **`lint`** - `shellcheck`/`yamllint`/`hadolint` against the scripts and Dockerfile
- **`build_push_container`** - builds the build-helper container ([`./Dockerfile`](./Dockerfile)) and [publishes it](https://gitlab.com/kalilinux/build-scripts/kali-live/container_registry)

## Known Limitations

There are a few known limitations of using this build-script:

- [Docker rootless](https://docs.docker.com/engine/security/rootless/) cannot create device nodes (e.g. `/dev/console`), which the kernel forbids inside a user namespace. `build-in-container.sh` runs such containers with `--privileged` so that `live-build` can mount the chroot's `sysfs`, but the Debian-Installer stage still cannot run. Use a rootful container or build on the host for full-featured images; the 2025+ generation of `live-build` disables that stage, so image-only builds can work
- `podman` rootless requires `sudo`, see [Build From Within A Container](#build-from-within-a-container)
- The 2025+ generation of `live-build` does not support Kali's GRUB theme, nor a different distribution for the chroot and the shipped image _(see [Supported Host Systems](#supported-host-systems))_
- The 2025+ generation of `live-build` builds the initramfs with `initramfs-tools`, instead of Kali's usual `dracut`, because it insists on installing the `live-boot` package _(which conflicts with `dracut`)_
- Some variants (notably the full `default`/`lxde`/`xfce` ones) compress to a `live/filesystem.squashfs` larger than 4 GiB. `genisoimage` cannot represent such files in a standard ISO-9660 image, so the script enables `-allow-limited-size` automatically. The resulting ISO still boots, but it is not strictly ISO-9660 compliant and a few older tools may reject it

_If you find something, [let us know](https://gitlab.com/essential_repos/kali-live-ubuver/-/work_items)!_

## Uso en Windows

- **WSL2 (recomendado):** `wsl --install`, después abre Ubuntu y ejecuta los scripts `.sh` como en Linux.
- **PowerShell nativo:** los scripts de espejo tienen versión `.ps1` en `scripts/`:

```powershell
$env:GITLAB_TOKEN = "tu-token-de-gitlab"
.\scripts\mirror-to-gitlab.ps1
$env:GH_TOKEN = "tu-token-de-github"
.\scripts\mirror-to-github.ps1
```

- Si el script principal solo existe en Bash, ejecútalo desde WSL o Git Bash.


## Uso en Android

- **Termux (recomendado):** instala Termux desde F-Droid y ejecuta `pkg update && pkg install git openssh`; después clona el repositorio con `git clone <url>`.
- **Scripts de espejo para Termux:** están en `scripts/` con el sufijo `.termux.sh`:

```bash
export GITLAB_TOKEN="tu-token-de-gitlab"
./scripts/mirror-to-gitlab.termux.sh
export GH_TOKEN="tu-token-de-github"
./scripts/mirror-to-github.termux.sh
```

- Los scripts `.sh` originales también funcionan en Termux. Si alguna herramienta requiere escritorio, usa `proot-distro install ubuntu`.

<!-- PLATAFORMAS:INICIO -->
## Plataformas: Windows · Android (APK) · Termux y espejo GitHub <-> GitLab

| Plataforma | Versión en este repo | Uso |
|---|---|---|
| Linux | Programa principal del repo (`build-in-container.sh`) | Ejecuta el programa como indica el README principal |
| Windows | `windows/kali-live-ubuver.cmd` / `windows/kali-live-ubuver.ps1` | `powershell -ExecutionPolicy Bypass -File windows\kali-live-ubuver.ps1 --list` · `windows\kali-live-ubuver.cmd` |
| Android (APK) | `android/kali-live-ubuver.apk` (WebView + puente a Termux) | Instala el APK y pulsa «Ejecutar en Termux» (requiere Termux de F-Droid) |
| Termux | `termux/kali-live-ubuver.sh` | `bash termux/kali-live-ubuver.sh --install` · `bash termux/kali-live-ubuver.sh --list` · `bash termux/kali-live-ubuver.sh --run 1` |

- **Espejo bidireccional automático:** GitHub: https://github.com/BENDER35/kali-live-ubuver · GitLab: https://gitlab.com/BENDER_5000/kali-live-ubuver
- GitLab → GitHub: *push mirror* nativo de GitLab (Settings → Repository → Mirroring) + respaldo `mirror-pull-gitlab.yml`.
- GitHub → GitLab: workflow `mirror-to-gitlab.yml` + `scripts/mirror.sh --to gitlab` (sin `--force`; si diverge, avisa).
- Verificar sin escribir: `bash scripts/mirror.sh --to gitlab --verify` y `bash scripts/mirror.sh --to github --verify`.
- Detalle completo y comandos de compilación: [`PLATAFORMAS.md`](PLATAFORMAS.md).
<!-- PLATAFORMAS:FIN -->

---

## Versión para Linux de bajos recursos / equipos antiguos (release aparte)

Se publica una release separada **`v2026.12.20-lowres`** pensada para equipos con pocos recursos o hardware antiguo.

### Artefactos (según el proyecto)
- `*-linux-portable.zip` / `.tar.gz`: paquete portable para Linux (scripts/JAR/binarios incluidos cuando aplica).
- `*_all.deb` / `*_amd64.deb`: paquete Debian/Ubuntu.
- `*-windows-x64.zip`: ejecutable/paquete para Windows x64 (cuando aplica).
- `*-linux-x64.zip`, `*-linux-arm64.zip`, `*-linux-armhf.zip`: binarios Linux (cuando aplica).
- `*.jar`: ejecutable Java (requiere JRE 8+), opción ligera para equipos antiguos.

### Recomendaciones para equipos antiguos / bajos recursos
- Preferir el binario/script/ JAR más simple (menor RAM/CPU).
- En Linux usar `.deb` o el paquete portable `.tar.gz`.
- Evitar modos con historial completo o ejecución paralela masiva; usar opciones de límite cuando existan.
- No requiere GPU ni servicios en segundo plano.
