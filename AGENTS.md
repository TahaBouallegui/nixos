# AGENTS.md — guidance for AI agents working on this repo

Personal NixOS monorepo (atb). Flake-parts + `vic/import-tree`. Three hosts:
`amal` (ThinkPad T480 laptop — the machine you are usually running ON),
`myMachine` (hostname `nixos`), `robotechServer` (hostname `lingangu`).

## Layout & philosophy (follow it, don't fight it)

- `outputs` = `flake-parts mkFlake (import-tree ./modules)` — **every `*.nix`
  file under `modules/` is auto-imported as a flake-parts module** (paths
  containing `/_` are skipped). Nothing is registered manually.
- Every module file exports one option: `flake.nixosModules.<name> = { config, pkgs, ... }: { ... }`.
- Layering:
  - `modules/base/` — shared plumbing (`pkgs-stable`, `secrets`, `nix`
    — the last is nix settings/gc/allowUnfree every host wants; it deliberately
    excludes `max-jobs`/`cores`, which track each machine's real core count).
  - `modules/features/` — host-agnostic, drop-in capabilities (tailscale, nvidia,
    searxng, ...). A feature that carries data files/dirs gets a directory named
    after it — `<name>/<name>.nix` with the data beside it (`librewolf/`,
    `sddm/`, `minecraft/`, `neovim/`); `.nix`-only features sit flat. Keep the
    file name equal to the `nixosModules.<name>` it exports.
  - `modules/hosts/<Name>/` — `default.nix` defines `flake.nixosConfigurations.<host>`,
    `configuration.nix` defines the config module and composes features via
    `imports = [ self.nixosModules.<feature> ]`, `hardware.nix` is the nixos-generate-config output.
- Adding a capability: write `modules/features/<name>.nix` (in a `<name>/`
  directory if it carries data files), import it in the
  host's `configuration.nix`. Never touch another host's config to do it.
- Cross-module data flows through `flake.*` outputs (`self.theme`,
  `self.wrappersModules`, `self.mkWhichKeyExe`, `self.packages`, ...).
- Code style: **alejandra** — `nix run nixpkgs#alejandra -- <files>`. It
  keeps compact braces (`{pkgs, ...}: {`), so reaching for nixfmt is a visible
  fight with the formatter: it rewrites the brace spacing of every argument in
  every file it touches (hit this — 13 files came out with `{ inputs, ... }`
  churn). Format the files you touch; don't sweep the rest — the `hardware.nix`
  files from nixos-generate-config, `flake.nix` and some older features are
  still unformatted, and formatting those belongs in its own commit, not in a
  feature one.
- No AI-slop: no comment noise, no dead code, no unrelated refactors.
- **Host-specific values don't belong hardcoded in `modules/features/`** — a
  feature module importable by multiple hosts (e.g. `neovim/neovim.nix`
  for `nixd`'s flake-aware option) reads a per-host env var instead
  (`$NIXD_HOST`, `$NH_FLAKE` — set in each host's `environment.sessionVariables`)
  rather than hardcoding a path or hostname that's only true on one machine.
- **Don't let a wrapped/configured package coexist with the bare nixpkgs one.**
  When a feature installs `self.packages.<name>` (a themed/configured wrapper)
  or `pkgs.<name>-with-db`-style variant, remove the plain `pkgs.<name>` from
  wherever it's also listed. Two providers of the same binary on `PATH` is a
  silent shadowing bug, not a redundancy — hit this twice (`yazi` vs
  `self.packages.yazi`, `comma` vs `comma-with-db`).

## ⚠️ The gotcha that will bite you

Nix (2.34, `git+file://` flake source) **only sees files that are in the git
index**. This isn't limited to `*.nix` modules — it applies to *any* file
pulled in through a path literal in a tracked `.nix` file, including whole
directories copied wholesale (e.g. `neovim/`'s
`settings.config_directory = ./.`). A brand-new untracked file silently isn't
there: for a `.nix` module the symptom is a misleading `attribute '<module>'
missing` on `self.nixosModules`; for something like a new
`lua/plugins/*.lua` file the symptom is much sneakier — the build succeeds,
the file is just absent from the result, and whatever it configured silently
never loads. Fix before evaluating *or building* anything new:

```sh
git add -N <the-new-files>   # intent-to-add, no staging of contents
```

Never `git commit` unless atb explicitly asks.

## Secrets: sops-nix

- `secrets/secrets.yaml` (repo root) holds all secrets, sops-encrypted.
  `.sops.yaml` lists age recipients: atb's personal key (derived from
  `~/.ssh/id_ed25519`, `age1u2wj...`) and amal's **host** key (derived from
  `/etc/ssh/ssh_host_ed25519_key`, `age18gr7...`) — both via `ssh-to-age`, no
  separate age keypairs.
- `modules/base/secrets.nix` (`self.nixosModules.secrets`) wires `sops-nix` and
  `sops.defaultSopsFile`; currently imported by `amal` only. Feature modules
  that need a secret `import` this module — they never touch the sops plumbing
  themselves.
- Secrets land at `/run/secrets/<name>` at activation (host decrypts via
  `sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ]`). Config files
  that embed a secret are rendered with `sops.templates.<name>.content` using
  `${config.sops.placeholder.<name>}` and can be pointed at arbitrary runtime
  paths via the template's `path` option.
- **Hard rules**: never put plaintext credentials anywhere in this repo or the
  nix store; public material (CA certs) may live in the open. Never eval-time a
  secret into the store.
- Edit secrets: `sops secrets/secrets.yaml`. If sops finds no identity on a
  given machine: `mkdir -p ~/.config/sops/age && nix run nixpkgs#ssh-to-age -- -private-key -i ~/.ssh/id_ed25519 > ~/.config/sops/age/keys.txt`
- New host onboarding: `nix run nixpkgs#ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub`,
  append the result to `.sops.yaml` under `keys:` and that host's
  `creation_rules` group, then `sops updatekeys secrets/secrets.yaml`, then
  import `self.nixosModules.secrets` in that host's `configuration.nix`.
- Only `amal` can currently decrypt `secrets/secrets.yaml` — `myMachine` and
  `robotechServer` are not yet enrolled as recipients. Onboard them (above)
  before wiring any secret-dependent feature into those hosts.

## secretspec

- `modules/features/secretspec.nix` (`self.nixosModules.secretspec`, imported
  by `amal`) just puts the `secretspec` CLI (`pkgs.secretspec`, from
  nixpkgs-unstable) on `PATH`. It's a per-*project* tool, not NixOS plumbing:
  a project commits a `secretspec.toml` declaring which secrets it needs, and
  `secretspec run -- <cmd>` resolves them at runtime from whichever provider
  is configured (keyring, 1Password, `.env`, sops, ...) — nothing to wire up
  here beyond having the binary available.
- It can use `secrets/secrets.yaml` as a provider backend (`sops` provider,
  secretspec ≥0.17) if a project wants to share atb's existing sops secrets
  instead of its own store; not currently configured for any project in this
  repo.

## Git identity

- `modules/features/git.nix` is gone: it wrapped `pkgs.git` with
  `GIT_AUTHOR_*`/`GIT_COMMITTER_*` env vars, which silently overrode every
  repo's own `user.name`/`user.email` (and stamped one identity onto every
  user of the shared shell). The `environment` shell now uses plain
  `pkgs.git`; identity lives in each user's `~/.gitconfig`. If commits fail
  with "Please tell me who you are", set it per user — never re-add identity
  env vars to a wrapper.

