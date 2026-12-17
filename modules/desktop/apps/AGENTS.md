# Desktop Apps Modules

## OVERVIEW

Application modules live under `tiebe.desktop.apps.<name>`. Each folder contains `default.nix` + `darlings.nix`.

## MODULE CATALOG

| Module | Complexity | Notes |
|--------|-----------|-------|
| bambu-studio | simple | 3D printer slicer (AppImage via overlay) |
| bitwarden | simple | Password manager |
| codex | simple | Codex Desktop (`inputs.codex-desktop-linux` nixosModule), CLI follows the pinned Nixpkgs via `pkgs.codex` |
| discord | medium | Krisp audio patcher, applied to BOTH tiebe + robbin users |
| easyeffects | medium | EasyEffects daemon + Arctis EQ preset + combined mic via pipewire-pulse loopbacks |
| firefox | complex | `overrideAttrs` + `wrapProgram --set HOME` for evict-darlings |
| frameforge | medium | Warframe tools: FrameForge (Tauri source build, ptrace memory scanner) and Profit Taker Analytics (prebuilt Flutter app with declarative `pta://` Discord OAuth handler) |
| heroic | simple | Heroic Games Launcher (`pkgs.heroic`), enabled on Jupiter |
| httptoolkit | simple | HTTP debugging proxy |
| k3b | medium | Optical disc burning — upstream `programs.k3b` (setuid cdrdao/cdrecord wrappers) + `services.udisks2` (Solid's only OpticalDrive backend) + `sg` module + `cdrom` group; `overlays/default.nix` appends `/run/wrappers/bin` to k3b's `qtWrapperArgs` PATH so the setuid tools win |
| kicad | simple | KiCad EDA suite (`pkgs.kicad`) |
| lmstudio | simple | LLM interface |
| legcord | simple | Discord client |
| localsend | simple | Local file sharing |
| media | simple | Media players |
| minecraft | simple | Game |
| music-assistant | simple | Music Assistant Companion (`pkgs.music-assistant-desktop`) — official desktop client for a self-hosted Music Assistant server |
| nuvio | simple | Nuvio Desktop, packaged from the upstream x86_64 AppImage with libmpv and WebKitGTK; also available as `nix run .#nuvio` |
| obsidian | simple | Notes |
| office | simple | LibreOffice |
| omp | simple | Oh My Pi AI coding agent (`inputs.omp` home-manager module), declarative `~/.omp/agent/config.yml` via `programs.omp.settings`, and a global always-apply NixOS rule (`config/rules/nixos.md` → `~/.omp/agent/rules/`) that reaches main sessions and task subagents |
| opencode | complex | Tauri build from source (`inputs.opencode`), custom derivation |
| forgecode | simple | AI coding harness (`inputs.forgecode`), TOML config |
| open-bamboo-networking | medium | Open-source `bambu_networking` plugin replacement for Bambu Studio / Orca Slicer — prebuilt release binaries (autoPatchelf'd), non-interactively drives the upstream `install.sh` via `home.activation` for each enabled slicer, skipped until that slicer's config dir exists |
| opendeck | medium | Elgato Stream Deck software — local `package.nix` unpacking the upstream `.deb` (autoPatchelf + wrapGAppsHook3), ships udev rules via `services.udev.packages` |
| orcaslicer | simple | 3D printer slicer (nixpkgs `orca-slicer`); extends the existing GTK wrapper to unset `WAYLAND_DISPLAY`, set `GDK_BACKEND=x11` and `mesa_glthread=false`, avoiding native Wayland/EGL plate-thumbnail crashes for terminal and desktop launches |
| parsec | simple | Remote desktop |
| picard | simple | MusicBrainz Picard tagger + `chromaprint` for the `fpcalc` AcoustID scanner (not in Picard's own closure) |
| piper | simple | Mouse config (libratbag) |
| protonmail | simple | Email client |
| remanager | simple | reMarkable tablet mod manager (Wails/GTK app via prebuilt tarball in overlay) |
| rofi | complex | **Most complex app** (349L) — cheatsheet PDF generation + desktop entries |
| solidcraft | simple | Upstream `inputs.solidcraft` package (GUI and `solidcraft-cli mcp`), using upstream's pinned Nixpkgs. Persists XDG data (settings and recovery) under `/persist`; OMP's MCP registration is user-managed in `~/.omp/agent/mcp.json` |
| spotify | simple | Music |
| steam | complex | `extraEnv.HOME` override, dual-path darlings with activation scripts, vendored `gamescope-input-holding.patch` (gamescope PR #1897 rebased onto the packaged tag) |
| stremio | simple | Media center streaming client (`stremio-linux-shell`, QML-based) |
| thunderbird | medium | External GnuPG secret key for Personal (`tiebe@tiebe.me`) via `withExternalGnupg` and the email account's `gpg.key`; Thunderbird still requires a one-time public-key import and acceptance in OpenPGP Key Management |
| thunar | simple | File manager |
| vscode | simple | VSCodium |
| vencord | medium | nixcord (`inputs.nixcord`) home-manager module: Vencord-patched Discord + declarative plugin list. Ships the in-repo `plugins/auto-game-go-live` userplugin through `programs.nixcord.userPlugins`, switched on via `extraConfig.plugins` because userplugins are outside nixcord's typed schema. Pairs with `tiebe.desktop.hyprland.sharePicker` |
| zed | simple | Editor |

REA's toolchain is owned solely by
`modules/terminal/utils/reverse-engineering/` through
`tiebe.terminal.utils.reverse-engineering.enable`. The desktop `rea` module and
its duplicate `packages.nix` have been removed; do not reintroduce provider
paths or pinned REA packages here.

## WHERE TO LOOK

| Task | Location | Notes |
|------|----------|-------|
| Add new app module | Create `<name>/default.nix` + `<name>/darlings.nix` | Follow docker module as template |
| Import new module | `modules/desktop/apps/default.nix` | Add to imports list |
| Enable for a host | `hosts/<host>/modules.nix` | `tiebe.desktop.apps.<name>.enable = true` |
| evict-darlings HOME wrapping | See `firefox/default.nix` + `firefox/darlings.nix` | `overrideAttrs` + matching profile symlink |
| Dual-path persistence | See `steam/darlings.nix` | `if evictCfg.enable then ... else ...` |
| mkOutOfStoreSymlink + activation | See `opencode/darlings.nix` | `lib.hm.dag.entryBefore ["writeBoundary"]` |

## CONVENTIONS (specific to apps)

- Options namespace: `tiebe.desktop.apps.<name>`
- Every darlings.nix must handle evict-darlings path branching when persisting user data
- Use `config.lib.file.mkOutOfStoreSymlink` inside home-manager (requires `config` in lambda args)
- Always pre-create `/persist` target dirs via `home.activation` when using `mkOutOfStoreSymlink`

## ANTI-PATTERNS

- Forgetting `darlings.nix` companion file (even if empty, it MUST exist)
- Using `systemd.tmpfiles.rules` for paths under `/users/` — causes permission errors
- Missing activation script for `mkOutOfStoreSymlink` targets — broken symlinks on first boot
