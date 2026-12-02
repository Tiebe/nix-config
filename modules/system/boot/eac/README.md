# Jupiter EAC experiment

This is **not a working or Epic-accepted Fortnite configuration**. It imports
CachyOS's signed boot artifacts and builds a NixOS EAC specialisation without
installing it. Required EAC userspace integration, firmware setup and real
attestation remain blockers. No bypasses, custom EAC protocols or local signing
of upstream binaries are used.

## Sources and verified artifacts (2026-12-02)

Primary requirements:

- [Epic Linux v2 requirements](https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2)
- [Fortnite beta announcement](https://onlineservices.epicgames.com/news/eac-linux-v2-brings-fortnite-to-linux-in-beta)
- [Epic player guide and official service download](https://www.easy.ac/support/articles#linux-setup)
- [CachyOS EAC setup](https://wiki.cachyos.org/configuration/easy_anti_cheat/)
- [CachyOS kernel packaging](https://github.com/CachyOS/linux-cachyos/tree/master/linux-cachyos-eac)
- [Bootloader and certificate packaging](https://github.com/CachyOS/CachyOS-PKGBUILDS/tree/master/eac)
- [Official package repository](https://mirror.cachyos.org/repo/x86_64/cachyos/)

The supplied Nixpkgs `/pull/549372` URL redirects to an **open tracking issue**,
not a merged PR: [end-to-end boot security](https://github.com/NixOS/nixpkgs/issues/549372).
Also reviewed: [NixOS EAC discussion](https://discourse.nixos.org/t/eac-linux-v2-requirements-vs-boot-security-work-in-549372/80560)
and [NixOS shim organizational issue](https://github.com/NixOS/org/issues/45).
They do not establish that NixOS has an Epic-trusted signing authority today.

All three reported CachyOS package names actually exist:

| Package | Pinned repository version | Authentication |
| --- | --- | --- |
| linux-cachyos-eac | 7.3.5-2, x86_64 | Valid detached OpenPGP and EFI Authenticode signatures |
| systemd-boot-cachyos-signed | 262.2_1-1, x86_64 | Valid detached OpenPGP and EFI Authenticode signatures |
| cachyos-eac-signing-key | 1-2, any | Valid detached OpenPGP signature; certificate fingerprint matches upstream recipe |

`packages.nix` pins SHA-256 hashes of each archive **and detached signature**.
The OpenPGP signer is `882DCFE48E2051D48E2562ABF3B607488DB35A47`
(`CachyOS <admin@cachyos.org>`). Its short ID matches CachyOS's repository
instructions; the full key was independently obtained from Ubuntu's keyserver.
The pinned official keyring archive and HTTPS sources bootstrap provenance;
this is not an independent web-of-trust audit or a package transparency log.
Repository retention is not guaranteed: removal of a pinned archive blocks a
fresh fetch rather than silently selecting a different version.

EFI signer: `CachyOS EAC Signing 2026 A`, issued by `CachyOS EAC CA`.
CA DER SHA-256:

```text
2decb6430e3ad1221a4e6fd32000297f13be51dc76ab76f41f26fe44c5e836ad
```

Both EFI binaries have one signature and passed `sbverify --cert` with that CA.
CachyOS documents this chain as EAC-compatible; Epic's older published key list
does not enumerate this particular CA, although its beta announcement names
CachyOS as successfully tested. **Actual acceptance of this imported chain on
NixOS is not verified.** Do not confuse a cryptographically valid signature with
Epic allowlist or attestation acceptance.

Signed kernel SHA-256:
`b90c9ea390ecc35832bb64c3ab983d0814416989be64a7d3abce84011f4457d7`.
Signed loader SHA-256:
`a7e096f6cb7bcdc4f32282f5b2ddbeb22ea2e870f2f5cbde26ec89542764e261`.

## Repository changes

| File | Purpose |
| --- | --- |
| `flake.nix` | Build-only kernel, loader, certificate, installer, diagnostics, Jupiter system/initrd/boot-bundle outputs |
| `modules/system/default.nix` | Static import of the opt-in module |
| `hosts/jupiter/default.nix` | Suppress qrcam package, autoload and modprobe options only inside EAC |
| `modules/system/boot/eac/default.nix` | Specialisation, security settings and non-installing boot bundle |
| `modules/system/boot/eac/packages.nix` | Authenticated binary imports, config metadata and module verifier |
| `modules/system/boot/eac/kernel.config` | Exact config extracted from the pinned signed kernel; checked byte-for-byte at build time |
| `modules/system/boot/eac/diagnostics.nix` | Read-only preflight with explicit failures and unknowns |
| `modules/system/boot/eac/darlings.nix` | Persistence boundary; deliberately no invented EAC service state |
| `modules/system/boot/eac/README.md` | Architecture, trust, operation and unresolved requirements |
| `AGENTS.md`, `hosts/AGENTS.md` | Guidance for the new module and build-only outputs; correct Jupiter's stale darlings matrix |

No new flake input or system package is added to the normal host. Other hosts
keep their existing settings. Normal Jupiter has **no EAC specialisation** by
default. The `jupiter-eac*` outputs evaluate an extended Jupiter configuration
with `tiebe.system.boot.eac.enable = true`, then select its `eac` specialisation.
Do not enable that option in the regular host before reviewing the boot policy.

## Boot architecture

The proposed EAC path is firmware -> original CachyOS-signed systemd-boot ->
original CachyOS-signed kernel + NixOS-generated external initrd -> existing
NixOS userspace and persistent mounts. The kernel's built-in ephemeral module
certificate authenticates the original matching module tree. No local module
builds, kernel rebuilds, UKI wrapping, stripping, patchelf or re-signing occur.
`runCommand` imports do not run normal ELF fixup phases. Only depmod indexes are
added; kernel and module bytes are compared with the authenticated archive.

`boot.kernelPackages` uses Nixpkgs's existing `linuxPackagesFor` scope, with an
immutable binary kernel exposing the actual release, target, version predicates,
features and config interface. Attempts to patch it or change its feature set
fail. A `dev` output contains extracted original vmlinux/BTF, config and the
public module certificate, **not an SDK for compiling external modules**.
This supports Nixpkgs BTF consumers without rebuilding signed code.
Nixpkgs `linuxManualConfig` and the existing xddxdd flake build kernels, so they
cannot preserve CachyOS's original image signatures.

All 6,594 supplied modules are retained compressed as shipped. The verifier
checks their detached CMS/ECDSA-SHA512 signatures against the certificate inside
the authenticated kernel. Empty `modinfo` signer fields are **not** reliable
unsigned-module evidence: the current kmod parser fails to display these ECDSA
signatures. The NVMe module was independently verified with OpenSSL CMS.

The upstream config has Btrfs built-in; NVMe, AHCI, xHCI, USB storage/HID,
AMDGPU, Intel igc and Realtek r8169 support are present. NixOS firmware packaging
and Jupiter's hardware module requests remain inherited. No hardware boot has
been tested, and NIC/firmware functionality is not established by config alone.
The initrd closure supports zstd modules; its `nuke-refs` step must be checked
for byte preservation in the built initrd. With only one immutable module tree,
Nixpkgs's aggregation skips its writable certificate-merging branch; no fake
`modules.cer` is needed. The generated initrd includes Intel microcode already.

Jupiter actually enables darlings in `hosts/jupiter/modules.nix`: the experiment
retains its initrd Btrfs root rollback and `/persist`, `/nix`, `/home`, `/var/log`
mounts. **Booting the experiment performs the same root-subvolume rollback as
normal Jupiter.** Back up nonpersistent data first. No rollback is performed by
building. qrcam is unavailable only in EAC; VR's custom amdgpu and vendor-reset
must remain disabled. The inherited `reboot-kexec` helper cannot work in EAC;
use a real firmware reboot.

### Why a separate boot-media bundle

Pinned Nixpkgs has no `boot.loader.systemd-boot.package` option. Its installer
uses `config.systemd.package` and that package's bootctl/source directory.
Replacing all userspace systemd merely to import a loader is inappropriate.
Specialisations also share the installed bootloader and ESP configuration.

`jupiter-eac-boot` instead produces a **directory**, not an installer or disk
image. It contains `EFI/BOOT/BOOTX64.EFI`, the kernel/initrd, an EAC-only Type #1
entry, public certificates and a symlink retaining the selected stage-2 closure.
It never runs bootctl, writes EFI variables, changes BootOrder or overwrites the
current loader. The first proposed test uses a separate FAT-formatted USB ESP
and firmware's one-time UEFI device menu. It still runs the installed NixOS
system, not a second distribution.

CachyOS's actual guide uses separately generated unsigned initrds and Type #1
entries, and explicitly warns against locally signed UKIs for this path. Epic
requires measured boot but publishes no mandatory signed-UKI, IMA policy, PCR
selection or initrd-attestation protocol in the reviewed pages. This makes the
architecture plausible, **not accepted**: replay the TPM log, verify what was
measured (including cmdline/initrd), and obtain real EAC validation before
claiming compatibility. A locally signed UKI would replace the trusted top-level
signer and is not a solution here.

The existing unsigned normal kernel/loader cannot boot with Secure Boot enabled
unchanged. Immediate safe coexistence means manually turning Secure Boot off
before returning to normal Jupiter. Future normal-boot signing with a separate
personal db key is permitted by Epic's FAQ, but is **not implemented**. Custom
MOKs are different: Epic requires all enrolled MOKs to be well-known. Never
chainload EAC through a personally signed manager and assume it is accepted.

## EAC userspace blocker

Epic requires an on-demand privileged service and eBPF programs, not a kernel
module. The official support page links this [installer](https://modules-cdn.eac-prod.on.epicgames.com/service/linux_x64/easyanticheat_eos_setup).
`eac-service-installer` pins pristine version 0.1.7; SHA-256:
`f7ca164b189b88197ed8a7041bae54310f51d859ed26853c83703e1be8d4580c`.
It is unfree and is never executed or installed by this configuration.

Static inspection establishes an FHS loader (`/lib64/ld-linux-x86-64.so.2`),
libsystemd, libgcc and glibc >=2.34 dependencies; a native systemd service/socket;
self-updates; authorization/state under `/var/lib/easyanticheat_eos`; and an
immutable-system sysext at `/var/lib/extensions/easyanticheat_eos.raw`.
The embedded socket is `@easyanticheat_eos`; service mode uses
`EAC_MODE_SERVICE=1`. This is not enough to safely reproduce installation:
state serialization, authorized-user record contents, installation checks,
update ownership and sysext/unit discovery on NixOS are unverified. An appended
code-signature marker is present, but its authenticity was **not independently
verified**; no public verification instructions or redistribution license were
found on the official download page.

Therefore no speculative systemd unit or authorization file is installed.
Running the upstream installer as root is not part of this experiment's safe
build process. Existing nix-ld is not proof of correct service ABI or lifecycle.
A complete integration must preserve the executable and use the real upstream
installation/authorization contract, then persist its documented state and
possibly sysext on ephemeral-root hosts. No TPM ownership, clearing or secret
provisioning is justified by the reviewed docs. Existing machine-id persistence
is inherited; no new state is generated here.

Epic documents the **Epic Games Launcher and Proton** route. Heroic is retained,
but Heroic/UMU integration with this new service is unverified. Existing Steam
Proton EasyAntiCheat Runtime support does not establish v2 support. Do not copy
Windows EAC service installation recipes into the native service integration.

## Manual firmware preparation — not performed automatically

Use the exact motherboard revision and BIOS manual from
[GIGABYTE support](https://www.gigabyte.com/Motherboard/Z790-AORUS-ELITE-AX-rev-10/support)
(or its matching rev-1.x page). Menu locations vary by BIOS; do not flash firmware
for another board revision. Keep a working recovery USB and any BitLocker/LUKS
recovery credentials before changing Secure Boot keys or TPM-related settings.

1. In firmware setup, enable **Intel Platform Trust Technology (PTT)** / firmware
   TPM and **VT-d** / IOMMU. VT-x alone is not DMA isolation. Do not clear the TPM.
2. Use UEFI boot, not CSM/legacy mode. Check Option ROM/GPU requirements before
   changing CSM or key databases. Leave Secure Boot disabled until a trusted
   boot path and a recovery path have been prepared.
3. Review the [CachyOS Secure Boot guide](https://wiki.cachyos.org/configuration/secure_boot_setup)
   and its EAC guide. The verified chain requires the exact public CachyOS EAC CA
   in firmware **db**. A factory Microsoft-only db does not automatically trust
   this directly signed loader. Verify the DER fingerprint above independently.
4. Enrollment is a **manual administrative operation**, outside these modules.
   Use a supported firmware append/import workflow or a separately reviewed
   sbctl procedure. Preserve necessary PK/KEK/db/dbx and Microsoft/Option ROM
   authorities; do not blindly replace databases. In Setup Mode the ownership
   hierarchy must also be established before Secure Boot becomes active.
   CachyOS's pacman/sbctl paths are not NixOS installation instructions.
5. Never enroll a personal module-signing MOK for the EAC session, sign the
   CachyOS artifacts again, run eac-setup on NixOS, or run sbctl sign-all on them.
   CachyOS reports some firmware can duplicate keys with `--firmware-builtin`;
   exact Gigabyte behavior is not verified here.
6. Enable Secure Boot only when the isolated boot medium is prepared. After
   boot, verify SecureBoot=1, SetupMode=0, TPM2, effective translated IOMMU
   domains, used signing authorities and measured boot. Firmware reporting
   Secure Boot enabled does not itself prove the expected image verification.

## Non-activating builds and safe testing

Build without modifying system generations or the installed bootloader:

```sh
nix fmt -- flake.nix modules/system/default.nix hosts/jupiter/default.nix modules/system/boot/eac/*.nix
nix flake check --no-build
nix build .#eac-kernel .#eac-bootloader .#eac-certificates --no-link
nix build .#eac-diagnostics --out-link result-eac-diagnostics
nix build .#jupiter-eac-initrd --out-link result-eac-initrd
nix build .#jupiter-eac --out-link result-eac-system
nix build .#jupiter-eac-boot --out-link result-eac-boot
```

Do **not** run `nixos-rebuild switch`, `nixos-rebuild boot`, bootctl install/update,
or activate the specialisation from the current running system. Secure Boot
policy is established by reboot, not by switching the userspace profile.

Recorded validation:

| Check | Result |
| --- | --- |
| Scoped `nix fmt -- --check` | Passed |
| Kernel, loader, certificates, diagnostics and pristine installer builds | Passed; CachyOS package/EFI signatures verified; Epic installer hash pinned, code signature unverified |
| All imported module signatures | 6,594 cryptographically verified |
| Verifier negative cases | Tampered module, unsigned module, modified kernel and empty tree rejected; compressed and uncompressed originals accepted |
| Jupiter EAC initrd build | Passed; all 42 included module files byte-identical to the authenticated upstream tree |
| Initrd hardware/persistence inspection | NVMe, AMDGPU and USB storage modules present; AHCI/xHCI/HID/SCSI disk and Btrfs built in; Intel microcode and darlings rollback present; qrcam absent |
| Specialisation isolation | Normal boot remains opt-out; qrcam retained normally and excluded in EAC; root/persist devices inherited; exactly one required LSM argument |
| EAC system and boot-bundle evaluation | Passed |
| Full system/boot-bundle build | Dry-run passed; not built (1,275 derivations required) |
| Whole-flake `nix flake check --no-build` | Normal Jupiter evaluated; blocked by Pluto's pre-existing removed `gnome-photos` package |
| Runtime diagnostic | Executed in the normal non-EAC session; exit 1, 13 failures and 6 unknowns, not an EAC acceptance test |

Independent inspection found appended signature envelopes in all 222 currently
loaded modules' backing files, with no suppressed modinfo errors. That does not
cryptographically validate the normal kernel's module trust chain, but it does
show that blank signer fields alone did not establish unsigned modules.

Inspect the resulting loader entry, kernel hashes/signatures, initrd drivers,
module-byte equality and root-rollback service before any boot. Keep
`result-eac-boot` as a GC root: copied USB files alone cannot protect the
referenced `/nix/store/.../init` closure from garbage collection.

Only after the full bundle builds and the firmware/recovery plan is reviewed,
manually copy **the bundle's EFI and loader directories** to an otherwise unused,
already mounted FAT USB ESP. This can test boot security before service
integration is complete; it does not enable gameplay. Do not
copy over `/boot` or modify its loader.conf. Do not run any formatting, mounting
or copying command unless its device has been positively identified. Select
that USB through the firmware's one-time UEFI menu, not by chainloading through
the normal unsigned loader. This procedure remains an untested boot proposal.
It does not change the default disk boot order.

After an actual EAC boot, run `eac-diagnose` as root. The script only reads
runtime/filesystem/firmware/TPM evidence. Exit 1 means a failed preflight; exit 2
means unresolved evidence. It deliberately never reports full compliance:
file signatures and readable PCRs cannot prove the identity of the executing
kernel, log/PCR consistency, all accepted authorities or Epic's decision.
Do not publish full TPM event logs or device identifiers without review.

To revert: shut down, remove the experimental USB, disable Secure Boot if
returning to the current unsigned normal boot path, and boot Jupiter normally.
No generation deletion or bootloader replacement is needed. Remove build-result
GC roots only when no longer using the experiment. Keep TPM state and existing
keys intact; key removal is a separate manual security-policy decision.

## Requirement-by-requirement status

| Requirement | Implemented evidence / remaining blocker |
| --- | --- |
| Epic-trusted signed kernel | Original CachyOS image and valid CA chain imported; Epic recognition for this NixOS session unverified |
| Signed loaded modules | Original tree, forced verification in kernel, cryptographic verifier; external package/autoload excluded; runtime still untested |
| Secure Boot | Signed loader/kernel available; firmware enrollment/enforcement not performed; reported current session disabled/Setup Mode |
| TPM 2.0 | Kernel TPM2/PTT drivers present; current reported session has no TPM devices; manually enable PTT |
| Measured Boot | Upstream systemd-boot architecture; real firmware log, PCR replay, used authorities and EAC validation untested |
| IOMMU, no passthrough | Intel default-on config and explicit translated-mode cmdline; current reported default translated; hardware/domain verification required after boot |
| Lockdown | Signed kernel forces integrity and cmdline explicitly requests it; reported current session is none |
| kexec disabled at boot | Exact Epic player-guide `sysctl.kernel.kexec_load_disabled=1` cmdline plus sysctl; reported current session is 0 |
| BPF LSM | Built in and explicit active-LSM list; reported current kernel already has bpf active |
| IMA / signed UKI / special initrd policy | Not additional published Epic requirements in reviewed sources; EAC kernel has IMA disabled, and CachyOS documents external unsigned initrds |
| EAC service/eBPF | Official installer pinned, unmodified; no installation/authorization/update integration, so gameplay is blocked |
| Heroic / Proton | Proton and Epic Launcher documented; Heroic/UMU and actual Fortnite launch not verified |
| Persistence | Existing NixOS/darlings/machine-id inherited; native EAC service state persistence cannot be finalized before lifecycle contract is validated |
| Normal boot coexistence | Normal config preserved, isolated media proposed; unchanged unsigned normal path needs Secure Boot off |

Cryptographic validation, build success, successful hardware boot, valid measured
boot and actual EAC acceptance are separate milestones. None implies the next.
