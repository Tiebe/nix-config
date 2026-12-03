# Host Configurations

## OVERVIEW

Each host has three files: `default.nix` (hardware only), `modules.nix` (all `tiebe.*` toggles), `hardware-configuration.nix` (generated). Mercury (WSL) has no hardware-configuration.nix.

## HOST MATRIX

| Host | CPU | GPU | FS | DE | Darlings | Evict | Kernel | stateVersion |
|------|-----|-----|----|----|----------|-------|--------|--------------|
| jupiter | Intel | AMD | btrfs | Plasma + Hyprland | **true** | false | CachyOS | 24.05 |
| victoria | AMD (Framework) | AMD | btrfs | Hyprland | **true** | **true** | CachyOS zen4 | 25.05 |
| pluto | Intel | Intel + DisplayLink | ext4 | GNOME | false | false | default | 23.11 |
| mercury | — (WSL2) | — (WSLg) | — | GNOME | false | false | WSL | 24.05 |

## SPECIAL HOSTS

- **victoria** — Designated test host. Full ephemeral root + two-tier home. Use for `nix build --dry-run` validation.
- **installer/** — Not a real machine. Generates ISO with disko partitioning via `nixos-generators`.
- **victoria-test-vm** — VM variant defined in flake.nix for testing. Uses `lib.mkForce` + `builtins.toFile` to bypass real secrets.
- **jupiter and victoria** — `desktop.hyprland.keyring.enable` provides GNOME
  Keyring in their greetd sessions; victoria persists the encrypted keyring.
- **jupiter and victoria** — `terminal.utils.reverse-engineering.enable` installs
  REA's Linux analysis toolchain, including Cutter, and exports its provider paths.
  The former `desktop.apps.rea.enable` option has been removed. REA agent registration is
  user-managed with `npx -y rea-agents@6.4.0 setup` after a fresh login.
- **jupiter** — `desktop.apps.heroic.enable` installs Heroic Games Launcher.
  `tiebe.system.boot.secureBoot.enable` signs normal generations using persistent
  private keys outside Git/store. `eac.internal.autoUpdate` makes ordinary
  `sudo nixos-rebuild switch` build and deploy the separate official EAC boot
  path after normal signing. EAC remains outside normal signed generations.
  Its specialisation omits qrcam's load request; normal qrcam uses CachyOS's
  matching v4l2loopback, not a duplicate external package. Standalone
  `jupiter-secureboot` / `jupiter-eac-boot` outputs remain recovery tools.
  Firmware keys, EFI entries and reboot are never managed by the rebuild hook.
  See `modules/system/boot/eac/README.md` for routine updates and recovery.
- **victoria** — `desktop.apps.solidcraft.enable` installs SolidCraft and its MCP CLI.

## JUPITER HARDWARE INVENTORY

- Steelseries Nova Arctis Pro Wireless
- Three monitors:
  - 1× 1440p 27" 155Hz
  - 1× 1440p 32" 165Hz
  - 1× 1080p 22" 60Hz
- HyperX Solocast microphone
- 8BitDo Ultimate 2 controller
- Stream Deck
- Logitech Brio webcam
- RevoScan USB scanner (`2207:110c`): Jupiter's `default.nix` grants the active
  desktop user USB access through a device-specific udev `uaccess` rule.

## WHERE TO LOOK

| Task | File | Notes |
|------|------|-------|
| Enable/disable a module | `<host>/modules.nix` | All `config.tiebe.*` toggles live here |
| Change kernel/GPU/hardware | `<host>/default.nix` | Hardware-specific only |
| Add a new host | Copy victoria as template | Most complete config |
| Test changes | `nix build .#nixosConfigurations.victoria.config.system.build.toplevel --dry-run` | |

## CONVENTIONS

- `default.nix` — NEVER put module toggles here. Hardware/kernel/hostname/stateVersion only.
- `modules.nix` — One flat attrset: `config.tiebe = { ... };`. Imports `../../modules`.
- Two users configured: `tiebe` (primary) and `robbin` (secondary, jupiter+pluto only).

## ANTI-PATTERNS

- Adding module toggles to `default.nix` instead of `modules.nix`
- Forgetting to add new module toggle to ALL relevant hosts' `modules.nix`
- Editing `hardware-configuration.nix` by hand (it's generated)
