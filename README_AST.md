# kali-live-ubuver

[Español](README.md) · [English](README_EN.md) · [Bable/Asturianu](README_AST.md) · [Guía ES](GUIA_DIDACTICA.md) · [Guía EN](GUIA_DIDACTICA_EN.md) · [Guía AST](GUIA_DIDACTICA_AST.md)

> Documentación en castellán, inglés y bable/asturianu.

## Descripción

These are the same build-scripts that the Kali team uses to generate the official Kali Linux base images, found on kali.org/get-kali/, adapted to also run on Ubuntu and Debian-based hosts.

## Ficheros principales

- `build-in-container.sh`
- `build.sh`
- `install-deps.sh`
- `packaging/build-package.sh`


## Requisitos

- Git y un terminal con Bash (Linux, macOS o WSL).
- Python 3 o PowerShell, según el script.
- Permisos d’execución: `chmod +x *.sh`.

## Instalación

```bash
git clone https://github.com/kali-live-ubuver.git
cd kali-live-ubuver
chmod +x *.sh scripts/*.sh 2>/dev/null || true
```

## Usu

```bash
git ca-certificates
```

Usa siempres `--help` pa ver les opciones reales.

## Espeyu automáticu

Sincronización bidireccional GitHub ↔ GitLab con GitHub Actions y GitLab CI. Los tokens guárden(se) como secretos (`GITLAB_TOKEN` en GitHub, `GH_TOKEN` en GitLab).

- GitHub: `kali-live-ubuver`
- GitLab: `essential_repos/kali-live-ubuver`

Pa forzar una sincronización manual, executa `scripts/mirror-to-gitlab.sh` o `scripts/mirror-to-github.sh`.

## Llicencia

Mira el ficheru `LICENSE` del repositoriu.
