#!/usr/bin/env bash
#
# $ ./$0
# $ ./$0 --branch kali-rolling
# $ ./$0 -b kali-dev -v gnome -a arm64
# $ BUILD_MIRROR=http://kali.download/kali ./$0
# $ http_proxy= ./$0
# $ DEBUG=1 ./$0
#
# REF:
#   - https://gitlab.com/kalilinux/build-scripts/kali-installer
#   - https://gitlab.com/kalilinux/build-scripts/kali-live
#

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Environment
#

set -euEo pipefail
trap 'echo "ERROR: ${BASH_SOURCE[0]}:${LINENO} (status ${?})" >&2' ERR
trap 'cleanup_chroot; cleanup_perms' EXIT
trap 'cleanup_ps' INT TERM   # cleanup_fs is added once ${KEEP} is parsed

SCRIPT_DIR="$( dirname "$( readlink -f "${BASH_SOURCE[0]}" )" )"
cd "${SCRIPT_DIR}"


## Defaults
DEFAULT_ARCH="amd64"
DEFAULT_BRANCH="kali-rolling"
DEFAULT_BUILD_MIRROR="http://http.kali.org/kali"
DEFAULT_KALI_HOSTNAME="kali"
DEFAULT_KEEP="false"
DEFAULT_OUT_DIR="${PWD}/output"
DEFAULT_PACKAGES=
DEFAULT_VARIANT="default"

ARCH="${ARCH:-$DEFAULT_ARCH}"
BRANCH="${BRANCH:-$DEFAULT_BRANCH}"
BUILD_MIRROR="${BUILD_MIRROR:-$DEFAULT_BUILD_MIRROR}"
CHECK_ONLY="false"
DEBUG="${DEBUG:-}"
HOST_ARCH=$( dpkg --print-architecture 2>/dev/null || true )   # Alt: $( uname -m )
KALI_HOSTNAME="${KALI_HOSTNAME:-$DEFAULT_KALI_HOSTNAME}"
KEEP="${KEEP:-$DEFAULT_KEEP}"
if [ -n "${OUT_DIR:-}" ]; then
  _OUT_DIR_EXPLICIT=1
else
  _OUT_DIR_EXPLICIT=0
fi
OUT_DIR="${OUT_DIR:-$DEFAULT_OUT_DIR}"

