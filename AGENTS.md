# Agent Guidelines for nix-config

## CRITICAL RULE

**Always commit after every change.** No exceptions. Every file edit, addition, or
deletion must be followed by a `git add` and `git commit` before moving on.
This is mandatory for every change, no matter how small.
Use descriptive commit messages (see Git section below).

---

## AGENTS.MD MAINTENANCE

**Update AGENTS.md files whenever the project structure changes.** This includes:
- Adding new files or modules
- Removing files or modules
- Renaming or moving files
- Adding new hosts
- Changing module categories or option namespaces
- Any other structural or documentation change that affects agent guidance

**When in doubt: update AGENTS.md, then commit immediately.**

When making structural changes, update the relevant AGENTS.md file(s):
- Root `AGENTS.md` — for project-wide changes (new hosts, categories, flake inputs)
- `modules/desktop/apps/AGENTS.md` — for desktop app module changes
- `modules/services/AGENTS.md` — for service module changes
- `hosts/AGENTS.md` — for host configuration changes

Keep AGENTS.md accurate. Stale documentation is worse than no documentation.

---

## Project Overview

NixOS flake-based system configuration using flakes. Pure Nix — no other languages. Manages multiple hosts with a modular architecture.

- **Hosts**: jupiter, pluto, victoria, mercury (all x86_64-linux)
- **Modules**: `modules/{base,desktop,system,services,terminal}/`
- **Host configs**: `hosts/<hostname>/`
- **Overlays**: `overlays/`
- **Secrets**: `secrets/` (agenix/ragenix — do NOT modify without explicit instruction)
- **CI**: `.forgejo/workflows/`

---

## Build, Format & Validate

```bash
# Format all Nix files (alejandra)
nix fmt

# Validate the flake (evaluates all outputs, catches syntax/eval errors)
nix flake check

# Build a specific host configuration (dry-run)
nix build .#nixosConfigurations.<host>.config.system.build.toplevel --dry-run
# Replace <host> with: jupiter, pluto, victoria, mercury

# Build and switch on the current host
sudo nixos-rebuild switch --flake .#<host>

# Apply config on the current host
sudo nixos-rebuild switch --flake .

# Update flake inputs
nix flake update

# Check evaluation for all hosts (defined in flake.nix checks)
nix flake check --no-build
```

**There are no tests.** Validation is `nix fmt` + `nix flake check`.
Always run both before committing.

---

## Git Workflow

### Commit Rules

1. **Commit after every change** — atomic commits, one logical change each
2. Run `nix fmt` before committing
3. Run `nix flake check` before committing
4. Never leave uncommitted changes

### Commit Message Style

Use conventional commits when the scope is clear:

```
feat(desktop): add Firefox PWA support
fix(services): correct Docker network config
chore(flake): bump inputs
refactor(base): simplify locale module
```

For simple changes, a short descriptive message is acceptable.

---

## Code Style Guidelines

### Formatting

- **Formatter**: `alejandra` (configured in `flake.nix`)
- Always run `nix fmt` before committing
- **Indentation**: 2 spaces, no tabs
- **No trailing commas** in attribute sets or lists
- **Lists** (2+ items): one item per line
- **Lists** (1 item): inline is fine
- **Attribute sets**: one key-value pair per line; inline only for single short entries
- **`with pkgs;`**: used on the same line as `[` for package lists
- **Multiline strings**: use `'' ... ''` for embedded shell scripts
- **String interpolation**: `${pkgs.package}/bin/executable`
- **Comments**: `#` for inline/above; `/* */` for section headers
- Always run `nix fmt` (alejandra) — it handles most formatting automatically

### Module Structure

Every module that owns options follows this pattern:

```nix
# modules/<category>/<name>/default.nix
{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.tiebe.<category>.<name>;
in {
  imports = [
    ./darlings.nix  # Always import darlings companion
  ];

  options = {
    tiebe.<category>.<name> = {
      enable = mkEnableOption "<description>";
    };
  };

  config = mkIf cfg.enable {
    # Main module configuration
  };
}
```

Key rules:
- Function arguments: one per line, full list
- `}: let` on the same line as the closing brace
- Always `inherit (lib) ...;` — never `with lib;`
- Always gate config with `mkIf cfg.enable`
- Options live under `tiebe.<category>.<module>`

### Complex Options

For options beyond a simple enable toggle:

```nix
options.tiebe.<category>.<module> = {
  enable = mkEnableOption "<description>";
  someOption = lib.mkOption {
    type = types.str;
    description = "What this option does";
  };
};
```

