# Jupiter internal-disk Secure Boot / EAC experiment

No second distribution, root partition or USB test stick is required. Both paths
use the installed NixOS userspace and existing Btrfs mounts. Jupiter's signed
EAC boot and automated runtime security checks have passed on hardware.
Fortnite acceptance and native service/launcher integration remain separate.
Building alone does not install or activate anything.

## Routine updates

From the normal boot slot, use the ordinary configuration:

```sh
sudo nixos-rebuild switch
```

Jupiter enables `tiebe.system.boot.eac.internal.autoUpdate`. The normal system
closure includes an independently evaluated EAC bundle, including the same
desktop/user changes. At bootloader installation, the hook preflights EAC,
runs the unchanged guarded Lanzaboote installer for normal generations, then
deploys EAC's original signed artifacts and atomically updates its menu entry.
No `/tmp` links, separate deploy command, firmware changes or reboot are needed.
`nixos-rebuild boot` also updates both paths; `build` and `test` do not write
boot artifacts. Continue using the separate CachyOS EAC firmware path for EAC.

The EAC kernel, modules, CA and bootloader remain hash-pinned; a rebuild does not
silently fetch newer versions or re-sign them. A reviewed package-pin update
can replace an older loader authenticated by the same official CA. Unknown or
unsigned existing loaders are refused before normal boot installation.
Identical kernel/initrd payloads share one ESP directory across stage-2 updates.
Previous EAC closure roots and payloads remain available for recovery.

The sections below cover offline preparation and manual recovery, not routine
rebuilds. EAC userspace installer/service provisioning is not automated here.

## Boot architecture

- **Normal:** firmware -> personally signed systemd-boot -> personally signed
  Lanzaboote generation stub -> hash-authenticated kernel and initrd -> NixOS.
- **EAC:** firmware -> original CachyOS-signed systemd-boot -> original signed
  CachyOS EAC kernel plus NixOS initrd -> the same NixOS installation.

Normal signing uses pinned upstream Lanzaboote v1.2.0 without a new flake input.
Its signed stubs bind the kernel/initrd hashes; the normal kernel does not need
an independent Authenticode signature. The normal CachyOS package selection is
retained. Nixpkgs's image-only rebuild embeds the aggregated kmodigest module
certificates, including qrcam's matching kernel-shipped v4l2loopback 0.15.4,
before the image is authenticated. The redundant external package is removed:
when it overrides the built-in driver, Nixpkgs's ordinal certificate aggregation
omits its certificate. The image builder checks external certificates before
insertion and retains decoder self-tests using the matching complete source.
Original module bytes and qrcam options remain unchanged. Actual qrcam loading
must be checked after boot; static binding is not runtime proof.
Normal integrity lockdown/module enforcement is enabled; hibernation is not
compatible with this lockdown policy.

EAC is deliberately **outside normal signed specialisations**. Lanzaboote signs
all specialisations; the normal signing module and installer reject an `eac`
child rather than re-sign vendor artifacts. The flake derives EAC independently
from the shared Jupiter configuration with automatic deployment disabled there,
then supplies its bundle to the normal boot hook. This avoids a build cycle.
qrcam is excluded only in the EAC configuration.

### Internal ESP layout

| Path | Owner |
| --- | --- |
| `EFI/systemd`, `EFI/BOOT`, `EFI/Linux/nixos-*`, `EFI/nixos` | Normal Lanzaboote installer |
| `EFI/cachyos-eac/systemd-bootx64.efi` | Original CachyOS loader; never personally signed |
| `EFI/cachyos-eac/<payload-hash>/linux.efi`, `initrd` | Shared immutable EAC kernel/initrd payloads |
| `loader/entries/cachyos-eac.conf` | EAC deployment tool |
| `loader/loader.conf` | Normal installer; shared by both managers |