## When installed from the .deb release, write the ISOs into the invoking
##   user's profile (~/output) instead of the package's own directory.
if [ "${_OUT_DIR_EXPLICIT:-0}" = "0" ] && [[ "${SCRIPT_DIR}" == /usr/share/* ]]; then
  if [ -n "${SUDO_UID:-}" ] && [ "${SUDO_UID}" != "0" ]; then
    _user_home="$( getent passwd "${SUDO_UID}" | cut -d: -f6 )"
  else
    _user_home="${HOME}"
  fi
  [ -n "${_user_home}" ] || _user_home="${HOME}"
  DEFAULT_OUT_DIR="${_user_home}/output"
  OUT_DIR="${DEFAULT_OUT_DIR}"
fi
OUT_FILENAME=
OUT_FILENAME_LOG=
PACKAGES="${PACKAGES:-$DEFAULT_PACKAGES}"
SNAP_SUPPORT="${SNAP_SUPPORT:-false}"
FLATPAK_SUPPORT="${FLATPAK_SUPPORT:-false}"
PLATFORM="image"
PROJECT="Live"
PROMPT="#"
SCRATCHPAD_DIR="${PWD}/chroot"   # Build working directory, becomes the chroot's "/". Not settable, live-build fixes this path
VARIANT="${VARIANT:-$DEFAULT_VARIANT}"
VERSION="${VERSION:-}"   # Its default value depends on ${BRANCH}  See: default_version()

## Host OS detection (see: detect_os)
HOST_OS_ID=""            # e.g. "kali", "debian", "ubuntu"
HOST_OS_NAME=""          # e.g. "Kali Linux", "Debian GNU/Linux", "Ubuntu"
HOST_OS_VERSION=""       # e.g. "2026.1", "12 (bookworm)", "26.04"
HOST_OS_FAMILY=""        # "kali", "debian" or "other"

## Installed "live-build" detection (see: detect_live_build)
LIVE_BUILD_FLAVOUR=""    # "kali" (Kali's fork), "legacy" (upstream 2020-2024), "modern" (upstream 2025+)
LIVE_BUILD_VERSION=""

## Host packages required to build an image
REQUIRED_PACKAGES="apt-utils debootstrap cpio ca-certificates wget"

## Apt caching proxies to auto-detect
KNOWN_CACHING_PROXIES="\
3142 apt-cacher-ng
8000 squid-deb-proxy"
DETECTED_CACHING_PROXY=

## Supported values
SUPPORTED_ARCHITECTURES="amd64 arm64 armhf"
SUPPORTED_BRANCHES="kali-rolling kali-dev kali-last-snapshot"
SUPPORTED_VARIANTS=$( for d in ./kali-config/variant-*/; do d="${d%/}"; echo "${d##*/variant-}"; done | paste -sd' ' )

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Functions
#

## display_help - print usage info and exit
display_help() {
  cat <<EOF
Usage: $( basename "${0}" ) [OPTIONS]

Build a Kali Linux ${PROJECT} ${PLATFORM}.

Build options:
  -a, --arch ARCH              Build an ${PLATFORM} for this architecture (default: $( b "${DEFAULT_ARCH}" ))
                               Supported: ${SUPPORTED_ARCHITECTURES}
  -b, --branch BRANCH          Kali branch used to build the ${PLATFORM} (default: $( b "${DEFAULT_BRANCH}" ))
                               Supported: ${SUPPORTED_BRANCHES}
  -k, --keep                   Keep intermediary build artifacts
  -m, --mirror URL             Mirror used to build the ${PLATFORM} (default: $( b "${DEFAULT_BUILD_MIRROR}" ))
  -o, --output DIR             Output directory (default: $( b "${DEFAULT_OUT_DIR}" ))
  -v, --variant VARIANT        Variant of ${PLATFORM} to build (default: $( b "${DEFAULT_VARIANT}" ))
                               Supported: ${SUPPORTED_VARIANTS}
  -x, --version VERSION        What to name the ${PLATFORM} release as (default: $( b "$( default_version )" ))
  -h, --help                   Show this help and exit

${PROJECT} options:
  -H, --hostname HOSTNAME      Set system host name (default: $( b "${DEFAULT_KALI_HOSTNAME}" ))
  -P, --packages PKGS          Install extra packages (comma/space separated list)
  -s, --snap                   Install snapd support (Snap Store)
  -f, --flatpak                Install Flatpak support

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
  $( basename "${0}" )
  $( basename "${0}" ) --branch kali-rolling
  $( basename "${0}" ) -b kali-dev -v gnome -a arm64
  $( basename "${0}" ) --check
EOF
  exit 0
}

## b <text> - bold-wrap text if writing to a TTY, else pass through
if [ -t 1 ] && [ -t 2 ]; then
  b() { tput bold; echo -n "${*}"; tput sgr0; }
else
  b() { echo -n "${*}"; }
fi

## vrun <cmd> [args] - log timestamped command, then execute it
##   Using pipes with vrun() doesn't work too well
vrun() { { echo -n "[$( date -u +'%H:%M:%S' )] ${PROJECT// /}:~${PROMPT} "; b "${*}"; echo; } 1>&2; "${@}" <&0 & child_pid=${!}; local _rc=0; wait "${child_pid}" || _rc=${?}; return "${_rc}"; }

## point <text> - print a bullet-prefixed line
point() { echo " * ${*}"; }
## warn <msg> - print WARNING-prefixed message to stderr
warn()  { echo "WARNING: ${*}" 1>&2; }
## fail <msg> - print ERROR-prefixed message to stderr and exit 1
fail()  { echo "ERROR: ${*}" 1>&2; exit 1; }
## debug <msg> - print DEBUG-prefixed message to stderr
debug() { [ -n "${DEBUG}" ] && echo "DEBUG: ${*}" 1>&2; return 0; }

## require_arg <flag> <value> - fail if value is empty
require_arg() {
  [ -n "${2:-}" ] || fail "Option ${1} requires an argument";
}

## fail_invalid <flag> <value> [extra...] - fail with "Invalid value 'X' for option Y (...)"
fail_invalid() {
  local _msg="Invalid value '${2}' for option ${1}"

  shift 2
  [ "${#}" -gt 0 ] \
    && _msg="${_msg} (${*})"
  fail "${_msg}"
}

## in_list <word> <list> - return 0 if word matches any item, else 1
in_list() {
  local _word="${1}"
  local _list="${2}"
  local _item=

  # shellcheck disable=SC2086  # ${list} is intentionally word-split
  for _item in ${_list}; do
    [ "${_item}" = "${_word}" ] \
      && return 0
  done
  return 1
}

## kali_message <title> - wrap piped lines in a kali-themed box with bold title
kali_message() {
  local _line=

  echo   "┏━━($( b "$*" ))"
  while IFS= read -r _line; do
    echo "┃ ${_line}"
  done
  echo   "┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
}

## default_version - return BRANCH minus "kali-" prefix (e.g. "last_snapshot" from "kali-last-snapshot")
default_version() {
  local _version="${BRANCH#kali-}"
  #[ -n "${CI_COMMIT_SHORT_SHA:-}" ] \
  #  && _version="${_version}_${CI_COMMIT_SHORT_SHA}"
  echo "${_version//-/_}";   # Alt: echo "${_version//-/_}_$( date -u +%Y_%m_%d )"
}

## live_version - return the Kali version that boots inside the built chroot
##   This is the VERSION_ID from the image's own /etc/os-release (e.g. 2026.3),
##   not the branch name used by default_version().
live_version() {
  local _file="${SCRATCHPAD_DIR}/etc/os-release"
  local _version=""

  [ -r "${_file}" ] || return 0

  _version=$( sed -n 's/^VERSION_ID=//p' "${_file}" | head -n 1 )
  _version="${_version//\"/}"
  _version="${_version//[[:space:]\/]/_}"

  echo "${_version}"
}

## out_filename [live_version] - build the final output filename
out_filename() {
  local _live_version="${1:-}"
  local _name="kali-linux-${VERSION}-${PROJECT,,}-${VARIANT,,}-${ARCH,,}"

  [ -n "${_live_version}" ] && _name="${_name}-${_live_version}"
  _name="${_name}.${OUT_EXT,,}"
  _name="${_name/-default-/-}"

  echo "${_name}"
}

## is_cross_build - return 0 if HOST_ARCH and ARCH require cross-architecture builds, else 1
is_cross_build() {
  [ "${HOST_ARCH}" != "${ARCH}" ]
}

## cleanup_ps - kill vrun() processes
cleanup_ps() {
  if [ -n "${child_pid:-}" ]; then
    #pkill -TERM -P "${child_pid}" 2>/dev/null || true
    kill -TERM "${child_pid}"     2>/dev/null || true
  fi
}

## cleanup_perms - chown ${OUT_DIR} back to non-root who ran ./build*.sh (matters more if ran with sudo)
cleanup_perms() {
  local _uid="${HOST_UID:-${SUDO_UID:-}}"
  local _gid="${HOST_GID:-${SUDO_GID:-${_uid}}}"

  [ -n "${_uid}" ]      || return 0
  [ -d "${OUT_DIR:-}" ] || return 0
  if [ "${KEEP}" = "true" ]; then
    find ./ -mindepth 1 -maxdepth 1 ! -name "${SCRATCHPAD_DIR##*/}" \
      -exec chown -R "${_uid}:${_gid}" {} + 2>/dev/null || true            # Skipping: $ chown -v [...]   ...too noisy   # See: ./.gitignore
  else
    #chown -R "${_uid}:${_gid}" "${SCRATCHPAD_DIR}/" 2>/dev/null || true   # In-case ${SCRATCHPAD_DIR} is outside repo   # Skipping: $ chown -v [...]   ...too noisy
    chown -R "${_uid}:${_gid}" ./ 2>/dev/null || true                      # Skipping: $ chown -v [...]   ...too noisy   # See: ./.gitignore
  fi
  chown -R "${_uid}:${_gid}" "${OUT_DIR}/" || true                         # In-case ${OUT_DIR} is outside repo          # Skipping: $ chown -v [...]   ...too noisy
}

## detect_container - return engine name if running in a container, else empty
detect_container() {
  local _engine=

  if [ -e /.dockerenv ]; then
    echo "docker"
    return
  fi

  if [ -e /run/.containerenv ]; then
    _engine=$( grep -oE '^engine="?[^"]*"?' /run/.containerenv 2>/dev/null \
                  | sed -E 's/^engine="?([^"]*)"?/\1/' \
                  | head -1 \
                || true )
    echo "${_engine:-podman}"
    return
  fi

  if [ -r /proc/1/environ ]; then
    _engine=$( tr '\0' '\n' < /proc/1/environ 2>/dev/null \
                  | sed -n 's/^container=//p' \
                  | head -1 )
    if [ -n "${_engine}" ]; then
      echo "${_engine}"
      return
    fi
  fi

  if [ -r /proc/1/cgroup ]; then
    _engine=$( grep -oE '(docker|containerd|podman|lxc|kubepods)' /proc/1/cgroup 2>/dev/null \
                  | head -1 \
                || true )
    if [ -n "${_engine}" ]; then
      echo "${_engine}"
      return
    fi
  fi

  return 0
}

## detect_apt_caching_proxy - return "PORT NAME" of a local apt-caching proxy, or empty
detect_apt_caching_proxy() {
  local _port=
  local _proxy=

  ## Use APT's configured proxy if set
  if [ -x /usr/bin/apt-config ]; then
    _proxy=$( apt-config dump --format '%v%n' Acquire::http::Proxy )
    _proxy="${_proxy%/}"
    [[ "${_proxy}" == *:*:* ]] && _port="${_proxy##*:}"
    if [[ "${_port}" =~ ^[0-9]+$ ]]; then
      echo "${_port} apt-config"
      return
    fi
  fi

  ## Attempt to detect well-known http caching proxies on localhost
  ##   See bash(1) section "REDIRECTION". This is not bullet-proof.
  while read -r _port _proxy; do
    ( : </dev/tcp/localhost/"${_port}" ) 2>/dev/null \
      || continue
    echo "${_port} ${_proxy}"
    return
  done <<< "${KNOWN_CACHING_PROXIES}"
}

## create_image - main magic
create_image() {
  ## REF: ./auto/config
  #echo "${BUILD_MIRROR}" | tee ./.mirror

  ## Build parameters for lb config
  ##   REF: ./auto/config
  ARGS=(
    --distribution "${BRANCH}"
    --parent-mirror-bootstrap "${BUILD_MIRROR}"
    --mirror-bootstrap "${BUILD_MIRROR}"
    --mirror-chroot "${BUILD_MIRROR}"             # The mirror used to BUILD the image (us, now)
    #--mirror-binary "${BUILD_MIRROR}"            # The mirror the SHIPPED image uses  (end-users) - aka ${IMAGE_MIRROR}
    --mirror-debian-installer "${BUILD_MIRROR}"
  )
  [ -n "${DEBUG}" ] && ARGS+=(--verbose --debug)
  ARGS+=(-- --variant "${VARIANT}")

  #
  ## Clean up
  #
  debug "Stage [1/4] - Clean up"
  cleanup_chroot "${SCRATCHPAD_DIR}"
  cleanup_fs force

  #
  ## Config
  #
  debug "Stage [2/4] - Config"
  ## genisoimage(1) cannot represent files >= 4 GiB in a standard ISO-9660
  ##   image by default. Kali's default/live variants ship a squashfs that
  ##   easily exceeds that limit, so allow limited-size (non-standard) files.
  : "${GENISOIMAGE_OPTIONS_EXTRA:=-allow-limited-size}"
  export GENISOIMAGE_OPTIONS_EXTRA
  vrun lb config -a "${ARCH}" "${ARGS[@]}"   # Alt: $ ./auto/config

  #
  ## Settings
  #
  debug "Stage [3/4] - Overwrite settings"
  vrun mkdir -pv ./config/includes.chroot/etc/live/config.conf.d/
  printf 'LIVE_HOSTNAME="%s"\n' "${KALI_HOSTNAME}" | tee config/includes.chroot/etc/live/config.conf.d/zzz-hostname.conf

  if [ -n "${PACKAGES}" ]; then
    vrun mkdir -pv ./config/package-lists/
    ## One package per line (${PACKAGES} is already sorted, de-duped and ", " separated)
    tr ', ' '\n' <<< "${PACKAGES}" | awk 'NF' | tee ./config/package-lists/zzz-packages.list.chroot
  fi

  #
  ## Build
  #
  debug "Stage [4/4] - Build"
  vrun lb build    # Alt: $ ./auto/build   ...which this repo does not ship, only ./auto/clean and ./auto/config (Should get generated later)

  #
  ## Done
  #
  debug "Moving files"
  ## Modern (2025+) live-build names the image "binary.hybrid.iso", whereas the
  ##   legacy/Kali fork names it "live-image-<arch>.hybrid.iso". Accept both.
  _image_file=""
  for _candidate in ./live-image-*."${OUT_EXT}" ./binary.hybrid."${OUT_EXT}" ./binary."${OUT_EXT}"; do
    [ -e "${_candidate}" ] || continue
    _image_file="${_candidate}"
    break
  done
  [ -n "${_image_file}" ] || fail "No built image found (expected live-image-*.${OUT_EXT} or binary.hybrid.${OUT_EXT})"

  ## The version that will be reported by the live system itself, e.g. 2026.3
  ##   from the image's /etc/os-release. Append it after the architecture.
  local _live_version=""
  _live_version="$( live_version )"
  if [ -n "${_live_version}" ]; then
    OUT_FILENAME="$( out_filename "${_live_version}" )"
    point "Live Kali version: $( b "${_live_version}" )"
  else
    warn "Could not determine the live Kali version; output name will not include it"
  fi

  vrun mv -fv "${_image_file}" "${OUT_DIR}/${OUT_FILENAME}"
}

## detect_os - detect the host operating system
##   Sets: ${HOST_OS_ID}, ${HOST_OS_NAME}, ${HOST_OS_VERSION}, ${HOST_OS_FAMILY}
##   REF: https://www.freedesktop.org/software/systemd/man/latest/os-release.html
detect_os() {
  local _os_release=""
  local _os_values=""

  if [ -r "/etc/os-release" ]; then
    _os_release="/etc/os-release"
  elif [ -r "/usr/lib/os-release" ]; then
    _os_release="/usr/lib/os-release"
  fi

  if [ -z "${_os_release}" ]; then
    HOST_OS_ID="unknown"
    HOST_OS_NAME="unknown"
    HOST_OS_VERSION=""
    HOST_OS_FAMILY="other"
    return 0
  fi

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
  HOST_OS_FAMILY="other"

  case "${HOST_OS_ID}" in
    kali)
      HOST_OS_FAMILY="kali"
      ;;
    debian|ubuntu)
      HOST_OS_FAMILY="debian"
      ;;
    *)
      ## Derivatives: Parrot, Devuan, Kali-based, Ubuntu-based, ...
      case " ${_id_like} " in
        *" kali "*)
          HOST_OS_FAMILY="kali"
          ;;
        *" debian "*)
          HOST_OS_FAMILY="debian"
          ;;
      esac
      ;;
  esac
}

