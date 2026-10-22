#!/usr/bin/env bash
#
# $ sudo ./$0
# $ sudo ./$0 --distro-live-build
# $ sudo ./$0 --kali-live-build
#
# Installs the build dependencies for this repository, on a Kali Linux, Debian
# or Ubuntu host.
#
# REF:
#   - https://gitlab.com/kalilinux/build-scripts/kali-live
#   - https://www.kali.org/docs/development/live-build-a-custom-kali-iso/
#

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Environment
#

set -euEo pipefail
trap 'echo "ERROR: ${BASH_SOURCE[0]}:${LINENO} (status ${?})" >&2' ERR

cd "$( dirname "$( readlink -f "${BASH_SOURCE[0]}" )" )"

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Variables
#

## Options
KALI_LIVE_BUILD="auto"     # "auto" | "yes" | "no"
APT_UPDATE="false"

## Host detection
HOST_OS_ID=""
HOST_OS_NAME=""
HOST_OS_VERSION=""
HOST_OS_FAMILY=""

## Repositories
KALI_MIRROR="http://http.kali.org/kali"

## Packages
##   Base packages, needed by "live-build" to build an image
BASE_PACKAGES="\
apt-utils \
ca-certificates \
cpio \
debootstrap \
dosfstools \
dctrl-tools \
e2fsprogs \
grub-common \
grub-pc-bin \
isolinux \
librsvg2-bin \
memtest86+ \
mtools \
squashfs-tools \
syslinux \
syslinux-common \
syslinux-utils \
wget \
xz-utils \
zsync"

##   Architecture specific packages (the EFI bootloaders)
case "$( dpkg --print-architecture 2>/dev/null || echo amd64 )" in
  arm64)  ARCH_PACKAGES="grub-efi-arm64-bin" ;;
  armhf)  ARCH_PACKAGES="grub-efi-arm-bin" ;;
  *)      ARCH_PACKAGES="grub-efi-amd64-bin" ;;
esac

##   Needed only when cross-building (e.g. amd64 host, arm64 image)
QEMU_PACKAGES="qemu-user-binfmt"

##   Needed to install Kali's own "live-build" fork
KALI_LIVE_BUILD_PACKAGE="live-build"
KALI_LIVE_BUILD_PACKAGES="live-build"

##   APT configuration, written by this script
KALI_SOURCES="/etc/apt/sources.list.d/kali.list"
KALI_PREFERENCES="/etc/apt/preferences.d/kali.pref"

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Functions
#

## Output bold only if both stdout/stderr are opened on a terminal
if [ -t 1 ] && [ -t 2 ]; then
  b() { tput bold; echo -n "${*}"; tput sgr0; }
else
  b() { echo -n "${*}"; }
fi

point() { echo " * ${*}"; }
warn()  { echo "WARNING: ${*}" 1>&2; }
fail()  { echo "ERROR: ${*}" 1>&2; exit 1; }
info()  { echo "${*}"; }

## detect_os - detect the host operating system
detect_os() {
  local _os_release=""
  local _os_values=""

  if [ -r "/etc/os-release" ]; then
    _os_release="/etc/os-release"
  elif [ -r "/usr/lib/os-release" ]; then
    _os_release="/usr/lib/os-release"
  fi

  [ -n "${_os_release}" ] || fail "Cannot detect the host OS (/etc/os-release is missing)"

  ## Sourced in a subshell, so that ${VERSION}, ${VARIANT}, ... are not overwritten
  # shellcheck disable=SC1090
  _os_values=$( . "${_os_release}" 2>/dev/null || true; printf '%s\n' "${ID:-}" "${ID_LIKE:-}" "${NAME:-}" "${VERSION:-}" )

  HOST_OS_ID=$( printf '%s\n' "${_os_values}" | sed -n '1p' )
  local _id_like=
  _id_like=$( printf '%s\n' "${_os_values}" | sed -n '2p' )
  HOST_OS_NAME=$( printf '%s\n' "${_os_values}" | sed -n '3p' )
  HOST_OS_VERSION=$( printf '%s\n' "${_os_values}" | sed -n '4p' )

  [ -n "${HOST_OS_ID}" ] || HOST_OS_ID="unknown"
  [ -n "${HOST_OS_NAME}" ] || HOST_OS_NAME="${HOST_OS_ID}"

  case "${HOST_OS_ID}" in
    kali)
      HOST_OS_FAMILY="kali"
      ;;
    debian|ubuntu)
      HOST_OS_FAMILY="debian"
      ;;
    *)
      case " ${_id_like} " in
        *" kali "*)   HOST_OS_FAMILY="kali" ;;
        *" debian "*) HOST_OS_FAMILY="debian" ;;
        *)            HOST_OS_FAMILY="other" ;;
      esac
      ;;
  esac
}

