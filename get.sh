#!/bin/sh
# One-line Debian/Ubuntu installer for devx:
#   curl -fsSL https://raw.githubusercontent.com/JoeyArra/devx-releases/main/get.sh | sh -s -- [--join <code>] [--coordinator URL] [--version TAG]
# Downloads SHA256SUMS and SHA256SUMS.sig, verifies the Ed25519 release signature against the
# pinned release public key with OpenSSL before trusting any checksum, verifies the matching
# .deb package SHA-256 sums, installs via apt-get, and prints enrollment instructions. Never
# pipes a second download into a shell.

# Pinned Ed25519 release public key (SubjectPublicKeyInfo PEM) for verifying SHA256SUMS.sig
# (Phase 1b, docs/design-pqc-hybrid.md D7). The private key is held in the GitHub Actions
# `releases` environment (DEVX_RELEASE_KEY). Changing this key means older get.sh scripts refuse
# new releases, so rotate it only deliberately.
RELEASE_PUBKEY_PEM='-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEAqU+j13xLcJ1H8HS4lDsIrjEP9CuVd99tt4bdh11gS+0=
-----END PUBLIC KEY-----'

# Pinned ML-DSA-65 release public key (3904 lowercase hex chars = 1952 bytes) for dual
# post-quantum release signing (Phase 5, docs/design-pqc-hybrid.md §6.8, §7); private seed lives
# in GitHub Actions `releases` environment secret DEVX_RELEASE_PQ_KEY.
# Public wording note: today `get.sh` verifies Ed25519 only (via OpenSSL 3.0+, since Debian 12
# and Ubuntu 24.04 lack ML-DSA in system OpenSSL), so installs via `get.sh` are Ed25519-verified
# only until distros ship OpenSSL 3.5+ or a PQ-signed apt repository. `devx release verify`
# checks BOTH Ed25519 and ML-DSA-65.
RELEASE_MLDSA65_PUBKEY_HEX='3a46c3c1d75ea19a4e2ba1f6c16cbacd0d019539dcd01613df1119738fcd3989bc518de5cb3643a6fa2a62652217f5119f6b71a4c9d3513df3c19ac33438b7051b305af9611a8f38eb4c8354cda0b1bb1270a6b40997546340ef08b334f36edd53b0389544712ee081db8b123fce24257f644c1efa52f619db71d485656cefef3e24bfcb819559a77ccfab25b9ecab0008ce5c0a7b78845fb3ad49ba659285346c836398fc6729aba23c71c9d73648764a323bcf2cc5286e932b7096d7bd4dfbe417d57d823a7c717ef2bfbcf7dcaf464fbde7b871be20edb5200b227c42ca265331c5b9cd48e8fd887de60aa8b8cde1e1feca420eb60a58055727cf426a9ca939f350a194ae0eaee2f67f2e9e8c4036c660d44024771e483622fe368d598f1a67cda2bde040a83b2cc7d1b3a1b9556ded51a9a2b660481907695705a8b462d5b318aab15979c0dd53aca9964e462724374a5a5c8b4e2ae3a825568614e67f4ec9a0c89b5552f0893a0ee9a82d31389899a07d6729f6c04166ad4d9320e4f542f62fcc35561146f0e901d835fffe54bde8d9cfa78dbce4254a3067ce19fbdbe9b520a859f2884285888c6543cecf0ddafbe352cdcd078c0a474880354c573314a2f28a4648fadb844a2776aa32ed4800b41b3768eede9bbfddec5fd901eb30ca0c5c1a49f3e9d4a168910f157a501c4232a4ae8cea9ed38e8d8072b2fb8d53682c3b5365a1822b5f75ebbe61b084867b0b304a38602f8f486975b1302f7d2b42997a4873444455ab5cd3d8a0a1119e6efe290a4aa9dfcd19fa348db73e21e49fbbd5bb40a7dd7ef9fd1c0b5e0124b5aeb2dea045c423eecb989ef74743afaca4ff53c8ed1047560002006e0575285e2a4d535145fcc26a03185586c688d4cc349afa267327a2f948134f2163c39b595f01cf9d078f5ec96019b346fe12d4ad1e45ca1c30de4ba5a5867fea6117f8d47edc50a76144001301a9f4b6bbedc112f7d93fdf7560b94469f03f2d63c4f4ae895f711fcb8657ff573d783484a875501422f4fa47043aa724f43054718939603d61d55f6ee27d0c99d7f044db79b5b5243ce15bfcef4052e35b98a3a9e2874f78bfb8d9a94b95560d010dad9492406069c168bfa2192af4d01ae615bc37e497b462e2d6240f518214c2f013f5d67cc5e17d49a677643b261a11cffb0098017537f0ca0437b29a149c573360839669e133fe85139ae4ee5b807b92d9c8ba0ea927f4c2da3515343ff9e1c80dedccf7748cb02437ca7ff44cf8ba05616762c87d9132abb7b4a04024f56070be7a0a2750c6d35e2415d71144bc4218949a1c5843ce5101d2c61b2daf6eee169ccd344b122e57bd9be1fcc60d5615fe8912b56b87458c8c89512abe105b88c2e02b0d4fe0664c97439f778abe43c5826708dd15aed421741f2a52b2d5fe6a1f003296f3afb2fa52fcc7fdf615cda06224268565e8ae33a89874e0b6b56bc62e821cf57c5593ace40d592ae127ce497c86cc70184b6dd014d6df342ec0792e1a753631c421dbd31fa774955a706abd1e2218b82bdc0a8aedaf10efe093dd3eb04f2e4974c05b43d2a4ef6da86963ee0cf5bcbaef302ba229399250ed0489803c876db651b0f5e5e5d4f79376934a3fd6ff9a78e8995ab6f2d12efe52be32a58c5b93b83e9ae6427598eb344cb4762f616e29b1928cdbc89ad7ba88dcc77d1c69cf469c0dd274b781722d39c616783072ea7eff20981dee0680d36399f1f02691c37a637a8b1f901da5e6632b9f860eddeb54b6c7005e80bc64bffed54c387747c2ae4cd506b5e611174dedf8f2857ab5b9f087cdb22f9cd41c2fa9dab39fae45fe36079a8af272e67cba63b58679947f31a46617db33f4781737c6e67a4191869f5a6c57c385d2d2b1d0d0068c29a36a084f7e1193a9e773cf0808dd20ca61f7e096fcd6309630fe288f60901fc87cd523b0d41edd1ea1cac5f7bb0f629bd933b0e906dde621726551db0174b2d99d84013a48478237914b74efb39b23903285de1157b415922c23359def2ce57b21f2cf79593d2259b1bbc177885cbc97b8ba64f435c18b5aea4c25dca0673e3aff051e518465ab8aa88db4d73dccebbb941646bc231cc3f2f5966dfa5027120dacf50afd71dea457cfdda362cfde738b9391dba89c2330d6f0700ec62ea9ed91b181757d68c00d8c6c52640fd3d2060658dd225942f298524fbac022b7ef7fc2d36e8074f23263ba19e73b7e0576ac8e8e9e1bb858e66d820c8691f7b4940f22e5636432dadf48e1f7e80afba093cb506d6a8c61400d5dd3fdd4740e4491aaf8e1d045b656fd107c6375d538c44d35eedde30ba8b8f06a82efb7041f4f2df10322a946e0d7ef911abdbbb6215589164bfaa141032b2d66753358a2507829dbf9608f80321a39311285eae465463dd031779660e865ca73be7c76d1c011fd2601e530ab8fb4d16e1267a6606d69969333fd761803701cc615065d5c4f96e2ba45ae5a1a184d1ae6e9493eac2bcb60665727c2778a2964f694eddde2caee31e2fe61ea3d5f0d0939652bb3c68bff34845885bb9cd65488f478d47e3376ec49c91c1516e9b365daa5eaacb919af55971896c58a0dcaa490624b2fc21cf899c181545ae9dd7a6612f5015052cd01621ba725e54e43b3bd79658966cb0671589e54365f4af9e3d71935b9c886cb43ea3acd2ea14cbf2688664315400433dde282adf19a3960b0ee2879433b6d8321ce1e9677c1c4f5817d3ce0d0'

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
