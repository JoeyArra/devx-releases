#!/bin/sh
# One-line Debian/Ubuntu installer for devx:
#   curl -fsSL https://raw.githubusercontent.com/JoeyArra/devx-releases/main/get.sh | sh -s -- [--join <code>] [--coordinator URL] [--version TAG]
# Downloads SHA256SUMS and SHA256SUMS.sig, verifies the Ed25519 release signature against the
# pinned release public key with OpenSSL before trusting any checksum, verifies the matching
# .deb package SHA-256 sums, installs via apt-get, and prints enrollment instructions. Never
# pipes a second download into a shell.

# Pinned Ed25519 release public key (SubjectPublicKeyInfo PEM) for verifying SHA256SUMS.sig
# (Phase 1b, design/pqc-hybrid D7). The private half is kept offline by the founder and used only
# when cutting a release (packaging/release.sh --sign-key). Changing this key means every older
# get.sh refuses new releases, so rotate it only deliberately.
RELEASE_PUBKEY_PEM='-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEAqU+j13xLcJ1H8HS4lDsIrjEP9CuVd99tt4bdh11gS+0=
-----END PUBLIC KEY-----'

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage:
  curl -fsSL https://raw.githubusercontent.com/JoeyArra/devx-releases/main/get.sh | sh -s -- [options]

Options:
  --join <code>           Join an account after install with the code from your admin device
                          (Devices → Add device): XXXX-XXXX-XXXX-XXXX, or a long dxj1-... code
  --coordinator <url>     The devx service to use (default: the one this installer was made for)
  --role <auto|server|client>  Older split modes (default: auto, one agent)
  --version <tag>         Install a specific GitHub release tag (default: latest release)
  --repo <owner/name>     GitHub repository (default: JoeyArra/devx-releases)
  --base-url <url>        Base download URL (default: https://github.com; https:// required unless DEVX_INSTALL_ALLOW_HTTP=1)
  -h, --help              Show this help
EOF
}

cleanup() {
  rc=$?
  if [ -n "${TMP_DIR:-}" ] && [ -d "$TMP_DIR" ]; then
    rm -rf "$TMP_DIR"
  fi
  exit "$rc"
}

is_valid_tag() {
  case "$1" in
    ""|-*|*..*) return 1 ;;
  esac
  printf '%s' "$1" | grep -Eq '^[A-Za-z0-9._+-]+$'
}

is_valid_repo() {
  case "$1" in
    ""|*..*) return 1 ;;
  esac
  printf '%s' "$1" | grep -Eq '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$'
}

is_valid_base_url() {
  case "$1" in
    https://*|http://*) ;;
    *) return 1 ;;
  esac
  printf '%s' "$1" | grep -Eq '^https?://[A-Za-z0-9._:/-]+$'
}

is_valid_join_code() {
  printf '%s' "$1" | grep -Eq '^(dxj1-[A-Za-z0-9_-]+|[0-9A-Za-z]{4}-[0-9A-Za-z]{4}-[0-9A-Za-z]{4}-[0-9A-Za-z]{4})$'
}

is_valid_url() {
  printf '%s' "$1" | grep -Eq '^https?://[][A-Za-z0-9.:_-]+(/[A-Za-z0-9._/-]*)?$'
}

fetch() {
  url="$1"
  out="$2"
  proto="$3"
  if [ "$proto" = "=https" ]; then
    curl -fsSL --proto '=https' --tlsv1.2 -o "$out" "$url"
  else
    curl -fsSL --proto '=http,https' -o "$out" "$url"
  fi
}

# Strictly look up <sha256>  <pkg>_<ver>_<arch>.deb from SHA256SUMS.
find_deb_entry() {
  sums_file="$1"
  pkg="$2"
  arch="$3"
  awk -v pkg="$pkg" -v arch="$arch" '
    NF == 2 {
      hash = tolower($1)
      file = $2
      sub(/^\*/, "", file)
      if (length(hash) == 64 && hash ~ /^[0-9a-f]+$/ && file !~ /[\/]/ && file !~ /\.\./ &&
          file ~ ("^" pkg "_[0-9][A-Za-z0-9.+:~-]*_" arch "\\.deb$")) {
        print hash " " file
        count++
      }
    }
    END {
      if (count != 1) exit 1
    }
  ' "$sums_file"
}