## vrun <cmd> [args] - log the command, then execute it
vrun() { echo "+ ${*}"; "${@}"; }

## apt_install <packages> - install packages, without asking
apt_install() {
  DEBIAN_FRONTEND=noninteractive apt-get --quiet --yes install --no-install-recommends "${@}"
}

## install_kali_keyring - install Kali's archive keyring (needed by debootstrap)
install_kali_keyring() {
  local _pkg="kali-archive-keyring"

  if dpkg-query -W -f='${Status}' "${_pkg}" 2>/dev/null | grep -q "ok installed"; then
    point "${_pkg} is already installed"
    return 0
  fi

  point "Installing ${_pkg}"

  ## Available in the repositories configured on this host?
  if apt-get install --dry-run --quiet "${_pkg}" >/dev/null 2>&1; then
    apt_install "${_pkg}"
    return 0
  fi

  ## Not available: download it from Kali's repository
  info "  ...not available in the configured repositories, downloading it from ${KALI_MIRROR}"
  local _tmp
  _tmp="$( mktemp -d )"
  # shellcheck disable=SC2064
  trap "rm -rf '${_tmp}'" RETURN

  if ! wget --quiet --output-document="${_tmp}/Packages.gz" \
       "${KALI_MIRROR}/dists/kali-rolling/main/binary-amd64/Packages.gz"; then
    fail "Cannot download the Kali package index"
  fi

  local _record _url _sha
  _record=$( gzip -dc "${_tmp}/Packages.gz" | awk -v RS= "/(^|\n)Package: ${_pkg}\n/" )
  _url=$( echo "${_record}"  | awk "/^Filename:/ { print \$2; exit }" )
  _sha=$( echo "${_record}" | awk "/^SHA256:/ { print \$2; exit }" )

  [ -n "${_url}" ] || fail "Cannot find ${_pkg} in the Kali package index"

  wget --quiet --output-document="${_tmp}/${_pkg}.deb" "${KALI_MIRROR}/${_url}"
  echo "${_sha}  ${_tmp}/${_pkg}.deb" | sha512sum -c - >/dev/null 2>&1 \
    || echo "${_sha}  ${_tmp}/${_pkg}.deb" | sha256sum -c - >/dev/null \
    || fail "Checksum mismatch for ${_pkg}"
  vrun dpkg --install "${_tmp}/${_pkg}.deb"
}

## install_kali_live_build - install Kali's own fork of "live-build"
install_kali_live_build() {
  local _version

  _version=$( dpkg-query -f '${Version}' -W live-build 2>/dev/null || true )

  case "${_version}" in
    *+kali*)
      point "Kali's live-build (${_version}) is already installed"
      return 0
      ;;
  esac

  point "Installing Kali's live-build fork"

  ## Make sure Kali's repository is configured
  if ! apt-cache policy live-build 2>/dev/null | grep -qE "http\.kali\.org|kali\.download"; then
    point "Adding Kali's package repository"
    setup_kali_repository
  fi

  ## Make sure Kali's "live-build" is preferred over the distribution's one
  setup_kali_pinning

  apt_install "${KALI_LIVE_BUILD_PACKAGES}"

  ## Verify that Kali's fork has actually been installed
  _version=$( dpkg-query -f '${Version}' -W live-build 2>/dev/null || true )

  case "${_version}" in
    *+kali*)
      point "Kali's live-build (${_version}) installed"
      ;;
    *)
      fail "Kali's live-build fork is not installed (got '${_version:-none}'). Check the APT pinning in ${KALI_PREFERENCES}"
      ;;
  esac
}

## setup_kali_pinning - configure the APT pinning for Kali's repository.
##   Kali's packages must not take over the host's packages (the distribution's
##   own packages have a priority of 500, Kali's ones a priority of 100), but
##   Kali's "live-build" is the reference implementation for this repository,
##   so it always wins over the version shipped by the distribution.
setup_kali_pinning() {
  local _pref="${KALI_PREFERENCES}"

  if grep -q "^Package: ${KALI_LIVE_BUILD_PACKAGE}$" "${_pref}" 2>/dev/null; then
    return 0
  fi

  info "  ...writing ${_pref}"
  cat > "${_pref}" << EOF
Package: *
Pin: origin http.kali.org
Pin-Priority: 100

## Kali's own "live-build" is the reference implementation for this repository,
## so it always wins over the version shipped by the distribution
Package: ${KALI_LIVE_BUILD_PACKAGE}
Pin: origin http.kali.org
Pin-Priority: 1001
EOF
}