## Firewall & tailscale

- `modules/features/tailscale.nix` sets `networking.firewall.trustedInterfaces
  = [ "tailscale0" ]` (tailnet traffic bypasses port filtering entirely) plus
  the nftables wiring. **That trust only exists if a host actually imports
  `self.nixosModules.tailscale`** — inlining a bare
  `services.tailscale.enable = true;` in a host's own `configuration.nix`
  gets you the VPN but *not* the firewall trust, and every self-hosted
  service on that host silently becomes unreachable even over the tailnet.
  `nix eval` won't catch this — it only shows up at runtime. Caught this on
  `robotechServer` after it had been live for a while; always import the
  shared module, never re-inline `services.tailscale.enable`.
- Ports currently in use, check before adding a new network service:
  `8900` searxng, `8901` llama-cpp (was `8900`, collided), `3080` dsh-web
  (loopback-only, `modules/features/ai.nix`), `2283` immich
  (`openFirewall = true`), `8096`/`8920` jellyfin + `1900`/`7359` UDP
  (`openFirewall = false` — tailnet-only, relies on `trustedInterfaces`
  above, not an open port), `445` samba (bound by `hosts
  allow`/`hosts deny`, not interface binding — see the wrapper-modules
  section above for why).
- **Module options can vanish entirely on a nixpkgs bump, not just change
  defaults.** `boot.initrd.verbose` (the plymouth silent-boot knob) was
  removed in nixpkgs 26.11 along with scripted stage 1; defining a removed
  option fails at toplevel eval. When a bump makes a host stop evaluating,
  check nixpkgs release notes for removed options before assuming your
  config was always wrong.
- Default posture for a new self-hosted service: **tailnet-only**
  (`openFirewall = false` or no firewall rule at all, reachable only via
  `trustedInterfaces`) unless atb explicitly says it needs to be reachable
  off the tailnet. Don't default to `openFirewall = true` or a raw
  `allowedTCPPorts` entry.

## Wrapper-modules config (yazi, niri, kitty, neovim)

These go through `inputs.wrapper-modules` (`flake.wrappersModules.<name>` +
`inputs.wrapper-modules.wrappers.<name>.wrap { imports = [ self.wrappersModules.<name> ]; }`,
see `niri.nix`/`yazi.nix`) or `inputs.wrappers` (`.wrapperModules.<name>.apply`,
see `kitty.nix`). Don't guess these schemas from memory or docs prose —
verify against the real package before writing config:

- **yazi has no generic base16-style palette.** A flavor's `flavor.toml` needs
  every section's actual named fields (`mgr.cwd`, `status.perm_read`,
  `which.cand`, ...) — there's no `[theme] base00 = "..."` table you can
  reference elsewhere. Verify field names against a real shipped flavor
  (`pkgs.yaziPlugins.nord`'s `flavor.toml`), not the docs page.
- **A yazi flavor must be a directory** (`<name>.yazi/flavor.toml` once
  linked) — `pkgs.writeTextDir "flavor.toml" ''...''`, not
  `pkgs.writeTextFile`. The latter builds a flat file and yazi fails with
  "Not a directory" trying to read inside it.
- `yazi.toml`'s `plugin.prepend_fetchers` entries need `url` (not `name`) and
  `group`, both required, alongside `id`/`run`.
- **Verify a wrapped package for real**, not just `nix eval`: `nix build
  .#packages.x86_64-linux.<name>`, then actually run the built binary and
  grep its output for the *specific* known failure text (`"Failed to
  parse"`, `"missing field"`, etc.) — don't treat "didn't crash" as success.
  A sandbox has no real TTY, so e.g. yazi/zellij-style TUIs always print an
  `Inappropriate ioctl for device` line even when everything else is fine;
  filter that one out explicitly rather than treating any stderr output as
  failure.
- **Testing a Neovim config change headlessly**: `nvim --headless -c
  "luafile x.lua" -c "qa!"` runs *before* `VimEnter` ever fires (that's by
  vim's own design — `-c` commands run, then `VimEnter`, not the other way
  around) and `UIEnter` never fires at all with no attached UI, so anything
  gated on either (which-key's trigger setup, this config's `lua/plugins/`
  loading via `lz.n`) silently never initializes — `vim.v.vim_did_enter`
  stays `0` for the whole process. To test for real: load/register the
  plugin first (`require("lz.n").trigger_load("<name>")`), *then* fire
  `vim.api.nvim_exec_autocmds("VimEnter", { modeline = false })` — order
  matters, firing the event before the plugin registers its callback is a
  no-op.

## Vivado / FPGA tooling (imperative install, declarative wrapper)

- `modules/features/vivado/` is imperative-by-design: AMD's **web installer**
  (account + EULA, can never be hermetic) downloads only the components
  selected in `install-configs/arty-z7-20.txt` — ≈20GB downloaded, **52GB
  installed** at `~/Xilinx` on amal, vs the 96.89GB offline SFD the old hermetic
  `xilinx-nix-utils` approach demanded (that input is now removed from
  `flake.nix`; old approach lives in git history). Nix provides the FHS wrapper
  (`packages.<system>.vivado`, resolves the install at runtime), the
  **`packages.<system>.vivado-installer`** FHS shell AMD's installer has to run
  inside (no `/bin/bash` on NixOS), and vendored udev rules. `amal` imports it;
  full setup/removal tutorial is `modules/features/vivado/README.md` — follow it
  for removal too (it reclaims everything). Don't import `nixosModules.vivado`
  into a host before the install ran and `udev-rules/*.rules` are vendored —
  the build fails on purpose until then.

## Verify like this (no builds needed)

```sh
cd /home/atb/.config/nixos
nix eval ".#nixosConfigurations.amal.config.networking.hostName"
nix eval ".#nixosConfigurations.amal.config.system.build.toplevel.drvPath"   # full closure eval
nix eval --raw '.#nixosConfigurations.amal.config.sops.templates."<name>".content'  # must show SOPS placeholder, never a password
nix run nixpkgs#sops -- --decrypt secrets/secrets.yaml >/dev/null             # sops roundtrip (needs a local identity, see above)
```

Eval **one** host: the one you are actually working on (usually `amal`, the
machine you're on — swap the name above when it isn't). Do not eval the other
two "to be safe", even when the edit lands in `modules/base/`, `flake.nix`,
flake inputs or a shared `modules/features/` module. Accepted tradeoff: a
shared module you break shows up on that other host's next rebuild instead of
here.
Deploy with `sudo nixos-rebuild switch --flake /home/atb/.config/nixos#<host>`.

## Known pre-existing warts

- The microVM-on-`robotechServer` feature (`modules/features/microvms.nix`,
  guests `vm1`/`vm2`) was removed; its `microvm` flake input has been pruned
  from `flake.nix` too (the `home-manager` input this section used to flag as
  aspirational was already gone — every declared input is referenced by a
  module again). `robotechServer/configuration.nix` keeps a commented-out
  `#self.nixosModules.microvms` import as a breadcrumb. If the feature comes
  back, re-add the input and re-derive the module rather than trusting old
  memory of it — don't assume the previous guest-networking/state layout still
  applies.