Use **separate firmware boot entries**. Both systemd-boot binaries read the same
ESP menu/configuration; merely choosing EAC from the personally signed normal
manager does **not** establish the accepted EAC chain. For EAC, use **F12 ->
CachyOS EAC (NixOS)**, then choose the EAC menu item. Normal remains the default.
The EAC entry's title reminds the user of this requirement. Do not chainload the
EAC manager through the personal manager and claim equivalent attestation.

Upstream Lanzaboote garbage collection manages `EFI/nixos` and
`EFI/Linux/nixos-*`, not `EFI/cachyos-eac` or the custom EAC Type #1 entry.
It does replace the shared loader.conf. Initial migration must move obsolete
stock NixOS Type #1 entries out of the active menu after backup: their unsigned
kernels are not the new signed generation stubs. The offline staging helper
includes installed normal generations and the newly built normal configuration.
It does not retrofit historical generations' kernel hardening policies.

`eac-deploy check` is read-only. `install` requires `--approve-esp-write`, a
realized store bundle, matching mounted FAT UUID, verified original signatures
and free-space reserve. It creates a direct GC root under
`/nix/var/nix/gcroots/cachyos-eac/<generation>` **before** ESP writes, stages
shared payloads, then atomically publishes the entry. Previous roots and
payloads are retained. It does not change loader.conf, normal EFI binaries,
EFI variables, keys, TPM state or BootOrder. Existing loaders that differ from
the new pinned binary must verify against the official CachyOS CA before
replacement. The normal rebuild hook serializes normal and EAC installation;
do not run a manual deployment concurrently. FAT rename/sync is not a
transactional filesystem or protection against power loss: keep the backup.

## Verified upstream sources and artifacts