### Aggregator Files (default.nix)

Aggregator files that just import submodules use a minimal signature:

```nix
{inputs, ...}: {
  imports = [
    (import ./submodule.nix {inherit inputs;})
  ];
}
```

### lib Usage

- Use `lib.mkMerge`, `lib.mkBefore`, `lib.mkForce`, `lib.mkDefault` with the `lib.` prefix
- Use `inherit (lib) ...;` in let-bindings for frequently used functions
- Do NOT use `with lib;` at the top level
- Do NOT define custom lib functions — use nixpkgs lib exclusively

### home-manager Integration

home-manager config goes inside the same `mkIf` block:

```nix
config = mkIf cfg.enable {
  # NixOS-level config here

  home-manager.users.tiebe = {
    # home-manager config here
  };
};
```

### Darlings Pattern (Persistence)

**CRITICAL RULES**:
1. **NO conditional imports**: Never use `imports = mkIf condition [ ./file.nix ]` - causes infinite recursion
2. **Static imports only**: All imports must be static; use `mkIf` inside `config` for conditional logic
3. **Two-condition gating**: Every `darlings.nix` MUST check BOTH `darlings.enable && cfg.enable`

```nix
# modules/<category>/<name>/darlings.nix
{ config, lib, ... }: let
  inherit (lib) mkIf;
  cfg = config.tiebe.<category>.<name>;
  darlings = config.tiebe.system.boot.darlings;
in {
  config = mkIf (darlings.enable && cfg.enable) {
    # Persistence configuration specific to this module
  };
}
```

### Naming Conventions

- **Options prefix**: `tiebe.<category>.<name>`
  - Categories: `base`, `system`, `desktop`, `services`, `terminal`
  - Examples: `tiebe.system.boot.darlings`, `tiebe.services.docker`
- **File naming**: kebab-case (e.g., `ssh-server.nix` → `ssh-server/`)
- **Folders**: Module folders are kebab-case, containing `default.nix` and `darlings.nix`

### Imports

- Use static imports only
- Parent `default.nix` files import child folders: `./docker` not `./docker.nix`
- Import order doesn't matter but keep alphabetical when possible

---

## Secrets Management

Managed by **agenix** (ragenix). Encrypted with yubikey + host SSH keys.

- Secrets stored in `secrets/` directory with `.age` extension
- Secret declarations: `secrets/secrets.nix`
- Public keys defined in `secrets/secrets.nix`
- YubiKey-based encryption with age-plugin-yubikey
- **Do NOT edit secrets** unless explicitly asked
- **Do NOT commit unencrypted secret material**
- Never commit plaintext secrets

---

## Erase Your Darlings (Ephemeral Root)

**Concept**: Root filesystem is ephemeral (tmpfs/erased on reboot). Persistence is opt-in via the darlings pattern.

**Key Module**: `modules/system/boot/darlings/`

When `tiebe.system.boot.darlings.enable = true`:
- `/etc/nixos` → symlinked to `/persist/etc/nixos`
- `/etc/machine-id` → symlinked to `/persist/etc/machine-id`
- SSH host keys moved to `/persist`
- Each module handles its own persistence in `darlings.nix`

Root rollback runs as the systemd initrd oneshot `darlings-rollback.service`.
It requires and waits for the configured root filesystem's device, and
`sysroot.mount` requires it to finish successfully before mounting the root.
The service mounts the Btrfs top level, deletes the current `root` subvolume
and its nested subvolumes, and restores `root` from `root-blank`; an exit trap
unmounts the temporary mount on success or failure. Scripted initrd options
such as `boot.initrd.postDeviceCommands` are no longer supported by NixOS.

## Evict Your Darlings (Two-Tier Home)

**Concept**: Separates config files from personal data in home directory.

**Key Module**: `modules/system/boot/evict-darlings/`

When `tiebe.system.boot.evictDarlings.enable = true`:
- Home directory becomes `/users/<username>/` (not `/home/`)
- `config/` - Application configuration files
- `home/` - User documents and personal files
- Applications may need HOME override (see firefox example)

**⚠️ CRITICAL: DO NOT use systemd tmpfiles for /users/ directory**

Tmpfiles rules create files/directories as root:root before the user exists, causing permission errors. For evict-darlings persistence:
- Use `home-manager` to create directories on first login
- Use systemd user services with proper `User=` directives
- NEVER use `systemd.tmpfiles.rules` for paths under `/users/`

---

## Module Categories

