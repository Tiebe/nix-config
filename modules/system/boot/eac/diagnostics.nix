{
  pkgs,
  packages,
}:
pkgs.writeShellApplication {
  name = "eac-diagnose";
  runtimeInputs = with pkgs; [coreutils gnugrep gnused findutils kmod systemd tpm2-tools efibootmgr mokutil sbsigntool packages.verifyModules];
  text = ''
    # No mounts, enrollment, PCR extension, service starts or configuration writes.
    failures=0
    unknowns=0
    pass() { printf 'PASS %s\n' "$*"; }
    fail() { printf 'FAIL %s\n' "$*"; failures=$((failures + 1)); }
    unknown() { printf 'UNKNOWN %s\n' "$*"; unknowns=$((unknowns + 1)); }
    check_file() {
      if [[ ! -r "$1" ]]; then unknown "$2 (unreadable: $1)"
      elif grep -Eq "$3" "$1"; then pass "$2"
      else fail "$2: $(cat "$1")"; fi
    }
    printf 'Kernel: %s\n' "$(uname -r)"
    printf 'Read-only preflight, NOT Epic attestation or proof of EAC acceptance.\n'
    for spec in SecureBoot:1 SetupMode:0; do
      name="''${spec%:*}"
      expected="''${spec#*:}"
      path="/sys/firmware/efi/efivars/$name-8be4df61-93ca-11d2-aa0d-00e098032b8c"
      if [[ -r "$path" ]]; then
        value=$(od -An -tu1 -j4 -N1 "$path" | tr -d ' ')
        if [[ "$value" == "$expected" ]]; then pass "$name=$value"; else fail "$name=$value"; fi
      else unknown "$name EFI variable unavailable"; fi
    done
    check_file /sys/class/tpm/tpm0/tpm_version_major 'TPM 2.0' '^2$'
    check_file /sys/kernel/security/lockdown 'Lockdown integrity or stronger' '\[(integrity|confidentiality)\]'
    check_file /sys/kernel/security/lsm 'Active BPF LSM' '(^|,)bpf(,|$)'
    check_file /proc/sys/kernel/kexec_load_disabled 'kexec disabled' '^1$'
    check_file /sys/module/module/parameters/sig_enforce 'Module signature enforcement' '^[Y1]$'
    command_line=$(cat /proc/cmdline)
    for parameter in lockdown=integrity iommu.passthrough=0 intel_iommu=on module.sig_enforce=1 sysctl.kernel.kexec_load_disabled=1; do
      if [[ " $command_line " == *" $parameter "* ]]; then pass "Command line $parameter"; else fail "Missing command line $parameter"; fi
    done
    # The presence of an option is not proof of effective DMA isolation.
    groups=(/sys/kernel/iommu_groups/*/type)
    if [[ -e "''${groups[0]}" ]]; then
      for group in "''${groups[@]}"; do
        if [[ ! -r "$group" ]]; then unknown "IOMMU group $group unreadable"
        elif grep -q '^identity$' "$group"; then fail "IOMMU identity domain: $group"; fi
      done
      pass 'IOMMU groups present; inspect per-device DMA policy and kernel log as well'
    else unknown 'No readable IOMMU group types'; fi
    eventlog=/sys/kernel/security/tpm0/binary_bios_measurements
    if [[ -r "$eventlog" && -s "$eventlog" ]]; then
      if tpm2_eventlog "$eventlog"; then pass 'TPM event log decodes'; else fail 'TPM event log cannot be decoded'; fi
    elif [[ -r "$eventlog" ]]; then
      # securityfs files can report st_size=0 even when readable data exists.
      if tpm2_eventlog "$eventlog"; then pass 'TPM event log decodes'; else fail 'TPM event log empty or invalid'; fi
    else unknown 'TPM event log unavailable; run as root with securityfs already mounted'; fi
    unknown 'PCR replay, quotes, boot authority allowlist and Epic attestation require independent validation'
    if [[ -e /dev/tpmrm0 ]]; then
      if tpm2_pcrread -T device:/dev/tpmrm0 sha256:0,2,4,7,8,9,11,12; then
        pass 'TPM SHA-256 PCRs readable (not a replay or quote verification)'
      else unknown 'Could not read TPM PCRs'; fi
    fi
    kernel=/run/booted-system/kernel
    if [[ -r "$kernel" ]]; then
      if echo 'b90c9ea390ecc35832bb64c3ab983d0814416989be64a7d3abce84011f4457d7  '"$kernel" | sha256sum -c -; then
        pass 'Booted-system kernel file matches pinned image (file evidence only)'
        modules=()
        while read -r module _; do
          if path=$(modinfo -k "$(uname -r)" -n "$module"); then
            if [[ -f "$path" ]]; then modules+=("$path"); else unknown "No module file for $module: $path"; fi
          else unknown "modinfo failed for $module"; fi
        done < /proc/modules
        if ((''${#modules[@]})); then
          if eac-verify-modules "$kernel" files "''${modules[@]}"; then pass 'Loaded-module files have valid upstream signatures'
          else fail 'Module file signature verification failed'; fi
        fi
      else fail 'Booted-system kernel file differs from pinned CachyOS EAC image'; fi
      if sbverify --cert ${packages.certificates}/share/cachyos-eac/cachyos-eac-ca.crt "$kernel"; then pass 'Kernel file Authenticode signature'; else fail 'Kernel file signature'; fi
    else unknown 'Booted-system kernel file unavailable'; fi
    taint=$(cat /proc/sys/kernel/tainted)
    if ((taint & 8192)); then fail 'Unsigned-module kernel taint'; else pass 'No unsigned-module taint'; fi
    if ! bootctl status --no-pager; then unknown 'bootctl status unavailable'; fi
    if ! mokutil --list-enrolled; then unknown 'MOK list unavailable (direct firmware boot need not use shim)'; fi
    unknown 'Inspect all used signing authorities, MOKs and installed EFI file signatures manually'
    unknown 'EAC service authorization, update handling and Heroic compatibility are unverified'
    printf 'Failures: %s; unknowns: %s. This tool never certifies EAC compliance.\n' "$failures" "$unknowns"
    if ((failures)); then exit 1; fi
    if ((unknowns)); then exit 2; fi
  '';
}
