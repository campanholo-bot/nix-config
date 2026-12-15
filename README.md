# nix-config

NixOS configuration for two machines.

- **MONSTRAO**: a desktop with the niri Wayland session, dual-booting Windows 11.
- **MONSTRINHO**: a laptop run headless as a home server.

[Install or recover either machine](INSTALL.md) · [Rules for changes](CLAUDE.md)

## Subscription proxy logins

The proxy's two Claude logins are made by hand, as isolino, on each machine.
Each ends about a month after it is made. Once per subscription:

    cli-proxy-api -config /etc/cli-proxy-api/config.yaml -claude-login -no-browser

Open the address it prints and sign in to that subscription within five
minutes. A browser on the same machine completes the login by itself. A
browser on another device ends on a `localhost:54545` page that does not load:
paste that page's address into the prompt the command shows.
The exit status does not show whether the login worked: only the last line,
"Claude authentication successful!", does.

## When an upgrade takes effect

Upgrades and password changes take effect at the next system activation, not
at staging.

- **MONSTRAO**: reboot. Upgrades only stage the system for the next boot.
- **MONSTRINHO**: run `sudo systemctl start nixos-upgrade` or wait for the
  nightly run. If the kernel, its modules and the initrd match the booted
  system, the upgrade switches immediately. If any differ, it checks the time
  after the build. After 04:00 and before 06:00 (São Paulo time), it schedules
  a reboot. Outside that window, even a successful run only stages the upgrade.
  Reboot or wait for a later activation.

To change the password, the owner [replaces the password hash](INSTALL.md#owner-only-files)
on each machine.

## Land a change

Follow [CLAUDE.md](CLAUDE.md) in a clone of `main`. Only the owner lands.
Run `git fetch origin`. Expect `origin/main` to be an ancestor of `main`.
Review `git log --oneline origin/main..main` and `git diff origin/main..main`.
In Bash, replace `SHA` with the reviewed full ID from `git rev-parse main`:

```bash
sudo env GIT_SSH_COMMAND='ssh -i /etc/secrets/nix-config-push-key -o IdentitiesOnly=yes' \
  git push git@github.com:campanholo-bot/nix-config.git SHA:refs/heads/main
git ls-remote origin main
```

Expect the same ID. If `main` moved, fetch, reconcile and review again;
never force the push. To undo a change, land a `git revert` the same way.

For repository settings and [push keys](INSTALL.md#owner-only-files), sign in as
`campanholo-bot` away from both hosts. Keep the active `main` ruleset:
Restrict updates, bypass for Repository admin only. The machine account
alone is admin. The personal account has write, not bypass.

## Diagnose an update

Times are São Paulo local. Read the journal on the named machine, starting
at the time in the alert. Check `systemctl list-timers --all` for missed
runs: only a failed execution sends an alert.

- **04:00, MONSTRINHO**: `sudo journalctl -u flake-update`. The service
  clones `main`, updates `flake.lock` and, if changed, checks evaluation,
  builds MONSTRINHO and pushes. For clone or push failures check connectivity,
  the push key and whether `main` moved. For an input, check or build
  failure, reproduce with `nix flake update` and `nix flake check` in a
  clean clone. Land a fix or retry with `sudo systemctl start flake-update`
  (can push). While this job is down packages stop moving on **both** hosts.
- **04:40, either host**: `sudo journalctl -u nixos-upgrade`. Each builds
  `main` for itself. MONSTRAO only stages it; MONSTRINHO follows the
  [switch or reboot rules above](#when-an-upgrade-takes-effect). Compare `readlink -f
  /run/current-system /nix/var/nix/profiles/system`. For fetch errors check
  network and cache access. For a build failure check that host with
  `nix build .#nixosConfigurations.HOST.config.system.build.toplevel` on
  current `main`; the lock job didn't build MONSTRAO. For boot files check
  `df -h /boot`; for activation check `systemctl --failed` and
  `sudo journalctl -u home-manager-isolino`. Fix or revert, then run
  `sudo systemctl start nixos-upgrade` and check the journal and next boot.

**Lanzaboote** stays on a release tag. Check it first if updates break on
both hosts. To bump it, edit the tag in `flake.nix`, run `nix flake update
lanzaboote`, review both files and follow the change procedure for both
hosts. Confirm at the next boots.

[Replace the shared Pushover credentials](INSTALL.md#owner-only-files) or
[test delivery](INSTALL.md#test-an-alert) on each host. A reboot or an outage
longer than about an hour can lose an alert; a lost acknowledgement can
duplicate one. Success is silent.
