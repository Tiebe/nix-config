{
  lib,
  pkgs,
  cfg,
  upstreamLzbt,
}:
pkgs.writeShellApplication {
  name = "lzbt";
  runtimeInputs = [
    pkgs.coreutils
    pkgs.jq
    pkgs.openssl
  ];
  text = ''
    installing=false
    for argument in "$@"; do
      if [[ "$argument" == install ]]; then
        installing=true
        break
      fi
    done
    if [[ "$installing" != true ]]; then
      exec ${lib.getExe upstreamLzbt} "$@"
    fi

    fail() {
      echo "Secure Boot signing preflight: $*" >&2
      exit 1
    }

    (( EUID == 0 )) || fail 'installation requires root'
    pki=${lib.escapeShellArg cfg.pkiBundle}
    [[ "$(realpath -e "$pki")" == "$pki" ]] || fail 'PKI path must be canonical, existing and free of symlinks'
    cert="$pki/keys/db/db.pem"
    key="$pki/keys/db/db.key"

    # A non-writable directory chain prevents another user replacing a checked
    # file. The PKI subtree itself must also be inaccessible to other users.
    path="$pki"
    while :; do
      [[ ! -L "$path" && -d "$path" ]] || fail "unsafe directory: $path"
      read -r owner mode < <(stat -c '%u %a' "$path")
      (( owner == 0 && (8#$mode & 0022) == 0 )) || fail "unsafe directory owner/mode: $path"
      [[ "$path" == / ]] && break
      path="$(dirname "$path")"
    done
    for directory in "$pki" "$pki/keys" "$pki/keys/db"; do
      [[ ! -L "$directory" && -d "$directory" ]] || fail "unsafe PKI directory: $directory"
      read -r owner mode < <(stat -c '%u %a' "$directory")
      (( owner == 0 && 8#$mode == 0700 )) || fail "PKI directory must be root-owned mode 0700: $directory"
    done
    [[ ! -L "$key" && -f "$key" && ! -L "$cert" && -f "$cert" ]] || fail 'key and certificate must be regular files, not symlinks'
    read -r owner mode < <(stat -c '%u %a' "$key")
    (( owner == 0 && (8#$mode == 0600 || 8#$mode == 0400) )) || fail 'private key must be root-owned mode 0600 or 0400'
    read -r owner mode < <(stat -c '%u %a' "$cert")
    (( owner == 0 && (8#$mode & 0022) == 0 )) || fail 'certificate must be root-owned and not group/other writable'

    # Only public material is captured. Empty passphrase avoids an unattended
    # installer hanging on a passphrase prompt; sbctl keys are unencrypted.
    cert_pub="$(openssl x509 -in "$cert" -pubkey -noout)"
    key_pub="$(openssl pkey -passin pass: -in "$key" -pubout)"
    [[ "$cert_pub" == "$key_pub" ]] || fail 'private key does not match certificate'

    # Upstream installs every specialisation. Refuse EAC rather than ever
    # transforming its vendor-authenticated path into a personally signed one.
    # Include explicitly supplied staging links as well as installed profiles.
    shopt -s nullglob
    profiles=(/nix/var/nix/profiles/system-*-link)
    for argument in "$@"; do
      if [[ "$argument" =~ /system-[0-9]+-link$ ]]; then
        profiles+=("$argument")
      fi
    done
    for profile in "''${profiles[@]}"; do
      bootspec="$profile/boot.json"
      [[ -f "$bootspec" ]] || fail "missing historical/staged bootspec: $bootspec"
      jq -e '
        type == "object" and has("org.nixos.bootspec.v1") and
        ([.. | objects | .["org.nixos.specialisation.v1"]? | objects | has("eac")] | any | not)
      ' "$bootspec" >/dev/null || fail "invalid bootspec or EAC specialisation: $bootspec"
    done

    exec ${lib.getExe upstreamLzbt} "$@"
  '';
}