```
modules/
├── base/          # Base system (age, locale, nix)
├── desktop/       # Desktop environments and apps
│   ├── apps/      # Desktop applications
│   ├── gnome/     # GNOME DE
│   ├── hyprland/  # Hyprland WM
│   ├── plasma/    # KDE Plasma
│   └── theme/     # Theming (Catppuccin)
├── services/      # System services (docker, ssh, etc.)
├── system/        # System config (boot, networking, sound, users)
└── terminal/      # Terminal environment (zsh, utils)
```

`modules/terminal/utils/advanced/` supplies Distrobox, Android tools, tmux and
ShellGPT. AyeChat and its standalone package helper have been removed.

`modules/desktop/apps/heroic/` provides Heroic Games Launcher through
`tiebe.desktop.apps.heroic.enable` (currently Jupiter only), using `pkgs.heroic`.

`modules/system/boot/eac/` supplies the opt-in `tiebe.system.boot.eac` module,
upstream-signed binary packages, exact embedded `kernel.config` metadata and
read-only diagnostics. Jupiter's normal bootloader installation hook builds and
deploys the independently evaluated EAC bundle when `eac.internal.autoUpdate`
is enabled; `sudo nixos-rebuild switch` updates both boot paths. EAC never passes
through the personal signer. Payload directories are shared across stage-2-only
updates; each installed closure is retained under
`/nix/var/nix/gcroots/cachyos-eac`. Standalone `jupiter-eac*` outputs and the
approval-gated `eac-deploy` remain available for recovery. No hook enrolls keys,
changes EFI entries, BootOrder or TPM state, or reboots. The offline enrollment
tool only prepares public certificates. No EAC daemon is installed or claimed
accepted by Epic.

`modules/system/boot/secure-boot/` owns `tiebe.system.boot.secureBoot`, enabled
only on Jupiter. `secrets/secure-boot/{pk,kek,db}.age` contains the existing
encrypted keys: PK/KEK have only YubiKey recipients, db also has Jupiter's host
recipient. Only db is declared as an agenix runtime secret, root-only under
`/run/secureboot-db.key`. The guarded signer decrypts db before boot installation
too, because activation has not happened yet. Public certificates/recovery
material remain in `/persist/secureboot/pki`; plaintext private keys must never
be Nix paths or store inputs. Original plaintext recovery copies are not
automatically deleted. EAC disables personal signing. Normal rebuilds install
both boot paths; key enrollment, EFI-entry changes and reboot stay manual.

`modules/terminal/utils/reverse-engineering/` is enabled by
`tiebe.terminal.utils.reverse-engineering.enable` (Jupiter and Victoria).
It owns REA's Linux analysis toolchain; the duplicate desktop `rea` module and
its package helper have been removed. Alongside Node.js 24/npm, procps, prlimit,
Ghidra/JDK 21, GNU binutils, GDB, Rizin, JADX/Apktool/ADB, Binwalk/Unblob,
mitmproxy, TShark/capinfos, Chromium, WABT, sigrok and Wakaru, it supplies Cutter,
aapt, apksigner, Frida, file, dtc, ilspycmd, solc and tcpdump. Provider paths and all REA prlimit overrides are
exported through `environment.sessionVariables`; the pwntools Python environment
is isolated and does not replace the user's Python. Local package overrides pin
REA's admitted WABT 1.0.42, sigrok 0.7.2, pyelftools 0.33 and Unicorn 2.1.2
profiles. The pinned JADX headless MCP JAR is separate from ordinary `jadx`.

REA itself runs through `npx -y rea-agents@6.4.0`; the module does not modify
agent registrations, skills or licensed Hopper/IDA/JEB installations. After
switching and starting a fresh login session, run `npx -y rea-agents@6.4.0 setup`
to review and apply agent registration, then restart the selected agent.
Provider readiness can be checked with
`npx -y rea-agents@6.4.0 doctor --provider ghidra --json`.
REA's general host check currently does not recognize NixOS, but its scoped
Ghidra check and native decompilation work with this toolchain.

The Helix module intentionally installs no TypeScript/JavaScript language
server; TypeScript, JavaScript, TSX and JSX retain syntax highlighting but have
empty language-server lists and automatic formatting disabled.

`modules/desktop/apps/solidcraft/` uses the upstream `inputs.solidcraft` package
for the desktop app and `solidcraft-cli` MCP server, with upstream's own pinned
Nixpkgs. Victoria enables it; its darlings companion persists settings and
recovery data in the user's XDG data directory. OMP's MCP entry is managed
separately in `~/.omp/agent/mcp.json`.