## setup_kali_repository - add Kali's package repository to this host
setup_kali_repository() {
  local _list="${KALI_SOURCES}"

  install_kali_keyring

  if [ ! -e "${_list}" ]; then
    info "  ...writing ${_list}"
    echo "deb ${KALI_MIRROR} kali-rolling main contrib non-free non-free-firmware" > "${_list}"
  fi

  setup_kali_pinning

  point "Updating the package index"
  vrun apt-get --quiet update
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Parse & validate arguments
#

while [ "${#}" -gt 0 ]; do
  case "${1}" in
    -h|--help)
      cat <<EOF
Usage: $( basename "${0}" ) [OPTIONS]

Install the build dependencies for this repository, on a Kali Linux, Debian or Ubuntu host.

Options:
      --kali-live-build     Force installing Kali's own "live-build" fork
      --distro-live-build   Force using the distribution's "live-build" package
      --update              Run "apt-get update" before installing
  -h, --help               Show this help and exit
EOF
      exit 0
      ;;
    --kali-live-build)     KALI_LIVE_BUILD="yes";  shift ;;
    --distro-live-build)   KALI_LIVE_BUILD="no";   shift ;;
    --update)              APT_UPDATE="true";      shift ;;
    *)                     fail "Unknown option: ${1}" ;;
  esac
done

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Main
#

[ "$( id -u )" -eq 0 ] \
  || fail "This script needs root privileges. Please run: sudo ${0}"

detect_os

case "${HOST_OS_FAMILY}" in
  kali)
    ;;
  debian)
    ;;
  *)
    fail "Unsupported host OS: ${HOST_OS_NAME} ${HOST_OS_VERSION} (Kali Linux, Debian and Ubuntu are supported)"
    ;;
esac

echo "Host OS: ${HOST_OS_NAME} ${HOST_OS_VERSION}"

## Should we use Kali's own "live-build" fork?
if [ "${KALI_LIVE_BUILD}" = "auto" ]; then
  if [ "${HOST_OS_FAMILY}" = "kali" ]; then
    KALI_LIVE_BUILD="yes"
  else
    KALI_LIVE_BUILD="yes"    # Kali's fork is the reference implementation, use it by default
  fi
fi

## Kali's repository and its APT pinning must be configured *before* anything
##   gets installed. Otherwise APT may pick Kali's version of the build
##   dependencies (e.g. "grub-efi-amd64-bin"), which conflicts with the
##   distribution's ones.
if [ "${HOST_OS_FAMILY}" != "kali" ]; then
  if [ "${KALI_LIVE_BUILD}" = "yes" ]; then
    point "Configuring Kali's package repository"
    setup_kali_repository
  else
    ## Only the keyring is needed: debootstrap uses it to verify the Kali
    ##   repositories. The packages themselves come from the distribution.
    install_kali_keyring
  fi
fi

## Update the package index
if [ "${APT_UPDATE}" = "true" ]; then
  point "Updating the package index"
  vrun apt-get --quiet update
fi

## Base packages
point "Installing the build dependencies"
# shellcheck disable=SC2086
apt_install ${BASE_PACKAGES}

## Architecture specific packages
# shellcheck disable=SC2086
apt_install ${ARCH_PACKAGES}

## Cross-building support
if dpkg-query -W -f='${Status}' qemu-user-binfmt 2>/dev/null | grep -q "ok installed"; then
  point "qemu-user-binfmt is already installed"
else
  point "Installing qemu-user-binfmt (cross-building support)"
  apt_install ${QEMU_PACKAGES}
fi

## Kali's archive keyring (needed by debootstrap, to verify the Kali repositories)
install_kali_keyring

## "live-build"
case "${KALI_LIVE_BUILD}" in
  yes)
    install_kali_live_build || fail "Cannot install Kali's live-build"
    ;;
  no)
    point "Using the distribution's live-build package"
    apt_install live-build
    ;;
esac

echo ""
point "Done. You can now build an image with: sudo ./build.sh"