- [Epic Linux v2 requirements](https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2)
- [Fortnite beta announcement](https://onlineservices.epicgames.com/news/eac-linux-v2-brings-fortnite-to-linux-in-beta)
- [Epic player/setup guide](https://www.easy.ac/support/articles#linux-setup)
- [CachyOS EAC procedure](https://wiki.cachyos.org/configuration/easy_anti_cheat/)
- [CachyOS Secure Boot procedure](https://wiki.cachyos.org/configuration/secure_boot_setup/)
- [CachyOS kernel packaging](https://github.com/CachyOS/linux-cachyos/tree/master/linux-cachyos-eac)
- [CachyOS signing/loader packaging](https://github.com/CachyOS/CachyOS-PKGBUILDS/tree/master/eac)
- [Lanzaboote v1.2.0](https://github.com/nix-community/lanzaboote/tree/v1.2.0)

Pinned official packages: `linux-cachyos-eac` **7.3.5-2**,
`systemd-boot-cachyos-signed` **262.2_1-1**,
`cachyos-eac-signing-key` **1-2**. Archive and detached signature hashes are
pinned. Package OpenPGP signer:
`882DCFE48E2051D48E2562ABF3B607488DB35A47`; official pinned keyring plus an
independently obtained matching key fingerprint bootstrap provenance, not a
web-of-trust/transparency audit. Removed upstream archives cause fetch failure.

EFI signer: `CachyOS EAC Signing 2026 A`, issued by `CachyOS EAC CA`.
Both original binaries have one signature and verify against that CA.

| Artifact | SHA-256 |
| --- | --- |
| EAC CA DER | `2decb6430e3ad1221a4e6fd32000297f13be51dc76ab76f41f26fe44c5e836ad` |
| Signed EAC kernel | `b90c9ea390ecc35832bb64c3ab983d0814416989be64a7d3abce84011f4457d7` |
| Signed EAC loader | `a7e096f6cb7bcdc4f32282f5b2ddbeb22ea2e870f2f5cbde26ec89542764e261` |

The EAC importer never rebuilds, strips, patches or re-signs these binaries.
It verifies all 6,594 original module CMS signatures with the certificate
extracted from the authenticated kernel. Blank `modinfo` signer fields are
not unsigned-module evidence for these ECDSA signatures. Earlier initrd
validation established 42 byte-identical included modules, Intel microcode,
required drivers, built-in Btrfs and the inherited darlings root rollback.
Revalidate the final built artifacts before installation.

Epic explicitly permits personal **db** keys for other boot paths. Custom MOKs
are different: all enrolled MOKs must be well-known. This design boots directly
from firmware, without personal MOK enrollment. CachyOS documents its chain as
EAC-compatible; Epic names CachyOS among tested distributions, but actual
allowlist/attestation acceptance of this imported chain on NixOS is untested.

NixOS [#549372](https://github.com/NixOS/nixpkgs/issues/549372) is an open tracking
issue, not a merged PR. [The maintainer discussion](https://discourse.nixos.org/t/eac-linux-v2-requirements-vs-boot-security-work-in-549372/80560)
and [shim issue](https://github.com/NixOS/org/issues/45) do not establish an
Epic-trusted NixOS signing authority. Personal signing is only the normal path.

## Existing disk and firmware evidence

Jupiter's ESP is `/dev/nvme0n1p1`, mounted at `/boot`, FAT UUID `020D-1E55`,
PARTUUID `3bb4e1e3-4358-4511-9326-cbf43930ce80`: 4 GiB partition, approximately
180 MB used and 4.1 GB available at inspection. Current firmware entry is
`Boot0001 UEFI OS -> \\EFI\\BOOT\\BOOTX64.EFI`; BootOrder is `0001`.

The verified pre-change backup is root-only:
`/persist/secureboot/backups/20261202T175548Z-pre-eac/`.
It contains a full `esp.img`, file tar, file hashes, EFI-variable snapshots,
factory certificates and firmware/boot-entry inventories. Image SHA-256:
`0e74a10213fba971c24afc1463df7200dc3b8a59c99a2e9b72286419650a4889`.
Tar SHA-256:
`1931a9ee554734ebde1522154e3d6cc0bde77683bbcf8551765afc5d73894872`.
File hashes were stable across backup. Read-only FAT checking reported the
mounted volume's dirty bit and boot-sector flag difference, and left the image
unchanged; this is not a cleanly unmounted filesystem image. Prefer the verified
file archive for selective recovery. Do not dd a backup onto a mounted ESP.

Current PK/KEK/db are absent; dbx revocations are present. Setup Mode is enabled,
Secure Boot disabled. Factory defaults are readable: PK has one GIGABYTE
certificate; KEK has Microsoft 2011/2023 and GIGABYTE; db has Microsoft UEFI CA
2011, Windows UEFI CA 2023, Windows Production PCA 2011 and two distinct GIGABYTE
certificates. Equal subjects do not imply equal certificates.

CachyOS warns that `--firmware-builtin` can duplicate certificates and cause
Secure Boot Violation on **Gigabyte/ASUS**. Do not blindly use that flag, restore
factory keys, or omit unique OEM authorities. The offline enrollment preparer
retains and de-duplicates complete factory KEK/db entries by type and bytes,
adds the owner's KEK/db and CachyOS CA, and prepares the owner's PK separately.
It never prepares a dbx replacement. Review its inventory before enrollment.

## Private keys and persistence

The existing private keys are encrypted as `secrets/secure-boot/{pk,kek,db}.age`.
PK and KEK have only the two YubiKey recipients and are **not** declared in
`age.secrets`; they are not automatically decrypted. db also has Jupiter's SSH
host recipient for unattended signing and is managed by agenix as the root-only
regular file `/run/secureboot-db.key`, mode 0400.

Boot installation precedes activation; `nixos-rebuild boot` does not activate.
The guarded signer therefore also decrypts **only db** from the same ciphertext
using configured host identities before signing, verifies its public key
against the existing certificate and atomically publishes it under `/run`.
It does not depend on prior activation or use a plaintext persistent-key fallback.

`/persist/secureboot/pki` retains public certificates, the owner GUID and legacy
recovery copies. Original plaintext keys are **not automatically deleted**:
verify YubiKey recovery and an independent encrypted backup before removing them.
Until removed, those originals remain accessible to root. PKI directories stay
root-owned 0700; the signer refuses insecure paths and a mismatched key.
No key rotation, firmware enrollment, TPM sealing or generation is performed.

Host-key encryption protects Git/backups, not a compromised Jupiter root account.
Keep an independent encrypted administrative backup. Never commit, print or
import plaintext private keys into the Nix store. Do not use sbctl setup,
sign-all, rotate-keys, TPM key storage or automatic cryptenroll for this procedure.

## Non-activating preparation

From the repository, build the full closures, not only drvPaths/dry runs:

```sh
nix build .#jupiter-secureboot --out-link /tmp/jupiter-normal
nix build .#jupiter-eac-boot --out-link /tmp/jupiter-eac-boot
nix build .#jupiter-secureboot-stage --out-link /tmp/jupiter-sign-stage
nix build .#jupiter-secureboot-sbctl-config --out-link /tmp/jupiter-sbctl-config
nix build .#eac-deploy --out-link /tmp/jupiter-eac-deploy
nix build .#eac-prepare-enrollment --out-link /tmp/jupiter-enrollment-tool
```

Keep these build-result GC roots until deployment roots/profiles are established.
A copied EFI file alone cannot retain the referenced NixOS closure. Building or
staging must not call nixos-rebuild boot/switch or modify the active ESP.

Offline key generation, if the PKI does not already exist:

```sh
sudo install -d -m0700 /persist/secureboot/pki
# Inside: nix shell --inputs-from . nixpkgs#sbctl nixpkgs#dosfstools nixpkgs#efitools nixpkgs#efibootmgr nixpkgs#sbsigntool nixpkgs#rsync
sudo "$(command -v sbctl)" --config /tmp/jupiter-sbctl-config create-keys
sudo find /persist/secureboot/pki -type d -exec chmod 0700 {} +
sudo find /persist/secureboot/pki -type f -name '*.key' -exec chmod 0600 {} +
sudo /tmp/jupiter-enrollment-tool/bin/eac-prepare-enrollment \
  --pki /persist/secureboot/pki \
  --factory-variables /persist/secureboot/backups/20261202T175548Z-pre-eac/efivars \
  --out /persist/secureboot/enrollment
```

Do not overwrite an existing PKI or enrollment directory; inspect it instead.
The preparer only reads **public certificates**, never private key contents.
With the inspected factory defaults, expect 1 PK, 4 KEK and 7 db entries. Save
and review `inventory.json` and `SHA256SUMS`; compare the CachyOS CA fingerprint.
No EFI variables have been changed by these commands.

For actual normal signed-artifact validation, create a **regular scratch file**
(not a disk device) under `/persist/secureboot/staging`, mode 0600, truncate it
to 4 GiB, format that file FAT32 and loop-mount it at
`/persist/secureboot/staging/normal-esp`. Then run:

```sh
sudo /tmp/jupiter-sign-stage/bin/secure-boot-stage /persist/secureboot/staging/normal-esp
```

The helper refuses `/boot`, its aliases/bind mounts and any non-FAT target.
It signs installed normal generations and the new normal system using real
host-only keys. It neither creates EFI entries nor changes the active ESP.
Verify manager/stub signatures and the stubs' `.linuxh` / `.initrdh` hashes;
inspect normal module-certificate binding, qrcam and initrd artifacts. Keep the
scratch filesystem mounted only while preparing/inspecting it.

Run `eac-deploy check --bundle /tmp/jupiter-eac-boot --esp /boot` read-only once
the entire EAC bundle is built. No unsigned/manual fake boot bundle is a valid
substitute for a completed system build.

Completed non-activating validation: both full systems and the internal EAC
bundle build; normal staging signs nine retained/new generation stubs and both
manager paths. All eleven PE signatures and all kernel/initrd hash bindings
verify. The new normal image contains the complete 1,998,360-byte module trust
bundle; the matching qrcam driver's CMS signature verifies against its embedded
certificate. Real-ESP EAC preflight verifies upstream signatures and hashes.
Prepared closures are GC-rooted under `/persist/secureboot/builds/`.
These checks do not prove firmware boot, historical-generation module policy,
native EAC service operation, Heroic compatibility or Fortnite acceptance.

## Staged installation — separate explicit approvals required

**These commands are a reviewed procedure, not authorization to execute them.**
No step automatically continues into the next. Stop on any failed verification.
Back up nonpersistent user data: both paths retain Jupiter's existing darlings
initrd, which rolls back the root subvolume on boot.

### A. Approval: write the active ESP

Present backup verification, complete build results, staged signatures, free
space and an exact proposed file list first. No key/EFI-variable changes here.
With the scratch FAT mounted and inspected:

```sh
sudo "$(command -v rsync)" -r --checksum --delay-updates \
  /persist/secureboot/staging/normal-esp/EFI/ /boot/EFI/
sudo /tmp/jupiter-eac-deploy/bin/eac-deploy install \
  --bundle /tmp/jupiter-eac-boot --esp /boot --approve-esp-write
sync
```

Do not copy the scratch loader.conf yet. Do not use rsync --delete. Verify all
new active-file signatures/hashes after copying. EAC deployment retains its own
GC root and leaves the normal default/menu configuration intact.

### B. Approval: activate the new boot configuration

Before enabling Secure Boot, inspect and move the obsolete stock
`/boot/loader/entries/nixos-*.conf` files into a root-only directory in the
verified backup, preserving `cachyos-eac.conf` and other operating systems'
entries. This is reversible menu migration, not deleting NixOS generations.
Then, only after this separate approval:

```sh
sudo nix-env --profile /nix/var/nix/profiles/system --set "$(readlink -f /tmp/jupiter-normal)"
sudo /tmp/jupiter-normal/bin/switch-to-configuration boot
```

This changes the system profile and boot configuration, not the current running
userspace. The guarded upstream installer signs normal generations, updates
shared loader.conf and collects its unused owned payloads. Validate all normal
stubs and the unchanged EAC loader/entry afterward. **Do not run switch**.

### C. Approval: create EFI boot entries

These commands add entries without changing BootOrder. Verify the ESP's current
PARTUUID/device still match the inspection before executing:

```sh
sudo "$(command -v efibootmgr)" --create-only --disk /dev/nvme0n1 --part 1 \
  --label 'NixOS (signed)' --loader '\EFI\systemd\systemd-bootx64.efi'
sudo "$(command -v efibootmgr)" --create-only --disk /dev/nvme0n1 --part 1 \
  --label 'CachyOS EAC (NixOS)' --loader '\EFI\cachyos-eac\systemd-bootx64.efi'
```

Use the actual returned IDs; do not guess them. Preserve original Boot0001 and
BootOrder. No BootNext or reboot is implicit. Obtain new approval if changing
BootOrder/BootNext later. The same normal signed manager is also at the existing
fallback path, so the existing default entry remains usable.

### D. Approval: enroll firmware keys

Preconditions: completed/staged/installed signed normal path, preserved recovery
entry, current Setup Mode, reviewed 1/4/7 certificate inventory, secure key
backup, matching motherboard revision and intact saved dbx. Confirm that Secure
Boot is still disabled before enrolling; PK enrollment leaves Setup Mode and
firmware behavior must not be assumed harmless. Do not use a personal MOK.

The [efitools 1.9.2 manual](https://manpages.debian.org/testing/efitools/efi-updatevar.1.en.html)
documents `-e -f` for raw EFI signature lists **only in Setup Mode**. After
separate approval and inventory review, enroll db first, KEK second, PK last:

```sh
sudo "$(command -v efi-updatevar)" -e -f /persist/secureboot/enrollment/db.esl db
sudo "$(command -v efi-updatevar)" -e -f /persist/secureboot/enrollment/KEK.esl KEK
sudo "$(command -v efi-updatevar)" -e -f /persist/secureboot/enrollment/PK.esl PK
```

Never write dbx. Re-read all enrolled authorities and compare dbx byte-for-byte
afterward. No TPM clearing, ownership changes or experimental Option-ROM safety
overrides are permitted.

### E. Approval: firmware changes and reboot

Use the verified BIOS instructions below. Enable PTT/VT-d, disable CSM, enable
Secure Boot only after trusted paths and keys are ready. Each reboot requires
its own approval; use a full firmware reboot, not the inherited reboot-kexec.
First boot normal and verify SecureBoot=1, SetupMode=0, TPM2, signatures, lockdown
and **qrcam**. Then separately approve another boot: F12 -> CachyOS EAC (NixOS),
then the EAC menu item. Run `eac-diagnose` as root. PCR readability is not replay,
quote verification or Epic acceptance; do not launch Fortnite as a substitute
for completing platform validation.

## Gigabyte Z790 AORUS ELITE AX BIOS instructions

Primary sources: [board manual Rev. 1105](https://download.gigabyte.com/FileList/Manual/mb_manual_z790-ae-series_1105_e.pdf),
[board-linked Intel 700 BIOS manual](https://download.gigabyte.com/FileList/Manual/mb_manual_intel700series-bios_e.pdf),
[rev. 1.x support](https://www.gigabyte.com/Motherboard/Z790-AORUS-ELITE-AX-rev-1x/support).
Page numbers below are **PDF pages**. BIOS FL dated June 19, 2025 matches the
rev. 1.x release table, but DMI does not identify the PCB revision. Read the
physical **REV: X.X** marking (board manual p. 2); do not flash another revision.
No BIOS update is part of this procedure.

| Action | Verified path/control | BIOS PDF page |
| --- | --- | --- |
| Enter setup | Delete during POST; F2 switches Easy/Advanced | 2–5 |
| Enable firmware TPM | Settings -> Miscellaneous -> Intel Platform Trust Technology (PTT) -> Enabled | 22 |
| Enable Intel DMA isolation | Settings -> Miscellaneous -> VT-d -> Enabled | 22–23 |
| Inspect TPM | Settings -> Trusted Computing | 23 |
| Disable legacy boot | Boot -> CSM Support -> Disabled | 27 |
| Configure Secure Boot | Boot -> Secure Boot, available with CSM disabled | 28 |
| Select internal path once | F12 Boot Menu or Save & Exit -> Boot Override | 3, 29 |
| Leave ordinary setup inspection | Save & Exit -> Exit Without Saving | 29 |

PTT supplies TPM 2.0; VT-x alone is not VT-d. Do **not** select TPM Clear, reset,
pending TPM operations or factory-key restoration. The manual does not document
Trusted Computing's subordinate controls or FL's exact Custom/Key Management
file-enrollment dialogs. Obtain photographs of the actual pages before using
those controls; do not invent labels or assume exiting without saving undoes
an already executed key write. Linux-side reviewed ESL enrollment avoids relying
on an undocumented firmware file picker and does not require USB media.

CachyOS additionally documents a Gigabyte “Reset Without Saving” trap after
reset-to-Setup-Mode. The system is already in Setup Mode; do not reset keys again.
Avoid enabling Standard mode/Restore Factory Keys if that removes the custom
CachyOS/owner union. A successful Secure Boot flag alone does not prove which
certificates the firmware used; inspect the TPM boot log after reboot.

## EAC native service and launcher investigation

Official pristine installer 0.1.7 is packaged, SHA-256
`f7ca164b189b88197ed8a7041bae54310f51d859ed26853c83703e1be8d4580c`.
It is dynamically linked through `/lib64/ld-linux-x86-64.so.2` and self-updates;
never patchelf or strip it. Its appended code-signature authenticity has not
been independently validated with a published upstream verification procedure.

Further static analysis resolved authorization: upstream `authorizeuser`
creates an **empty regular file** at
`/var/lib/easyanticheat_eos/authorizedusers/<uid>`; admission checks the peer's
kernel-provided SO_PEERCRED UID. No fabricated token is needed, but genuine
upstream authorization is preferable to manufacturing installation state.
`verify-installation` can contact the abstract socket and start the privileged
service, so it is **not necessarily a passive diagnostic**.

Immutable mode detects read-only `/usr` or SteamOS, not NixOS. It generates an
ext4 sysext at `/var/lib/extensions/easyanticheat_eos.raw`, refreshes sysext and
writes conventional `/usr` executable/unit paths. Updates validate the supplied
code signature/version before running an update helper. NixOS unit discovery,
FHS ABI, authenticated writable-update storage and sysext lifecycle remain
untested. No installer/service was executed on the host. Native installation
and authorization are reserved for the user's separately approved direct
Jupiter test; no VM is required or prepared by this experiment.

Epic documents **Epic Games Launcher + Proton**. Heroic documents UMU/default
Proton-CachyOS capabilities, not EAC-v2 certification. Existing Steam Proton EAC
Runtime does not establish v2 compatibility. No daemon is installed by this
experiment. A future real service integration must persist its upstream state,
authorization and update/sysext data under `/persist`; do not provision TPM
secrets or alter TPM ownership to compensate for missing integration.

## Compliance and recovery boundaries

| Requirement | Implemented / still requires proof |
| --- | --- |
| Trusted EAC kernel/modules/manager | Original signed artifacts preserved and verified; Epic acceptance of this NixOS session untested |
| Normal Secure Boot and qrcam | Signed stub architecture and aggregated module-cert image binding; full artifact/runtime validation required |
| TPM2 / measured boot | PTT enabled and automated runtime checks reported passing; actual EAC attestation remains unverified |
| Lockdown / IOMMU / kexec / BPF | EAC configuration enforces the settings; automated runtime checks reported passing |
| IMA / UKI / initrd policy | No additional mandatory policy published in reviewed Epic pages; CachyOS documents external unsigned initrds |
| Persistent keys / closures | Private PKI outside Git/store; rebuild deployment retains EAC roots before ESP publication |
| Native service / Heroic | Protocol investigation advanced; end-to-end installation, updates and gameplay still blocked/unverified |

If firmware remains reachable but rejects boot, separately approve disabling
Secure Boot temporarily and boot the preserved internal normal path. Restore
selected files/entries from the verified archive only after approval. Keep the
original generations and all active EAC GC roots; never garbage-collect the
only working recovery closure. Removing EAC's entry does not authorize deleting
its root while any installed entry still references it. CMOS reset does not
promise to restore authenticated variables; firmware flashing is a distinct,
potentially destructive recovery operation, not a normal test step.

## Changed files

`flake.nix` exposes normal system/staging/config and EAC deployment/enrollment
outputs. `hosts/jupiter/modules.nix` enables normal signing and automatic EAC
deployment, not an EAC child of normal signed generations. `hosts/jupiter/default.nix`
uses the kernel-shipped qrcam driver and retains its normal autoload/options
while excluding it in EAC. `modules/system/default.nix` imports the new signing
module. `modules/system/boot/secure-boot/{default,installer,kernel-image,stage,
darlings}.nix` implement upstream signing, private-key
preflight, module trust binding, safe offline staging and persistence.
`eac/default.nix` now builds a versioned internal bundle; `deployment.nix` and
`enrollment.nix` implement the staged tools. Agent guidance describes the new
structure. No other host, flake input, credential or private key is changed.
