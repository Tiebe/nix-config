{
  pkgs,
  packages,
  espUUID ? "020D-1E55",
  gcRootDirectory ? "/nix/var/nix/gcroots/cachyos-eac",
}:
pkgs.writeShellApplication {
  name = "eac-deploy";
  runtimeInputs = with pkgs; [coreutils diffutils findutils gnugrep jq nix util-linux sbsigntool];
  text = ''
    usage() {
      echo 'Usage: eac-deploy check|install --bundle STORE_PATH [--esp /boot] [--approve-esp-write]' >&2
      exit 2
    }
    [[ $# -ge 1 ]] || usage
    action=$1
    shift
    bundle=
    esp=/boot
    approved=false
    while (($#)); do
      case "$1" in
        --bundle) [[ $# -ge 2 ]] || usage; bundle=$2; shift 2 ;;
        --esp) [[ $# -ge 2 ]] || usage; esp=$2; shift 2 ;;
        --approve-esp-write) approved=true; shift ;;
        *) usage ;;
      esac
    done
    [[ "$action" == check || "$action" == install ]] || usage
    [[ -n "$bundle" ]] || usage
    bundle=$(realpath -e "$bundle")
    esp=$(realpath -e "$esp")
    case "$bundle" in /nix/store/*) ;; *) echo 'Bundle must be a realized Nix store output' >&2; exit 1 ;; esac
    [[ -f "$bundle/layout.json" && -L "$bundle/system" ]] || { echo 'Not an internal EAC boot bundle' >&2; exit 1; }
    generation=$(jq -er '.generation' "$bundle/layout.json")
    [[ "$generation" =~ ^[a-z0-9]{32}$ ]] || { echo 'Invalid generation identity' >&2; exit 1; }
    payload=$(jq -er '.payload' "$bundle/layout.json")
    [[ "$payload" =~ ^[a-f0-9]{64}$ ]] || { echo 'Invalid payload identity' >&2; exit 1; }
    system=$(realpath -e "$bundle/system")
    [[ -x "$system/init" ]] || { echo 'Stage-2 closure is not built' >&2; exit 1; }
    nix-store --query --requisites "$bundle" "$system" | xargs -r nix-store --check-validity
    loader=EFI/cachyos-eac/systemd-bootx64.efi
    artifacts="EFI/cachyos-eac/$payload"
    entry=loader/entries/cachyos-eac.conf
    [[ $(jq -er '.format' "$bundle/layout.json") == 2 ]] || { echo 'Unknown bundle format' >&2; exit 1; }
    cmp ${packages.bootloader}/lib/systemd/boot/efi/systemd-bootx64.efi "$bundle/$loader"
    cmp ${packages.kernel}/bzImage "$bundle/$artifacts/linux.efi"
    sbverify --cert ${packages.certificates}/share/cachyos-eac/cachyos-eac-ca.crt "$bundle/$loader"
    sbverify --cert ${packages.certificates}/share/cachyos-eac/cachyos-eac-ca.crt "$bundle/$artifacts/linux.efi"
    (cd "$bundle"; sha256sum -c SHA256SUMS)
    grep -Fxq "linux /$artifacts/linux.efi" "$bundle/$entry"
    grep -Fxq "initrd /$artifacts/initrd" "$bundle/$entry"
    grep -Fq "options init=$system/init " "$bundle/$entry"
    mountpoint -q "$esp" || { echo 'ESP must already be mounted; this tool does not mount devices' >&2; exit 1; }
    [[ $(findmnt -rn -M "$esp" -o FSTYPE) == vfat ]] || { echo 'Target is not FAT' >&2; exit 1; }
    [[ $(findmnt -rn -M "$esp" -o UUID) == ${pkgs.lib.escapeShellArg espUUID} ]] || { echo 'ESP UUID does not match the configured target' >&2; exit 1; }
    required=$(stat -c '%s' "$bundle/$entry")
    if [[ -d "$esp/$artifacts" ]]; then
      cmp "$bundle/$artifacts/linux.efi" "$esp/$artifacts/linux.efi"
      cmp "$bundle/$artifacts/initrd" "$esp/$artifacts/initrd"
    else
      required=$((required + $(stat -c '%s' "$bundle/$artifacts/linux.efi") + $(stat -c '%s' "$bundle/$artifacts/initrd")))
    fi
    if ! cmp -s "$bundle/$loader" "$esp/$loader"; then
      if [[ -e "$esp/$loader" ]]; then
        sbverify --cert ${packages.certificates}/share/cachyos-eac/cachyos-eac-ca.crt "$esp/$loader"
      fi
      required=$((required + $(stat -c '%s' "$bundle/$loader")))
    fi
    available=$(df -B1 --output=avail "$esp" | tail -n1 | tr -d ' ')
    ((available >= required + 67108864)) || { echo 'Insufficient ESP free space (64 MiB reserve required)' >&2; exit 1; }
    printf 'Verified bundle: %s\nSystem: %s\nESP: %s\nGeneration: %s\nBytes to stage: %s\n' "$bundle" "$system" "$esp" "$generation" "$required"
    echo 'Only EFI/cachyos-eac and loader/entries/cachyos-eac.conf are managed.'
    echo 'loader.conf, normal EFI binaries, EFI variables, firmware keys and TPM are not changed.'
    if [[ -f "$esp/$entry" ]]; then diff -u "$esp/$entry" "$bundle/$entry" || [[ $? == 1 ]]; fi
    if [[ "$action" == check ]]; then exit 0; fi
    "$approved" || { echo 'Refusing ESP writes without --approve-esp-write' >&2; exit 1; }
    [[ $EUID -eq 0 ]] || { echo 'Installation requires root' >&2; exit 1; }
    # Serialize our own deployments; never remove a previous closure's GC root.
    install -d -m0700 ${pkgs.lib.escapeShellArg gcRootDirectory}
    exec 9>${pkgs.lib.escapeShellArg gcRootDirectory}/install.lock
    flock -n 9 || { echo 'Another EAC deployment is active' >&2; exit 1; }
    nix-store --add-root ${pkgs.lib.escapeShellArg gcRootDirectory}/"$generation" --realise "$bundle" >/dev/null
    # Only replace an existing loader if it is still authenticated by the
    # official CA. The new bundle's exact upstream bytes were verified above.
    if [[ -e "$esp/$loader" ]] && ! cmp -s "$bundle/$loader" "$esp/$loader"; then
      sbverify --cert ${packages.certificates}/share/cachyos-eac/cachyos-eac-ca.crt "$esp/$loader"
    fi
    destination="$esp/$artifacts"
    stage="$esp/EFI/cachyos-eac/.stage-$generation"
    entry_stage="$esp/loader/entries/.cachyos-eac-$generation.tmp"
    loader_stage="$esp/EFI/cachyos-eac/.systemd-bootx64.efi.tmp"
    cleanup() {
      rm -rf -- "$stage"
      rm -f -- "$entry_stage" "$loader_stage"
    }
    trap cleanup EXIT
    install -d "$esp/EFI/cachyos-eac" "$esp/loader/entries"
    if [[ -d "$destination" ]]; then
      cmp "$bundle/$artifacts/linux.efi" "$destination/linux.efi"
      cmp "$bundle/$artifacts/initrd" "$destination/initrd"
    else
      mkdir "$stage"
      cp "$bundle/$artifacts/linux.efi" "$stage/linux.efi"
      cp "$bundle/$artifacts/initrd" "$stage/initrd"
      cmp "$bundle/$artifacts/linux.efi" "$stage/linux.efi"
      cmp "$bundle/$artifacts/initrd" "$stage/initrd"
      sync -f "$esp"
      mv -T "$stage" "$destination"
    fi
    if ! cmp -s "$bundle/$loader" "$esp/$loader"; then
      cp "$bundle/$loader" "$loader_stage"
      cmp "$bundle/$loader" "$loader_stage"
      mv -T "$loader_stage" "$esp/$loader"
    fi
    cp "$bundle/$entry" "$entry_stage"
    sync -f "$esp"
    mv -T "$entry_stage" "$esp/$entry"
    sync -f "$esp"
    cmp "$bundle/$loader" "$esp/$loader"
    cmp "$bundle/$entry" "$esp/$entry"
    echo 'Installed EAC artifacts and retained their Nix closure. No boot entry was created or selected.'
    echo 'Use a separate, directly firmware-launched CachyOS EAC UEFI entry; a personal manager is not the EAC chain.'
  '';
}
