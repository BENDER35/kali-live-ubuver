#!/usr/bin/env bash
#
# $ ./$0
# $ ./$0 --version 1.0.0
# $ ./$0 --output-dir /tmp/packages
#
# Builds the distribution packages of this repository:
#   - a Debian package (.deb), installing the build-scripts
#   - a source archive (.zip), with the whole repository
#
# REF:
#   - https://www.debian.org/doc/packaging-manuals/
#   - https://wiki.debian.org/DebianPackage
#

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Environment
#

set -euEo pipefail
trap 'echo "ERROR: ${BASH_SOURCE[0]}:${LINENO} (status ${?})" >&2' ERR

cd "$( dirname "$( readlink -f "${BASH_SOURCE[0]}" )" )/.."

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Variables
#

PACKAGE_NAME="kali-live-ubuver"
MAINTAINER="Kali Live ubuver maintainers <maintainer@example.com>"
HOMEPAGE="https://gitlab.com/essential_repos/kali-live-ubuver"
SECTION="utils"
PRIORITY="optional"
ARCH="all"
DESCRIPTION="Kali Linux live ISO build-scripts, usable on Kali, Debian and Ubuntu hosts"

VERSION=""
OUT_DIR="${PWD}/output/packages"
BUILD_DIR="${PWD}/.build/package"

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Functions
#

if [ -t 1 ] && [ -t 2 ]; then
  b() { tput bold; echo -n "${*}"; tput sgr0; }
else
  b() { echo -n "${*}"; }
fi

point() { echo " * ${*}"; }
warn()  { echo "WARNING: ${*}" 1>&2; }
fail()  { echo "ERROR: ${*}" 1>&2; exit 1; }
info()  { echo "${*}"; }

## default_version - guess the version from the git tags
default_version() {
  local _version=""

  if git rev-parse --git-dir >/dev/null 2>&1; then
    _version=$( git describe --tags --abbrev=0 2>/dev/null || true )
    _version="${_version#v}"
  fi

  [ -n "${_version}" ] || _version="1.0.0"

  echo "${_version}"
}

## need <cmd> - make sure a command is available
need() {
  command -v "$1" >/dev/null 2>&1 \
    || fail "Missing required command: $1"
}

## copy_tree <src> <dst> - copy the files that go into the package
copy_tree() {
  local _src="$1"
  local _dst="$2"

  mkdir -pv "${_dst}"

  local _item=
  for _item in build.sh build-in-container.sh install-deps.sh auto kali-config docs packaging \
               Dockerfile README.md README.es.md LICENSE .gitignore .gitlab-ci.yml .yamllint; do
    [ -e "${_src}/${_item}" ] || continue
    cp -rT "${_src}/${_item}" "${_dst}/${_item}"
  done

  ## The package tree is a copy of the scripts, not of the build artifacts
  chmod 0755 "${_dst}/build.sh" "${_dst}/build-in-container.sh" "${_dst}/install-deps.sh" 2>/dev/null || true
  chmod 0755 "${_dst}/auto/"* 2>/dev/null || true

  return 0
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Parse & validate arguments
#

while [ "${#}" -gt 0 ]; do
  case "${1}" in
    -h|--help)
      cat <<EOF
Usage: $( basename "${0}" ) [OPTIONS]

Build the distribution packages of this repository (.deb and .zip).

Options:
      --version VERSION   Version of the packages (default: latest git tag)
      --output-dir DIR    Where to write the packages (default: ${OUT_DIR})
  -h, --help             Show this help and exit
EOF
      exit 0
      ;;
    --version)      VERSION="${2:-}"; shift 2 ;;
    --version=*)    VERSION="${1#*=}"; shift ;;
    --output-dir)   OUT_DIR="${2:-}"; shift 2 ;;
    --output-dir=*) OUT_DIR="${1#*=}"; shift ;;
    *)              fail "Unknown option: ${1}" ;;
  esac
done

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Main
#

need dpkg-deb
need zip

[ -n "${VERSION}" ] || VERSION="$( default_version )"
[ -n "${VERSION}" ] || fail "Cannot determine the version"

OUT_DIR="${OUT_DIR%/}"
OUT_DIR="$( realpath -m -- "${OUT_DIR}" )"
mkdir -pv "${OUT_DIR}"

info "Building ${PACKAGE_NAME} ${VERSION}"

#
## The .deb package
#

DEB_ROOT="${BUILD_DIR}/deb"
DEB_NAME="${PACKAGE_NAME}_${VERSION}_${ARCH}.deb"

rm -rf "${BUILD_DIR}"
mkdir -pv "${DEB_ROOT}/DEBIAN"
mkdir -pv "${DEB_ROOT}/usr/share/${PACKAGE_NAME}"
mkdir -pv "${DEB_ROOT}/usr/bin"