`modules/desktop/hyprland/programs/` holds the session shell modules, and they
are mutually exclusive; exactly one of these three stacks is enabled per host:

1. `waybar` + `swaync` + `wlogout` — GTK stack, paired with `hyprland.lock`
   (hyprlock), `hyprland.idle` (hypridle) and `desktop.apps.rofi`.
2. `quickshell` — in-repo QML shell (bar, notification popups/center, session
   menu). Its QML lives in `programs/quickshell/qml/`, is built into the store by
   `programs/quickshell/default.nix` and run with `qs --path`; commands it invokes
   are substituted into `Commands.qml.in`.
3. `dankMaterialShell` — upstream DankMaterialShell from the
   `dank-material-shell` flake input (`programs/dank-material-shell/`). It also
   replaces the launcher (spotlight), clipboard history, wallpaper handling,
   lock screen and idle handling, so `hyprland.lock`, `hyprland.idle` and
   `apps.rofi` must be off; `hyprpaper` switches itself off when it is enabled.
   Authentication is handled by Home Manager's `hyprpolkitagent`; DMS's agent
   is disabled with `DMS_DISABLE_POLKIT=1` to avoid duplicate registration.
   Settings and session state are runtime-written, so `darlings.nix` persists
   `DankMaterialShell` under `/persist`.

Each shell module asserts that the ones it replaces are disabled, and
`binds.nix` points the launcher, clipboard, lock, session-menu and
notification keys at whichever shell is enabled.

The shared Hyprland module enables Polkit and its NixOS setuid `pkexec` wrapper,
including in Jupiter's inherited EAC configuration. Authentication remains
subject to the normal Polkit/PAM policies; no passwordless rule is added.

`modules/desktop/hyprland/keyring/` enables GNOME Keyring's Secret Service for
Hyprland. greetd includes the `login` PAM stack, which unlocks the login
keyring with the user's password. Its `darlings.nix` persists
`~/.local/share/keyrings` on ephemeral-root hosts.

`modules/desktop/hyprland/share-picker/` replaces xdg-desktop-portal-hyprland's
Qt share picker (`screencopy:custom_picker_binary` in `~/.config/hypr/xdph.conf`)
with a script that answers screencast requests with the running game — the
capture source is chosen by the portal on Wayland, never by the requesting app.
Game detection is `hyprctl clients` filtered by the `sharePicker.gameClasses` /
`sharePicker.excludeClasses` regexes; with no match, or with
`$XDG_RUNTIME_DIR/xdph-manual-picker` present, the normal dialog opens. The
companion piece is the `AutoGameGoLive` Vencord userplugin in
`modules/desktop/apps/vencord/plugins/`, which confirms Discord's Go Live modal.
Window capture uses upstream Hyprland's frame dispatch and pending-window
framebuffer tracking; the obsolete `screenshare-window-commit.patch` is removed.

## Host Configurations

- **jupiter**: Main desktop — Intel CPU, AMD GPU, CachyOS kernel, btrfs, Plasma + Hyprland, darlings=true, stateVersion 24.05
- **victoria**: Framework AMD laptop — CachyOS kernel zen4, btrfs, Hyprland, darlings=true + evictDarlings=true (FULL ephemeral), stateVersion 25.05. **Designated test host.**
- **pluto**: Laptop — Intel CPU+GPU, DisplayLink dock, ext4, GNOME, no darlings, stateVersion 23.11
- **mercury**: WSL2 — GNOME (WSLg), minimal, YubiKey USB passthrough, no hardware-configuration.nix, stateVersion 24.05

Each host has:
- `default.nix` — hardware-specific config ONLY (kernel, hostname, GPU, stateVersion). No module toggles.
- `hardware-configuration.nix` — generated, not hand-edited (absent on mercury/WSL)
- `modules.nix` — imports `../../modules` and sets ALL `config.tiebe.*` toggles in one flat attrset

**Import chain**: flake.nix → hosts/\<host\>/default.nix → modules.nix → ../../modules → all categories. ALL modules are always imported; features are opt-in via `tiebe.*` options.

See `hosts/AGENTS.md` for detailed per-host matrix.

---

## CI/CD

- **Platform**: Forgejo (`.forgejo/workflows/update.yml`)
- **Schedule**: Weekly flake.lock updates
- **Auto-merge**: Enabled for lock file updates

---

## Common Patterns

### Home Manager Integration
```nix
home-manager.users.tiebe = {
  # user config
};
```

### Systemd Services
```nix
systemd.services.<name> = {
  after = ["persist.mount"];  # If using darlings
  serviceConfig = {
    # config
  };
};
```