## detect_live_build - detect the installed "live-build" package
##   Sets: ${LIVE_BUILD_FLAVOUR}, ${LIVE_BUILD_VERSION}
##   "kali"    - Kali's own fork of live-build (used by the Kali team)
##   "legacy"  - upstream live-build, 2020-2024 generation (Debian bookworm/trixie)
##   "modern"  - upstream live-build, 2025+ generation (Debian sid, Ubuntu 25.10+)
detect_live_build() {
  LIVE_BUILD_VERSION="$( dpkg-query -f '${Version}' -W live-build 2>/dev/null || true )"

  if [ -z "${LIVE_BUILD_VERSION}" ]; then
    LIVE_BUILD_FLAVOUR="missing"
    return 1
  fi

  ## The 2025+ generation ships "lb_config", the older ones ship "config"
  if [ -f "/usr/lib/live/build/lb_config" ]; then
    LIVE_BUILD_FLAVOUR="modern"
  elif [ -f "/usr/lib/live/build/config" ]; then
    LIVE_BUILD_FLAVOUR="legacy"
  else
    LIVE_BUILD_FLAVOUR="unknown"
  fi

  ## Kali's fork is based on the older generation, but patches it
  case "${LIVE_BUILD_VERSION}" in
    *+kali*)
      LIVE_BUILD_FLAVOUR="kali"
      ;;
  esac

  debug "live-build: ${LIVE_BUILD_VERSION} (${LIVE_BUILD_FLAVOUR})"
  return 0
}