point "Preparing the package tree"
copy_tree "${PWD}" "${DEB_ROOT}/usr/share/${PACKAGE_NAME}"

## The wrapper, so that "kali-live-build" can be called from anywhere
cat > "${DEB_ROOT}/usr/bin/kali-live-build" <<EOF
#!/bin/sh
## Wrapper around ${PACKAGE_NAME}'s ./build.sh
exec /usr/share/${PACKAGE_NAME}/build.sh "\$@"
EOF
chmod 0755 "${DEB_ROOT}/usr/bin/kali-live-build"

cat > "${DEB_ROOT}/usr/bin/kali-live-install-deps" <<EOF
#!/bin/sh
## Wrapper around ${PACKAGE_NAME}'s ./install-deps.sh
exec /usr/share/${PACKAGE_NAME}/install-deps.sh "\$@"
EOF
chmod 0755 "${DEB_ROOT}/usr/bin/kali-live-install-deps"

## The control file
cat > "${DEB_ROOT}/DEBIAN/control" <<EOF
Package: ${PACKAGE_NAME}
Version: ${VERSION}
Section: ${SECTION}
Priority: ${PRIORITY}
Architecture: ${ARCH}
Maintainer: ${MAINTAINER}
Homepage: ${HOMEPAGE}
Description: ${DESCRIPTION}
 These are the same build-scripts that the Kali team uses to generate the
 official Kali Linux live images, adapted to also run on Debian and Ubuntu
 hosts.
 .
 The Kali archive keyring and a recent "live-build" are required on the host.
 Both can be installed with "kali-live-install-deps".
EOF

cat > "${DEB_ROOT}/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e

case "\$1" in
  configure)
    echo "${PACKAGE_NAME}: the build scripts are in /usr/share/${PACKAGE_NAME}"
    echo "${PACKAGE_NAME}: run 'kali-live-install-deps' to install the build dependencies"
    ;;
esac

exit 0
EOF
chmod 0755 "${DEB_ROOT}/DEBIAN/postinst"

cat > "${DEB_ROOT}/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e

exit 0
EOF
chmod 0755 "${DEB_ROOT}/DEBIAN/prerm"

## Keep the build tree's permissions sane
find "${DEB_ROOT}" -type d -exec chmod 0755 {} +
find "${DEB_ROOT}" -type f -exec chmod 0644 {} +
chmod 0755 "${DEB_ROOT}/DEBIAN/postinst" "${DEB_ROOT}/DEBIAN/prerm"
chmod 0755 "${DEB_ROOT}/usr/bin/kali-live-build" "${DEB_ROOT}/usr/bin/kali-live-install-deps"
chmod 0755 "${DEB_ROOT}/usr/share/${PACKAGE_NAME}"/*.sh 2>/dev/null || true
chmod 0755 "${DEB_ROOT}/usr/share/${PACKAGE_NAME}/auto/"* 2>/dev/null || true

point "Building ${DEB_NAME}"
dpkg-deb --build --root-owner-group "${DEB_ROOT}" "${OUT_DIR}/${DEB_NAME}" >/dev/null

#
## The .zip source archive
#

ZIP_NAME="${PACKAGE_NAME}_${VERSION}.zip"
ZIP_STAGE="${BUILD_DIR}/zip/${PACKAGE_NAME}_${VERSION}"

point "Preparing the source archive"
rm -rf "${ZIP_STAGE}"
mkdir -pv "${ZIP_STAGE}"
copy_tree "${PWD}" "${ZIP_STAGE}"

## The build artifacts are not part of the source
rm -rf "${ZIP_STAGE}/.build" "${ZIP_STAGE}/cache" "${ZIP_STAGE}/chroot" \
       "${ZIP_STAGE}/config" "${ZIP_STAGE}/local" "${ZIP_STAGE}/output" 2>/dev/null || true

point "Building ${ZIP_NAME}"
rm -f "${OUT_DIR}/${ZIP_NAME}"
( cd "${BUILD_DIR}/zip" && zip -qr "${OUT_DIR}/${ZIP_NAME}" "${PACKAGE_NAME}_${VERSION}" )

#
## Checksums
#

point "Generating the checksums"
( cd "${OUT_DIR}" \
  && sha256sum "${DEB_NAME}" "${ZIP_NAME}" > "${PACKAGE_NAME}_${VERSION}_sha256sum.txt" )

rm -rf "${BUILD_DIR}"

echo ""
point "Done:"
find "${OUT_DIR}" -maxdepth 1 -type f -name "${PACKAGE_NAME}_${VERSION}*" | sort | while IFS= read -r _f; do
  echo "   * ${_f}"
done