download_and_verify_deb() {
  release_base="$1"
  tmp_dir="$2"
  proto="$3"
  pkg="$4"
  arch="$5"
  deb_file="$6"
  expected_sha="$7"
  dest="${tmp_dir}/${deb_file}"

  printf '==> Downloading %s (%s)\n' "$deb_file" "$arch"
  fetch "${release_base}/${deb_file}" "$dest" "$proto" || die "failed to download ${release_base}/${deb_file}"

  actual_sha="$(sha256sum "$dest" | awk '{print tolower($1)}')"
  [ "$actual_sha" = "$expected_sha" ] \
    || die "SHA-256 verification failed for ${deb_file}: expected ${expected_sha}, got ${actual_sha}"
  printf '==> Verified SHA-256: %s\n' "$deb_file"

  got_pkg="$(dpkg-deb --field "$dest" Package 2>/dev/null || true)"
  got_arch="$(dpkg-deb --field "$dest" Architecture 2>/dev/null || true)"
  [ "$got_pkg" = "$pkg" ] || die "${deb_file}: unexpected Package '${got_pkg}' (expected '${pkg}')"
  [ "$got_arch" = "$arch" ] || die "${deb_file}: unexpected Architecture '${got_arch}' (expected '${arch}')"
}

main() {
  set -eu

  REPO="JoeyArra/devx-releases"
  BASE_URL="https://github.com"
  ROLE=""
  JOIN_CODE=""
  COORDINATOR="${DEVX_DEFAULT_COORDINATOR:-}"
  VERSION=""
  TMP_DIR=""
  OS_RELEASE_FILE="/etc/os-release"

  trap cleanup EXIT INT TERM

  while [ $# -gt 0 ]; do
    case "$1" in
      --role)
        [ $# -ge 2 ] || die "--role requires server or client"
        ROLE="$2"
        shift 2
        ;;
      --capture|--no-capture|--server)
        # Older options: every machine now gets the same package (capture included), and
        # access rules decide what it reaches.
        printf 'note: %s is no longer needed (every machine gets the same devx package); ignoring it\n' "$1" >&2
        shift
        ;;
      --coordinator)
        [ $# -ge 2 ] || die "--coordinator requires a URL"
        COORDINATOR="$2"
        shift 2
        ;;
      --join)
        [ $# -ge 2 ] || die "--join requires the code from your admin device (Devices → Add device)"
        JOIN_CODE="$2"
        shift 2
        ;;
      --version)
        [ $# -ge 2 ] || die "--version requires a release tag"
        VERSION="$2"
        shift 2
        ;;
      --repo)
        [ $# -ge 2 ] || die "--repo requires owner/name"
        REPO="$2"
        shift 2
        ;;
      --base-url)
        [ $# -ge 2 ] || die "--base-url requires a URL"
        BASE_URL="$2"
        shift 2
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "unknown option: $1 (see --help)"
        ;;
    esac
  done

  if [ -n "$ROLE" ]; then
    case "$ROLE" in
      auto|server|client) ;;
      *) die "invalid --role '$ROLE' (expected auto, server or client)" ;;
    esac
  fi

  if [ -n "$JOIN_CODE" ]; then
    is_valid_join_code "$JOIN_CODE" || die "invalid --join code (expected XXXX-XXXX-XXXX-XXXX or dxj1-...)"
  fi
  if [ -n "$COORDINATOR" ]; then
    is_valid_url "$COORDINATOR" || die "invalid --coordinator '$COORDINATOR'"
  fi
  if [ -n "$VERSION" ]; then
    is_valid_tag "$VERSION" || die "invalid --version '$VERSION'"
  fi
  is_valid_repo "$REPO" || die "invalid --repo '$REPO' (expected owner/name)"
  BASE_URL="${BASE_URL%/}"
  is_valid_base_url "$BASE_URL" || die "invalid --base-url '$BASE_URL'"

  case "$BASE_URL" in
    http://*)
      if [ "${DEVX_INSTALL_ALLOW_HTTP:-0}" != "1" ]; then
        die "--base-url requires https:// (set DEVX_INSTALL_ALLOW_HTTP=1 only for local testing)"
      fi
      CURL_PROTO="=http,https"
      ;;
    *)
      CURL_PROTO="=https"
      ;;
  esac

  # Refuse anything other than Debian or Ubuntu Linux.
  [ "$(uname -s)" = "Linux" ] || die "this installer supports only Debian or Ubuntu Linux (found $(uname -s))"
  [ -r "$OS_RELEASE_FILE" ] || die "cannot read ${OS_RELEASE_FILE}; only Debian and Ubuntu are supported"

  OS_ID="$(awk -F= '/^ID=/{ val=$2; gsub(/^["\047]|["\047]$/, "", val); print tolower(val); exit }' "$OS_RELEASE_FILE")"
  case "$OS_ID" in
    debian|ubuntu) ;;
    *)
      die "unsupported distribution '${OS_ID:-unknown}': only Debian and Ubuntu are supported"
      ;;
  esac

  for cmd in apt-get dpkg dpkg-deb curl sha256sum awk grep mktemp; do
    command -v "$cmd" >/dev/null 2>&1 || die "required command '${cmd}' not found"
  done

  RAW_ARCH="$(dpkg --print-architecture 2>/dev/null || uname -m)"
  case "$RAW_ARCH" in
    amd64|x86_64) ARCH="amd64" ;;
    arm64|aarch64) ARCH="arm64" ;;
    *) die "unsupported architecture '${RAW_ARCH}' (supported: amd64, arm64)" ;;
  esac

  SUDO=""
  if [ "$(id -u)" -ne 0 ]; then
    command -v sudo >/dev/null 2>&1 || die "root privileges or sudo are required to install .deb packages"
    SUDO="sudo"
  fi

  TMP_DIR="$(mktemp -d /tmp/devx-install.XXXXXX)"
  SUMS_FILE="${TMP_DIR}/SHA256SUMS"
  SIG_FILE="${TMP_DIR}/SHA256SUMS.sig"
  PUBKEY_FILE="${TMP_DIR}/release.pub.pem"

  case "$RELEASE_PUBKEY_PEM" in
    *REPLACE_WITH_REAL_RELEASE_ED25519_PUBKEY_PEM*)
      die "release public key placeholder is still set in get.sh; pin the real Ed25519 public key before installing"
      ;;
  esac

  if [ -n "$VERSION" ]; then
    RELEASE_BASE="${BASE_URL}/${REPO}/releases/download/${VERSION}"
    if ! fetch "${RELEASE_BASE}/SHA256SUMS" "$SUMS_FILE" "$CURL_PROTO"; then
      case "$VERSION" in
        v*)
          die "failed to download ${RELEASE_BASE}/SHA256SUMS"
          ;;
        *)
          RELEASE_BASE="${BASE_URL}/${REPO}/releases/download/v${VERSION}"
          fetch "${RELEASE_BASE}/SHA256SUMS" "$SUMS_FILE" "$CURL_PROTO" \
            || die "failed to download SHA256SUMS for release '${VERSION}' (also tried 'v${VERSION}')"
          ;;
      esac
    fi
  else
    RELEASE_BASE="${BASE_URL}/${REPO}/releases/latest/download"
    fetch "${RELEASE_BASE}/SHA256SUMS" "$SUMS_FILE" "$CURL_PROTO" \
      || die "failed to download ${RELEASE_BASE}/SHA256SUMS"
  fi

  fetch "${RELEASE_BASE}/SHA256SUMS.sig" "$SIG_FILE" "$CURL_PROTO" \
    || die "failed to download ${RELEASE_BASE}/SHA256SUMS.sig (missing release signature)"

  if ! command -v openssl >/dev/null 2>&1; then
    printf '==> Installing openssl to verify release signature\n'
    $SUDO apt-get update -qq
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends openssl >/dev/null
    command -v openssl >/dev/null 2>&1 || die "openssl is required to verify release signature"
  fi

  printf '%s\n' "$RELEASE_PUBKEY_PEM" > "$PUBKEY_FILE"
  openssl pkeyutl -verify -pubin -inkey "$PUBKEY_FILE" \
    -rawin -in "$SUMS_FILE" -sigfile "$SIG_FILE" >/dev/null 2>&1 \
    || die "release signature verification failed for SHA256SUMS"
  printf '==> Verified release signature: SHA256SUMS.sig\n'

  DEVX_ENTRY="$(find_deb_entry "$SUMS_FILE" "devx" "$ARCH")" \
    || die "SHA256SUMS does not contain a unique devx .deb entry for ${ARCH}"
  DEVX_SHA="${DEVX_ENTRY%% *}"
  DEVX_DEB="${DEVX_ENTRY#* }"

  download_and_verify_deb "$RELEASE_BASE" "$TMP_DIR" "$CURL_PROTO" "devx" "$ARCH" "$DEVX_DEB" "$DEVX_SHA"

  # Make the downloaded .deb files readable by _apt when apt-get runs as root.
  chmod 0755 "$TMP_DIR"
  chmod 0644 "$TMP_DIR"/*.deb

  printf '==> Installing packages via apt-get\n'
  $SUDO apt-get update -qq
  # Keep the machine's own /etc/devx/devx.conf if a new version ships a changed default: with
  # no one to answer dpkg's conffile question, the upgrade would otherwise stop half-done.
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold \
    "${TMP_DIR}/${DEVX_DEB}"

  CONF_PATH="/etc/devx/devx.conf"
  if $SUDO test -f "$CONF_PATH"; then
    CONF_TMP="${TMP_DIR}/devx.conf"
    # Private copy: devx.conf is 0640 root:devx, and the temp directory is readable (for _apt).
    (umask 077 && $SUDO cat "$CONF_PATH" > "$CONF_TMP")
    CONF_CHANGED=0
    set_conf_kv() {
      kv_key="$1"
      kv_val="$2"
      if grep -Eq "^#?[[:space:]]*${kv_key}=" "$CONF_TMP"; then
        (umask 077 && sed -E "s|^#?[[:space:]]*${kv_key}=.*|${kv_key}=${kv_val}|" "$CONF_TMP" > "${CONF_TMP}.next")
        mv "${CONF_TMP}.next" "$CONF_TMP"
      else
        printf '%s=%s\n' "$kv_key" "$kv_val" >> "$CONF_TMP"
      fi
      CONF_CHANGED=1
    }
    if [ -n "$ROLE" ]; then
      set_conf_kv DEVX_ROLE "$ROLE"
    fi
    if [ "$ROLE" = "client" ]; then
      set_conf_kv DEVX_CAPTURE ebpf
    fi
    if [ -n "$JOIN_CODE" ]; then
      set_conf_kv DEVX_COORDINATOR_URL ""
    fi
    if [ -z "$ROLE" ]; then
      set_conf_kv DEVX_ROLE auto
    fi
    if [ "$CONF_CHANGED" -eq 1 ]; then
      $SUDO install -m 0640 -o root -g devx "$CONF_TMP" "$CONF_PATH"
    fi
  fi

  if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
    $SUDO systemctl enable --now devx-capture-helper.service >/dev/null 2>&1 || true
  fi

  # Which devx service this machine uses (world-readable, so the app finds it too).
  if [ -n "$COORDINATOR" ]; then
    printf '%s\n' "$COORDINATOR" | $SUDO tee /etc/devx/coordinator >/dev/null
    $SUDO chmod 0644 /etc/devx/coordinator
  fi

  DISPLAY_ROLE="${ROLE:-auto}"

  if [ -n "$JOIN_CODE" ]; then
    printf '==> Joining account as devx user (/var/lib/devx)\n'
    if command -v runuser >/dev/null 2>&1; then
      # shellcheck disable=SC2016
      # The code goes in on stdin, so it never shows in the process list.
      printf '%s\n' "$JOIN_CODE" | $SUDO env DEVX_JOIN_COORD="$COORDINATOR" HOME=/var/lib/devx DEVX_STATE_DIR=/var/lib/devx \
        runuser -u devx -- sh -c 'exec /usr/bin/devx --state-dir /var/lib/devx ${DEVX_JOIN_COORD:+--coordinator "$DEVX_JOIN_COORD"} join --stdin' \
        || die "devx join failed"
    else
      # shellcheck disable=SC2016
      printf '%s\n' "$JOIN_CODE" | $SUDO env DEVX_JOIN_COORD="$COORDINATOR" HOME=/var/lib/devx DEVX_STATE_DIR=/var/lib/devx \
        su -s /bin/sh -m devx -c 'exec /usr/bin/devx --state-dir /var/lib/devx ${DEVX_JOIN_COORD:+--coordinator "$DEVX_JOIN_COORD"} join --stdin' \
        || die "devx join failed"
    fi

    if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
      $SUDO systemctl enable --now devx.service >/dev/null 2>&1 || true
      $SUDO systemctl restart devx.service >/dev/null 2>&1 || true
    fi

    cat <<EOF

devx installed and joined (${ARCH}, role=${DISPLAY_ROLE}).

Check service status:
  sudo systemctl status devx.service devx-capture-helper.service
EOF
    return 0
  fi

  cat <<EOF

devx installed (${ARCH}).

Next:
  - On a computer with a screen: open devx from the app menu, then Create account (first
    device) or "I have a join code".
  - On a server without a screen: on your admin computer, Devices -> Add device -> Create code,
    then here:  sudo devx join <code>
EOF
}

main "$@"