## install_deps - install the build dependencies on this host
install_deps() {
  local _script="${PWD}/install-deps.sh"

  if [ ! -e "${_script}" ]; then
    fail "Cannot find ${_script}"
  fi

  if [ "$( id -u )" -ne 0 ]; then
    fail "Installing the dependencies requires root privileges. Please run: sudo ./install-deps.sh"
  fi

  exec "${_script}"
}

## check_os - check the host
check_os() {
  detect_os

  case "${HOST_OS_FAMILY}" in
    kali)
      debug "OS: ${HOST_OS_NAME} ${HOST_OS_VERSION}"
      ;;
    debian)
      debug "OS: ${HOST_OS_NAME} ${HOST_OS_VERSION}"
      ;;
    *)
      fail "Unsupported host OS: ${HOST_OS_NAME} ${HOST_OS_VERSION} (Kali Linux, Debian and Ubuntu are supported)"
      ;;
  esac

  if ! detect_live_build; then
    fail "You need live-build, but it is not installed. Run: sudo ./install-deps.sh"
  fi

  case "${LIVE_BUILD_FLAVOUR}" in
    kali)
      require_package live-build "1:20250814+kali2"
      ;;
    legacy)
      require_package live-build "20230502"
      ;;
    modern)
      ## Some distributions use their own versioning scheme (e.g. Ubuntu's
      ##   "3.0~a57-1ubuntu54"), so the version is only checked when it looks
      ##   like an upstream, date-based one
      case "${LIVE_BUILD_VERSION}" in
        *20[0-9][0-9][0-9][0-9][0-9][0-9]*)
          require_package live-build "20250505"
          ;;
        *)
          debug "Skipping the live-build version check (${LIVE_BUILD_VERSION})"
          ;;
      esac
      ;;
    *)
      fail "Unrecognized live-build installation (${LIVE_BUILD_VERSION}), please install it with: sudo ./install-deps.sh"
      ;;
  esac

  ## The Kali archive keyring is needed by debootstrap, to verify the Kali repositories
  if [ ! -e "/usr/share/keyrings/kali-archive-keyring.gpg" ]; then
    fail "You need the Kali archive keyring (/usr/share/keyrings/kali-archive-keyring.gpg). Run: sudo ./install-deps.sh"
  fi

  ## Host packages needed by live-build, to build an image
  local _pkg=
  for _pkg in ${REQUIRED_PACKAGES}; do
    if ! dpkg-query -W "${_pkg}" >/dev/null 2>&1; then
      fail "You need the '${_pkg}' package. Run: sudo ./install-deps.sh"
    fi
  done
  unset _pkg
}

