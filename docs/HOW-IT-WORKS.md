# How it works

_Kali Linux live ISO builder, via `live-build` - a walkthrough of the internals._

> **Languages / Idiomas**
> - English (this file) - [Español](./HOW-IT-WORKS.es.md)

This document explains what happens, step by step, when you run `./build.sh` (or
`./build-in-container.sh`) to produce a Kali Linux live image.

For the user-facing instructions, see the [README](../README.md).
For the Spanish version of this document, see [HOW-IT-WORKS.es.md](./HOW-IT-WORKS.es.md).

---

## Table of contents

- [Big picture](#big-picture)
- [Repository layout](#repository-layout)
- [Stage 0 - Host detection](#stage-0---host-detection)
- [Stage 1 - Cleanup](#stage-1---cleanup)
- [Stage 2 - Configuration (`lb config`)](#stage-2---configuration-lb-config)
- [Stage 3 - Settings overrides](#stage-3---settings-overrides)
- [Stage 4 - Build (`lb build`)](#stage-4---build-lb-build)
- [Stage 5 - Packaging the artifact](#stage-5---packaging-the-artifact)
- [How the `live-build` generations are handled](#how-the-live-build-generations-are-handled)
- [How the Kali configuration tree is applied](#how-the-kali-configuration-tree-is-applied)
- [How the host distribution differences are handled](#how-the-host-distribution-differences-are-handled)
- [Inside the image](#inside-the-image)
- [Troubleshooting](#troubleshooting)

---

## Big picture

This repository does not contain any "magic": it is a thin, opinionated wrapper
around Debian's [`live-build`](https://live-team.pages.debian.net/live-manual/html/live-manual/index.en.html)
tool, plus the official Kali `live-build` configuration tree.

```
./build.sh
   │
   ├── detect_os()            → what is the host? (Kali / Debian / Ubuntu)
   ├── detect_live_build()    → which "live-build" is installed? (kali / legacy / modern)
   ├── check_os()             → is everything needed actually there?
   │
   ├── lb clean --purge       → wipe any previous build artifacts
   │
   ├── lb config …            → generate the ./config/ tree (calls ./auto/config)
   │      └── ./auto/config   → the Kali-specific bits (mirrors, keyring, bootloaders…)
   │
   ├── (overrides)            → hostname, extra packages
   │
   ├── lb build               → debootstrap + chroot + squashfs + ISO
   │
   └── mv live-image-*.iso output/kali-linux-<version>-live-<variant>-<arch>-<kali-version>.iso
```

`lb build` itself is a pipeline of stages (`lb bootstrap`, `lb chroot`,
`lb installer`, `lb binary`, `lb source`, `lb squeeze`, `lb iso`, ...), each one
writing into the `./chroot/` directory or into `./binary/`.

| Stage | What it does |
|-------|--------------|
| `lb bootstrap` | Runs `debootstrap` to create a minimal Kali root filesystem in `./chroot/` |
| `lb chroot` | Enters the chroot, installs the packages listed in `./config/package-lists/`, applies the `includes.chroot/` hooks |
| `lb installer` | Builds the Debian Installer (Calibre) used for the "install to disk" option |
| `lb binary` | Assembles the squashfs image, the initrd and the bootloader files |
| `lb squeeze` | Compresses the root filesystem into `live/filesystem.squashfs` |
| `lb iso` | Builds the final hybrid ISO with `xorriso` (BIOS + UEFI boot) |

---

## Repository layout

| Path | Purpose |
|------|---------|
| `./build.sh` | Main entrypoint: argument parsing, host checks, orchestration |
| `./install-deps.sh` | Installs the build dependencies (Kali, Debian, Ubuntu) |
| `./build-in-container.sh` | Runs `./build.sh` inside the build-helper container |
| `./Dockerfile` | The build-helper container image (Debian-based, `BASE_IMAGE` overridable) |
| `./auto/config` | `live-build` configuration hook - the Kali-specific glue |
| `./auto/clean` | `live-build` cleanup hook |
| `./kali-config/common/` | Configuration shared by every variant |
| `./kali-config/variant-*/` | One directory per variant (desktop environment / edition) |
| `./docs/` | This documentation |
| `./packaging/` | `.deb` and `.zip` packaging of the repository itself |
| `./output/` | Where the built images land (git-ignored) |

### The `kali-config` tree

This is the official Kali `live-build` configuration, imported verbatim from
[the Kali team's build-scripts](https://gitlab.com/kalilinux/build-scripts/kali-live).
`live-build` uses a directory named `config/` in the current working directory,
which is why this repository keeps its own tree in `kali-config/` (and
git-ignores `config/`, which `lb config` generates).

| Sub-directory | What goes in there |
|---------------|--------------------|
| `common/bootloaders/` | GRUB and Syslinux menus, splash screens, the Kali GRUB theme |
| `common/hooks/` | Scripts run inside the chroot at specific points of the build |
| `common/includes.binary/` | Files copied into the ISO (e.g. the isolinux boot menu) |
| `common/includes.chroot/` | Files copied into the root filesystem (e.g. `/etc/live/config.conf.d/`) |
| `common/includes.installer/` | Files copied into the Debian Installer |
| `common/package-lists/` | The package lists (`*.list.chroot`, `*.list.binary`) |
| `common/preseed/` | Preseed file for the unattended installation |
| `variant-*/` | The same structure, overlaid on top of `common/` for a specific variant |

The available variants are `default`, `e17`, `everything`, `gnome`, `i3`, `kde`,
`large`, `light`, `lxde`, `mate`, `minimal`, `xfce`, `xfce-everything`,
`xfce-large` and `xfce-light`.

---

## Stage 0 - Host detection

Before anything else, `build.sh` figures out what it is running on.

### `detect_os()`

Reads `/etc/os-release` (or `/usr/lib/os-release`) and derives:

- `HOST_OS_ID` — `kali`, `debian`, `ubuntu`, ...
- `HOST_OS_NAME` / `HOST_OS_VERSION` — for display purposes
- `HOST_OS_FAMILY` — `kali`, `debian` or `other`

Derivatives are recognised through the `ID_LIKE` field, so Parrot or Devuan are
classified as `debian`, and Kali-based systems as `kali`.

> **Note**
> `os-release` is sourced in a **subshell** (`$( . /etc/os-release; ... )`).
> This is deliberate: `os-release` defines `VERSION`, `VARIANT`, `ID` and
> `NAME`, which would silently clobber `build.sh`'s own variables of the same
> name.

### `detect_live_build()`

Reads the installed `live-build` version with `dpkg-query`, then classifies it:

| Flavour | How it is recognised | Generation |
|---------|----------------------|------------|
| `kali` | version contains `+kali` | Kali's own fork, based on the legacy generation |
| `legacy` | `/usr/lib/live/build/config` exists | upstream 2020-2024 |
| `modern` | `/usr/lib/live/build/lb_config` exists | upstream 2025+ |
| `missing` | the package is not installed | — |

### `check_os()`

Validates that the host can actually build an image:

1. The host OS family must be `kali` or `debian` (Debian, Ubuntu, derivatives).
2. `live-build` must be installed, and its version must be recent enough:
   - Kali's fork: `>= 1:20250814+kali2`
   - legacy generation: `>= 20230502`
   - 2025+ generation: `>= 20250505`, **but only when the version looks
     date-based**. Distributions that re-version the package (Ubuntu ships
     `3.0~a57-1ubuntu54`) are accepted as-is, since their versions are not
     comparable with upstream's.
3. `/usr/share/keyrings/kali-archive-keyring.gpg` must exist — `debootstrap`
   needs it to verify the Kali repositories.
4. The base host packages must be installed: `apt-utils`, `debootstrap`,
   `cpio`, `ca-certificates`, `wget`.

You can run these checks alone, without building anything:

```console
$ ./build.sh --check
```

---

## Stage 1 - Cleanup

`build.sh` calls `lb clean --purge` and removes the generated directories
(`./config/`, `./chroot/`, `./cache/`, `./local/`, `./binary/`, `./.build/`, ...).

Passing `--keep` (`-k`) preserves them, which is useful when debugging a
failed build.

The chroot is unmounted (in reverse order: `sys`, `proc`, `dev/pts`, `dev`) by
the `EXIT` trap, so an interrupted build does not leave stale mounts behind.

---

## Stage 2 - Configuration (`lb config`)

`build.sh` calls:

```console
$ lb config -a <arch> --distribution <branch> --parent-mirror-bootstrap <mirror> \
    --mirror-bootstrap <mirror> --mirror-chroot <mirror> \
    --mirror-debian-installer <mirror> -- --variant <variant>
```

The `--` separator is important: everything after it is passed through to
`live-build`'s own option parser, while the options before it are consumed by
`./auto/config`.

### `./auto/config` - the Kali glue

This is the heart of the "works on Ubuntu/Debian too" part. It:

1. **Filters the arguments.** It extracts `--arch`/`--architecture`,
   `--distribution` and `--variant`, and forwards everything else to
   `live-build`.

2. **Resolves the release name.** It downloads
   `<mirror>/dists/<branch>/Release` and reads the `Codename:` field, so that
   `kali-rolling` becomes `kali-rolling` and `kali-dev` becomes `kali-dev`.

3. **Creates the `debian-cd` symlink.** `live-build` refuses to work with a
   distribution it does not know about, so a symlink
   `data/debian-cd/<codename> -> sid` is created (this is what the official Kali
   build-scripts do as well).

4. **Detects the capabilities of the installed `live-build`.**
   ```console
   $ lb config noauto --help
   ```
   The `noauto` keyword is essential: without it, `lb config` would call
   `./auto/config` again, and the script would recurse into itself.

   `lb_has_option <option>` then answers "does this `live-build` support this
   option?", first by looking at the `--help` output and, as a fallback, by
   grepping the installed scripts (`/usr/lib/live/build/lb_config`,
   `/usr/lib/live/build/config`).

5. **Applies the Kali-specific options**, among them:

   | Option | Value | Why |
   |--------|-------|-----|
   | `--mirror-bootstrap` | the build mirror | where the packages are fetched from |
   | `--mirror-binary` | `http://http.kali.org/kali` | the mirror the *shipped* image points to |
   | `--archive-areas` | `main contrib non-free non-free-firmware` | Kali's suites |
   | `--keyring-packages` | `kali-archive-keyring` | the keyring, installed inside the chroot |
   | `--iso-application` | `Kali Linux` | ISO metadata |
   | `--bootappend-live` | `boot=live components quiet splash noeject` | kernel parameters |
   | `--mode` | `debian` | see below |

6. **Copies the configuration tree:**
   ```console
   $ cp -rT kali-config/common config
   $ cp -rTL kali-config/variant-<variant> config
   ```
   Any file left over from a previous run is deleted first, so a build never
   mixes two variants.

7. **Finally calls `live-build` itself:**
   ```console
   $ lb config noauto <options…>
   ```

### The `--mode debian` trick

The 2025+ generation of `live-build` derives its default `--mode` from the
*host* operating system. On an Ubuntu host, that would produce an Ubuntu-style
image layout. Since we always build a **Kali** image, `--mode debian` is
passed explicitly to force the Debian layout that Kali expects. Older
generations simply ignore the unknown option.

---

## Stage 3 - Settings overrides

After `lb config` has run, `build.sh` applies the user's own settings:

- **Hostname** → written to `config/includes.chroot/etc/live/config.conf.d/zzz-hostname.conf`:
  ```console
  $ printf 'LIVE_HOSTNAME="kali"\n' > config/includes.chroot/etc/live/config.conf.d/zzz-hostname.conf
  ```
- **Extra packages** (`-P`/`--packages`) → written to
  `config/package-lists/zzz-packages.list.chroot`, one package per line. They
  are installed on top of whatever the variant normally pulls in.

The `zzz-` prefix guarantees these files are applied *last*, which is how
`live-build` orders the `includes.chroot/` fragments.

---

## Stage 4 - Build (`lb build`)

```console
$ lb build
```

This is the long part (tens of minutes to hours, depending on the variant and
the mirror). `live-build` runs the stages described in the
[Big picture](#big-picture) table.

### Cross-building

When the target architecture differs from the host's (`-a arm64` on an amd64
host), `qemu-user-binfmt` provides the `binfmt_misc` handlers, so the chroot's
foreign-architecture binaries can be executed.

---

## Stage 5 - Packaging the artifact

`live-build` produces `live-image-amd64.hybrid.iso` (or `live-image-arm64.img`
for the image-only variants). `build.sh` moves it to its final name:

```
output/kali-linux-<version>-live-<variant>-<arch>-<kali-version>.iso
```

- `<version>` defaults to the branch name without the `kali-` prefix
  (`rolling`, `dev`, `last_snapshot`), and can be set with `-x`/`--version`.
- `<variant>` is the variant, `default` being dropped from the name.
- `<kali-version>` is the Kali version reported by the live system itself
  (`VERSION_ID` from the image's `/etc/os-release`, for example `2026.3`).
- For the `armhf` architecture, the output is an `.img` instead of an `.iso`.

A `.sha512sum` file is generated next to it, and the whole build log is saved
as `<output>.log`.

---

## How the `live-build` generations are handled

This is the part that makes the script work on hosts that are not Kali. The
same feature is spelled differently depending on the generation:

| Feature | Kali / legacy | 2025+ generation |
|---------|---------------|------------------|
| Keyring for `debootstrap` | `--debootstrap-options "--keyring=…"` | `--bootstrap-keyring kali-archive-keyring` |
| Failsafe boot parameters | `--bootappend-live-failsafe` | `--bootappend-failsafe` |
| Separate chroot/binary distributions | `--distribution-binary` | _not supported_ |
| Bootloader selection | `--bootloaders`, `--uefi-secure-boot` | `--bootloader` |
| Debian installer script | `--debootstrap-script` | _not supported_ |
| "updates" suite | `--updates false` | `--volatile false` |
| Init system | `systemd` (default) | `systemd` (has to be forced) |

`./auto/config` handles each of them with `lb_has_option`, so the same config
tree produces a valid build on all three generations.

Two differences are worth spelling out:

> **Note**
> `kali-last-snapshot` wants the chroot to be built from the snapshot, but the
> shipped image to point at `kali-rolling`. Only the legacy/Kali generation can
> express that (`--distribution-binary kali-rolling`). On the 2025+ generation
> a warning is printed instead, and the image will point at the snapshot.

> **Note**
> The "updates" suite does not exist in Kali. The 2020-2024 generation calls
> that option `--updates`, while the 2025+ one calls it `--volatile`. Without
> it, `live-build` adds a non-existent `kali-rolling-updates` suite to the
> chroot's `sources.list`, and the build fails at `apt-get update`.

> **Note**
> The 2025+ generation defaults to the `sysvinit` init system, which conflicts
> with the `systemd-sysv` package of the Kali chroot. `--initsystem systemd` is
> passed explicitly to avoid that.

> **Note**
> The 2025+ generation installs the `live-boot` package inside the chroot.
> That package needs `initramfs-tools`, which conflicts with Kali's `dracut`
> (both provide the initramfs of the kernel). `./auto/config` therefore
> requests `initramfs-tools` explicitly, so that `apt` picks it over `dracut`.
> The Kali/legacy generation is left alone: it does not install `live-boot` at
> all, and Kali's live system is dracut-based.

> **Note**
> The 2025+ generation does not know about Kali's GRUB theme
> (`kali-config/common/bootloaders/grub-pc/theme/`), so images built with it
> boot with the default GRUB theme.

---

## How the Kali configuration tree is applied

`live-build` looks for a `config/` directory in the current working directory.
Since this repository needs to ship its own tree in Git, the tree lives in
`kali-config/` and is copied at configuration time:

```
kali-config/common/          ─┐
                              ├──►  config/  ──►  used by "lb build"
kali-config/variant-<name>/  ─┘
```

The copy is a *merge*: `variant-*` files overwrite the `common/` ones with the
same path. That is how a variant can, for example, replace the default
`package-lists/standard.list.chroot` with a smaller one.

Files that `live-build` understands include:

| Location | Effect |
|----------|--------|
| `package-lists/*.list.chroot` | packages installed in the chroot |
| `package-lists/*.list.binary` | packages installed in the *shipped* binary packages |
| `includes.chroot/` | files copied into the root filesystem |
| `includes.binary/` | files copied into the ISO/live filesystem |
| `includes.installer/` | files copied into the Debian Installer |
| `bootloaders/` | GRUB/Syslinux configuration and themes |
| `hooks/` | scripts executed at specific points of the build |
| `preseed/` | preseed file for the unattended installation |

---

## How the host distribution differences are handled

The host distribution only provides the *tooling*. The *content* of the image
is always Kali. To make that happen on a Debian or Ubuntu host:

| Concern | Handling |
|---------|----------|
| Package sources | The Kali repository is used, through `--mirror-bootstrap` and `--mirror-chroot` |
| Repository signatures | `/usr/share/keyrings/kali-archive-keyring.gpg`, installed by `install-deps.sh` and passed to `debootstrap` (or `--bootstrap-keyring`) |
| The "kali" distribution is unknown to `live-build` | A `debian-cd/<codename> -> sid` symlink is created by `./auto/config` |
| `live-build`'s default `--mode` follows the host OS | `--mode debian` is always passed |
| Kali's GRUB theme | Only used by the Kali/legacy generation |
| `qemu-user-binfmt` | Needed only for cross-building |

`install-deps.sh` also adds Kali's repository to the host with
`Pin-Priority: 100`, so that Kali's packages never take over the host's own
packages. `live-build` is the single exception: it is pinned at `1001`,
because Kali's fork is the reference implementation for this repository.

The pin is written **before** any package is installed. Otherwise APT would
pick Kali's version of the build dependencies (e.g. `grub-efi-amd64-bin`,
`base-files`), which either conflicts with the distribution's ones, or
silently turns the host into a Kali system.

---

## Inside the image

A Kali live ISO is a **hybrid** image: it boots from a CD/DVD, from a USB
stick, or from a virtual machine.

```
├── boot/
│   ├── grub/                 # UEFI (x86_64-efi) boot entries
│   └── grub-pc/              # BIOS boot entries
├── live/
│   ├── vmlinuz               # the kernel
│   ├── initrd.img            # the initramfs
│   ├── filesystem.squashfs   # the root filesystem (compressed)
│   └── boot.cfg              # the live-boot configuration
├── isolinux/                 # BIOS (isolinux/syslinux) boot menu
└── [Kali]/
    └── ...                   # the Debian Installer (Calibre)
```

The squashfs is mounted as an overlay on the live session: the system is
read-only, and every change is written to a temporary overlay (in RAM, or on
the USB stick when `persistence` is used).

> **Note**
> Some variants compress to a `live/filesystem.squashfs` larger than 4 GiB.
> `genisoimage` cannot represent such a file in a standard ISO-9660 image, so
> `build.sh` and `./auto/config` export `GENISOIMAGE_OPTIONS_EXTRA` with
> `-allow-limited-size`. The build succeeds and the ISO still boots, but it is
> not strictly ISO-9660 compliant.

---

## Troubleshooting

### "You need the Kali archive keyring"

```console
$ sudo ./install-deps.sh
```

### "You need live-build, but it is not installed"

```console
$ sudo ./install-deps.sh
```

### `lb config` complains about an unknown distribution

This is the `debian-cd` symlink. `./auto/config` creates it automatically when
the `live-build` data directory is writable. When it is not, it prints the
command to run manually:

```console
$ sudo ln -sf sid /usr/share/live/build/data/debian-cd/kali-rolling
```

### The build fails with "Exec format error"

You are cross-building and `qemu-user-binfmt` is missing:

```console
$ sudo apt-get install --no-install-recommends qemu-user-binfmt
```

### The build fails with `mount: /build/chroot/sys: permission denied`

`live-build` mounts a fresh `sysfs` on `chroot/sys`. A **rootless** container
cannot do that with the granular capabilities that `build-in-container.sh`
otherwise uses. The wrapper detects rootless Docker and switches to
`--privileged` automatically _(still confined by the rootless user namespace)_;
you can also request it explicitly:

```console
$ ./build-in-container.sh --privileged [...]
```

Rootless Podman is handled differently: the wrapper re-executes itself with
`sudo`, so the container is rootful. If you start the container by hand, add
`--privileged` as well.

### The build fails with `cpio: dev/console: Cannot mknod: Operation not permitted`

The Debian-Installer stage unpacks an initramfs that contains device nodes.
Creating them requires `CAP_MKNOD` **in the initial user namespace**, which
the kernel never grants inside a user namespace.

This still applies to a **rootless** container (rootless Docker, rootless
Podman), even with `--privileged`. The 2025+ generation of `live-build`
disables the Debian-Installer stage, so an image-only build _(such as
`--variant minimal`)_ can work there. For a full-featured image, use a rootful
container, or build directly on the host:

```console
$ sudo ./build.sh --variant minimal
```

### The host's packages got replaced by Kali's ones

The APT pinning was not in place when the build dependencies were installed.
`install-deps.sh` writes it before installing anything; if you changed the
pinning by hand, restore it and re-run the setup:

```console
$ sudo rm -f /etc/apt/preferences.d/kali.pref
$ sudo ./install-deps.sh
```

### Inspecting a failed build

Keep the artifacts around and re-run:

```console
$ sudo ./build.sh --keep --variant minimal
$ sudo chroot ./chroot
$ sudo cat ./chroot/debootstrap/debootstrap.log
```

### Comparing two builds

The image is reproducible enough to be compared, but a few files always differ
(host keys, package indexes, `plocate` databases, ...). See the list in
`./build-in-container.sh` for the exact exclusions.

---

## References

- [live-build manual](https://live-team.pages.debian.net/live-manual/html/live-manual/index.en.html)
- [Kali: Build a custom Kali ISO](https://www.kali.org/docs/development/live-build-a-custom-kali-iso/)
- [Kali: Dojo - mastering live-build](https://www.kali.org/docs/development/dojo-mastering-live-build/)
- [Kali's build-scripts](https://gitlab.com/kalilinux/build-scripts)
- [Kali's fork of live-build](https://gitlab.com/kalilinux/packages/live-build)