### Tmpfiles Rules (Persistence)
```nix
systemd.tmpfiles.rules = [
  "L+ /var/lib/<path> - - - - /persist/var/lib/<path>"
];
```

### Home Manager Persistence with mkOutOfStoreSymlink

When using `home.file` or `xdg.dataFile` with `mkOutOfStoreSymlink` to persist directories to `/persist`, **you MUST also create the target directories in `/persist`** before the symlinks are set up.

**Problem**: `mkOutOfStoreSymlink` only creates the symlink, not the target directory. If the target doesn't exist, the symlink will be broken.

**Solution**: Use `home.activation` to create directories before the `writeBoundary`:

```nix
# In darlings.nix
{ config, lib, pkgs, ... }: let
  inherit (lib) mkIf;
  cfg = config.tiebe.<category>.<name>;
  darlings = config.tiebe.system.boot.darlings;
  evictCfg = config.tiebe.system.boot.evictDarlings;
in {
  config = mkIf (darlings.enable && cfg.enable) {
    home-manager.users.tiebe = { config, ... }: {
      home.file."<path>".source =
        config.lib.file.mkOutOfStoreSymlink "/persist/<target-path>";

      # CRITICAL: Create /persist directories BEFORE symlinks are created
      home.activation.create<Name>PersistDirs = lib.hm.dag.entryBefore ["writeBoundary"] ''
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p $VERBOSE_ARG \
          "/persist/<target-path>"
      '';
    };
  };
}
```

**Key points**:
- Use `lib.hm.dag.entryBefore ["writeBoundary"]` to ensure directories exist before home-manager creates symlinks
- Import `pkgs` in the module arguments to access `coreutils`
- Create ALL target directories that are symlinked via `mkOutOfStoreSymlink`
- Handle both evict-darlings and standard paths with conditional logic

**See examples**: `modules/desktop/apps/opencode/darlings.nix`, `modules/desktop/apps/steam/darlings.nix`

### Package Overrides
Use package overrides only when an application needs runtime environment changes
that cannot be expressed through its NixOS or home-manager module options. For
applications that require a runtime `HOME` override, keep profile/data
persistence aligned with the overridden `HOME` path in the module-specific
`darlings.nix` file.

---

## Testing Changes

**Use `victoria` host for testing** - Victoria has `opencode.enable = true` and `steam.enable = true` with both `darlings` and `evictDarlings` enabled, making it a comprehensive test case for persistence modules.

1. Format: `nix fmt`
2. Check evaluation: `nix flake check`
3. Dry-run build (use victoria for testing):
   ```bash
   nix build .#nixosConfigurations.victoria.config.system.build.toplevel --dry-run
   ```
4. Test on target host: `sudo nixos-rebuild switch --flake .#<host>`

---

## Things to Avoid

- Adding new flake inputs without explicit permission
- Modifying `flake.lock` manually (use `nix flake update`)
- Using `with lib;` at module top level
- Leaving broken configurations — always validate with `nix flake check`
- Editing files in `secrets/` or `.forgejo/workflows/` without being asked
- Creating overly complex module structures — keep it flat and simple

---

## External Resources

- Flake inputs use `nixpkgs/nixos-unstable`
- Codex Desktop is supplied by `inputs.codex-desktop-linux`; its CLI uses `pkgs.codex` from the pinned Nixpkgs input
- DankMaterialShell comes from `inputs.dank-material-shell` (its NixOS module is imported by `modules/desktop/hyprland/programs/dank-material-shell`) and builds `dms-shell` from source
- Home Manager follows nixpkgs
- Secret management: https://github.com/yaxitech/ragenix

## Student Mail and GPG

The email module declares `Student` (`t.l.d.groosman@student.tue.nl`) with
Microsoft 365 IMAP/SMTP and OAuth2 on both connections. Authentication and MFA
are completed interactively in Thunderbird; there is no student password secret.
The account selects GPG key `11DED56CA74DA0CF` (fingerprint
`5D5CD7E2EDC3986D6FB9228A11DED56CA74DA0CF`).

`secrets/gpg/student-public.age` and `student-private.age` use the existing
secret recipients. The age module exposes them as `gpgStudentPublic` and
`gpgStudentPrivate`, and `gpg-import-keys` imports both alongside the personal
keypair at login. Never display plaintext key exports; stream exports directly
into age encryption. Thunderbird's separate OpenPGP Key Manager still needs
the student public key imported and accepted once, using the decrypted
`gpgStudentPublic` secret after activation; never import the private key there.