## valid_hostname <name> - check name is letters/digits/hyphens, no leading/trailing hyphen
valid_hostname() {
  ## See hostname(7) and netcfg/netcfg-common.c from debian-installer
  local _name="${1}"

  [[ "${_name}" =~ ^[A-Za-z0-9-]+$ ]] \
    || return 1

  ## Alt: [[ "${_name}" =~ ^-|-$ ]]
  [[ "${_name}" == -* || "${_name}" == *- ]] \
    && return 1

  return 0
}

## cleanup_fs [force] - rm temp files
cleanup_fs() {
  if [ "${1:-}" != "force" ] && [ "${KEEP}" = "true" ]; then
    debug "Skipping cleanup_fs"
    return 0
  fi

  ## Unmount any leftover chroot mounts before purging (otherwise rm -rf
  ##   leaves a builder-owned directory behind that debootstrap later reuses)
  cleanup_chroot "${SCRATCHPAD_DIR}"
  vrun lb clean --purge   # Alt: $ ./auto/clean

  ## See: ./.gitignore
  vrun rm -rf "${PWD}/.build/"
  vrun rm -rf "${PWD}/binary/"
  vrun rm -rf "${PWD}/cache/"
  vrun rm -rf "${PWD}/chroot/"
  vrun rm -rf "${PWD}/config/"
  vrun rm -rf "${PWD}/local/"
  vrun rm -rf "${PWD}/.lock"
  vrun rm -rf "${PWD}/.mirror"
  vrun rm -rf "${PWD}"/binary.*
  vrun rm -rf "${PWD}"/chroot.*
  vrun rm -rf "${PWD}"/live-image-*
}

## cleanup_chroot <SCRATCHPAD_DIR> - umount chroot
cleanup_chroot() {
  local _r="${1:-$SCRATCHPAD_DIR}"   # Falls back to ${SCRATCHPAD_DIR} when called with no argument
  [ -n "${_r}" ] || return 0

  ## Reverse order of being mounted
  for _m in dev/pts dev proc sys; do
    if mountpoint -q "${_r}/${_m}" 2>/dev/null; then
      umount -lv "${_r}/${_m}" 2>/dev/null || true
    fi
  done
}

## require_package <pkg> <version> - check package minimum version
require_package() {
  local _pkg=${1}
  local _required_version=${2}
  local _pkg_version=

  _pkg_version=$( dpkg-query -f '${Version}' -W "${_pkg}" 2>/dev/null || true )

  if [ -z "${_pkg_version}" ]; then
    fail "You need ${_pkg} (>= ${_required_version}), but it is not installed"
  elif dpkg --compare-versions "${_pkg_version}" lt "${_required_version}"; then
    fail "You need ${_pkg} (>= ${_required_version}), you have ${_pkg_version}"
  else
    debug "Passing: ${_pkg} (>= ${_required_version}), you have ${_pkg_version}"
  fi
}

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Parse & validate arguments
#

while [ "${#}" -gt 0 ]; do
  ## "Fix" any user-input
  case "${1}" in
    ## Boolean flags, behave as if the user just toggled them
    --help=*|--keep=*|--snap=*|--flatpak=*)
        set -- "${1%%=*}" "${@:2}" ;;
    ## Pre-normalize, drop "=".
    ##   E.g.: "--foo=bar" -> "--foo bar"
    --*=*)
        set -- "${1%%=*}" "${1#*=}" "${@:2}" ;;
  esac

  case "${1}" in
    -a|--arch)             require_arg "${1}" "${2:-}"; ARCH="${2}";                 shift 2 ;;
    -b|--branch)           require_arg "${1}" "${2:-}"; BRANCH="${2}";               shift 2 ;;
    -h|--help)             display_help ;;
    -H|--hostname)         require_arg "${1}" "${2:-}"; KALI_HOSTNAME="${2}";        shift 2 ;;
    -k|--keep)             KEEP=true;                                                shift ;;
    -m|--mirror)           require_arg "${1}" "${2:-}"; BUILD_MIRROR="${2}";         shift 2 ;;
    -o|--output)           require_arg "${1}" "${2:-}"; OUT_DIR="${2}";              shift 2 ;;
    -P|--packages)         require_arg "${1}" "${2:-}"; PACKAGES="${PACKAGES} ${2}"; shift 2 ;;
    -s|--snap)             SNAP_SUPPORT=true;                                         shift ;;
    -f|--flatpak)          FLATPAK_SUPPORT=true;                                      shift ;;
    -v|--variant)          require_arg "${1}" "${2:-}"; VARIANT="${2}";              shift 2 ;;
    -x|--version)          require_arg "${1}" "${2:-}"; VERSION="${2}";              shift 2 ;;
    --check)               CHECK_ONLY="true";                                        shift ;;
    --install-deps)        install_deps;                                            shift ;;
    *)                     fail "Unknown option: ${1}" ;;
  esac
done

## Handle trap as ${KEEP} is now defined
trap 'cleanup_ps; cleanup_fs' INT TERM

## Normalize ARCH
case "${ARCH,,}" in
  x64|x86_64|x86-64|amd64)
    ARCH=amd64
    ;;
  arm64|aarch64)
    ARCH=arm64
    ;;
  armhf|armv7l|armv7|armv6l)
    ARCH=armhf
    ;;
esac

## Normalize BRANCH
case ${BRANCH,,} in
  kali-last-release|kali-last-snapshot)
    BRANCH=kali-last-snapshot
    ;;
esac

## Normalize OUT_DIR
OUT_DIR="${OUT_DIR%/}"

## Normalize BUILD_MIRROR
BUILD_MIRROR="${BUILD_MIRROR%/}/"

## Optional Snap/Flatpak support
if [ "${SNAP_SUPPORT}" = "true" ]; then
  PACKAGES="${PACKAGES} snapd"
fi
if [ "${FLATPAK_SUPPORT}" = "true" ]; then
  PACKAGES="${PACKAGES} flatpak"
fi

## Normalize PACKAGES
mapfile -t _pkgs < <( tr ', ' '\n' <<< "${PACKAGES}" | LC_ALL=C sort -u | awk 'NF' )
printf -v PACKAGES '%s, ' "${_pkgs[@]}"
PACKAGES="${PACKAGES%, }"
unset _pkgs

## VERSION depends on other vars, set it now
[ -n "${VERSION}" ] || VERSION="$( default_version )"

## Validate VERSION - it ends up in OUT_FILENAME, so a "/" would escape ${OUT_DIR}
[[ "${VERSION}" == *[[:space:]/]* ]] \
  && fail_invalid -x "${VERSION}" "must not contain spaces or '/'"

## Validate BUILD_MIRROR - it gets handed to apt/debootstrap, where a malformed URL fails late and opaquely
[[ "${BUILD_MIRROR}" =~ ^[A-Za-z][A-Za-z0-9+.-]*://[^[:space:]]+$ ]] \
  || fail_invalid -m "${BUILD_MIRROR}" "must be a URL with no spaces (e.g. http://host/path)"

## Filename structure for final file
if [ "${ARCH}" = "armhf" ]; then
  OUT_EXT=img
else
  OUT_EXT=iso
fi
OUT_FILENAME="$( out_filename )"    # The live Kali version is appended after the build
OUT_FILENAME_LOG="${OUT_FILENAME}"

## Validate options against the supported lists
## Method #1
#echo "${SUPPORTED_ARCHITECTURES}" | grep -qw "${ARCH}"    \
#  || fail "Unsupported architecture: ${ARCH} (must be one of: ${SUPPORTED_ARCHITECTURES})"
## Method #2
#echo "${SUPPORTED_ARCHITECTURES}" | grep -qw "${ARCH}" \
#  || fail_invalid -a "${ARCH}" "must be one of: ${SUPPORTED_ARCHITECTURES}"
## Method #3
in_list "${ARCH}" "${SUPPORTED_ARCHITECTURES}" \
  || fail_invalid -a "${ARCH}"

in_list "${BRANCH}" "${SUPPORTED_BRANCHES}" \
  || fail_invalid -b "${BRANCH}"

in_list "${VARIANT}" "${SUPPORTED_VARIANTS}" \
  || fail_invalid -v "${VARIANT}"

valid_hostname "${KALI_HOSTNAME}" \
  || fail_invalid -H "${KALI_HOSTNAME}" "must contain only letters, digits and hyphens"

## Host OS checks
check_os

## Attempt to detect well-known http caching proxies on localhost
##   ...only if user didn't override --mirror or if http_proxy environment variable is set
##   - [ -v http_proxy ]                  - isn't always supported (bash >= 4.2, ~2011?)
##   - [ -z ${http_proxy:-} ]             - doesn't behave if "$ http_proxy= ./build.sh" (will try detect, rather than empty the value)
##   - [ $( env | grep '^http_proxy=' ) ] - looks messy
if [ "${BUILD_MIRROR%/}" = "${DEFAULT_BUILD_MIRROR%/}" ] && [ ! -v http_proxy ]; then
  ## Use a proxy to speed up, if available
  DETECTED_CACHING_PROXY="$( detect_apt_caching_proxy )"
  if [ -n "${DETECTED_CACHING_PROXY}" ]; then
    read -r _port _proxy <<< "${DETECTED_CACHING_PROXY}"
    debug "Detected apt caching proxy: $( b "${_proxy}" ) on port $( b "${_port}" )"
    ## TODO: Docker, "host.docker.internal" support
    export http_proxy="http://127.0.0.1:${_port}"
    unset _port _proxy
  fi
fi

## Need to be root
if [ "$( id -u )" -ne 0 ]; then
  PROMPT="$"
  warn "This script requires certain privileges"
  warn "Please consider running it using the root user"
  echo ""
fi

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Overview
#

_cross_build=""
is_cross_build && _cross_build=", so $( b "cross-building ${ARCH} ${PLATFORM}" )"

_env=$( detect_container )
if [ -n "${_env}" ]; then
  _env="container ($( b "${_env}" ))"
elif command -v systemd-detect-virt >/dev/null 2>&1; then
  _virt=$( systemd-detect-virt 2>/dev/null || true )   # prints "none" and exits 1 when not virtualised
  [ "${_virt}" = "none" ] && _virt="bare metal"
  _env="host ($( b "${_virt}" ))"
else
  _env="host"
fi

{
point "Building a Kali Linux $( b "${PROJECT} ${PLATFORM}" ) for $( b "${ARCH}" ) architecture"
echo "# System:"
point "Build environment is $( b "${_env}" )"
point "Host architecture is $( b "${HOST_ARCH}" )${_cross_build}"
point "Host OS           : $( b "${HOST_OS_NAME}" ) $( b "${HOST_OS_VERSION}" )"
point "live-build        : $( b "${LIVE_BUILD_VERSION}" ) ($( b "${LIVE_BUILD_FLAVOUR}" ))"

echo "# Build:"
point "Branch              : $( b "${BRANCH}" )"
point "Build mirror        : $( b "${BUILD_MIRROR}" )"
point "Keep temporary files: $( b "${KEEP}" )"
point "Output              : $( b "${OUT_DIR}/${OUT_FILENAME}" ) (live Kali version appended after build)"
point "Variant             : $( b "${VARIANT}" )"
point "Version             : $( b "${VERSION}" )"

echo "# ${PROJECT}:"
point "Additional packages :${PACKAGES:+ $( b "${PACKAGES}" )}"
point "Hostname            : $( b "${KALI_HOSTNAME}" )"

echo "# Proxy configuration:"
if [ -n "${DETECTED_CACHING_PROXY}" ]; then
  read -r _port _proxy <<< "${DETECTED_CACHING_PROXY}"
  point "Detected caching proxy $( b "${_proxy}" ) on port $( b "${_port}" )"
elif [ -n "${http_proxy:-}" ]; then
  point "Using proxy via environment variable: $( b "http_proxy=${http_proxy}" )"
elif [ "${DEFAULT_BUILD_MIRROR%/}" != "${BUILD_MIRROR%/}" ]; then
  point "$( b "Skipping detecting" ) apt caching proxy (custom build-mirror)"
else
  point "$( b "No apt caching proxy" ) detected"
fi
} | kali_message "Kali ${PROJECT} ${PLATFORM}"
unset _cross_build _env _virt _port _proxy

## Only check the host setup, do not build anything
if [ "${CHECK_ONLY}" = "true" ]; then
  echo ""
  point "$( b "Host setup looks good" ) - ${HOST_OS_NAME} ${HOST_OS_VERSION}, live-build ${LIVE_BUILD_VERSION} (${LIVE_BUILD_FLAVOUR})"
  exit 0
fi

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Build
#

## Prepare output directory
vrun mkdir -pv "${OUT_DIR}/"

## Capture all output, stdout & stderror, from here on out into a file
exec &> >( tee -a "${OUT_DIR}/${OUT_FILENAME}.log" )

## Do magic
create_image

## Keep the log file name in sync with the final image name
if [ "${OUT_FILENAME_LOG:-}" != "${OUT_FILENAME}" ] \
   && [ -f "${OUT_DIR}/${OUT_FILENAME_LOG}.log" ]; then
  mv -f "${OUT_DIR}/${OUT_FILENAME_LOG}.log" "${OUT_DIR}/${OUT_FILENAME}.log"
fi

## Compress
##   ...N/A - no --zip flag here, the image ships as-is

cleanup_fs

## Checksum
( cd "${OUT_DIR}" \
  && find . -maxdepth 1 -type f -name "${OUT_FILENAME}*" ! -name '*.log' ! -name '*.sha512sum' -print0 \
    | while IFS= read -r -d '' _f; do
        _f="${_f#./}"
        vrun sha512sum "${_f}" | tee "${_f}.sha512sum"
      done )
  #&& vrun sha512sum "${OUT_FILENAME}" | tee "${OUT_FILENAME}.sha512sum" )

# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

#
## Finish
#

cat << EOF
..............
            ..,;:ccc,.
          ......''';lxO.
.....''''..........,:ld;
           .';;;:::;,,.x,
      ..'''.            0Xxoc:,.  ...
  ....                ,ONkc;,;cokOdc',.
 .                   OMo           ':$( b dd )o.
                    dMc               :OO;
                    0M.                 .:o.
                    ;Wd
                     ;XO,
                       ,d0Odlc;,..
                           ..',;:cdOOd::,.
                                    .:d;.':;.
                                       'd,  .'
                                         ;l   ..
                                          .o
                                            c
                                            .'
                                             .
Successful build! The following build artifacts were produced:
EOF
## Alt: stat  "${OUT_DIR}/${OUT_FILENAME}*"
##      ls -h "${OUT_DIR}/${OUT_FILENAME}"* | sed "s_^${PWD}/__; s_^_* _"
find "${OUT_DIR}/" -maxdepth 1 -type f -name "${OUT_FILENAME}*" \
  | while IFS= read -r _f; do echo "* ${_f#"${PWD}/"}"; done \
  | sort
