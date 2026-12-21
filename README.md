# nix-config

NixOS configuration for two machines.

- **MONSTRAO**: a desktop with the niri Wayland session, dual-booting Windows 11.
- **MONSTRINHO**: a laptop that runs headless as a home server.

[Install or recover either machine](INSTALL.md) · [Rules for changes](CLAUDE.md)

## Subscription proxy logins

On each machine, the owner makes the proxy's two Claude logins by hand. Each
login expires about a month after it is made. Run this command as isolino, once
per subscription:

    cli-proxy-api -config /etc/cli-proxy-api/config.yaml -claude-login -no-browser

Open the address it prints and sign in to that subscription within five
minutes. A browser on the same machine completes the login by itself. A
browser on another device ends on a `localhost:54545` page that does not load.
Paste that page's address into the command's prompt. The exit status does not
show whether the login worked. Only the last line, "Claude authentication
successful!", shows that it did.

## When an upgrade takes effect

Upgrades and password changes take effect at the next system activation, not
when they are staged.

- **MONSTRAO**: reboot. An upgrade only stages the system for the next boot.
  A landed change is staged by the nightly run at 04:40, or at once by
  `sudo systemctl start nixos-upgrade`. A reboot before that starts the old
  system.
- **MONSTRINHO**: run `sudo systemctl start nixos-upgrade` or wait for the
  nightly run. If the kernel, its modules and the initrd match the booted
  system, the upgrade switches at once. If any of them differ, the upgrade
  checks the time when the build ends. After 04:00 and before 06:00, São Paulo
  time, it schedules a reboot. Outside that window, even a successful run only
  stages the upgrade. Reboot or wait for a later activation.

To change the password, the owner [replaces the password hash](INSTALL.md#owner-only-files)
on each machine.

## Land a change

Follow [CLAUDE.md](CLAUDE.md) in a clone of `main`. Only the owner lands changes.
Run `git fetch origin`. Expect `origin/main` to be an ancestor of `main`.
Review `git log --oneline origin/main..main` and `git diff origin/main..main`.
In Bash, replace `SHA` with the full ID of the reviewed commit, from
`git rev-parse main`:

```bash
sudo env GIT_SSH_COMMAND='ssh -i /etc/secrets/nix-config-push-key -o IdentitiesOnly=yes' \
  git push git@github.com:campanholo-bot/nix-config.git SHA:refs/heads/main
git ls-remote origin main
```

Expect the same ID. If `main` moved, fetch, reconcile and review again. Never
force the push. To undo a change, land a `git revert` the same way.

To change repository settings or [push keys](INSTALL.md#owner-only-files), sign
in as `campanholo-bot` on a device other than the two hosts. Keep the active
`main` ruleset as it is. Its one rule is Restrict updates, and only Repository
admin can bypass it. Only the machine account is admin. The personal account
has write access, not bypass.

## Diagnose an update

Times are São Paulo time. Read the journal on the named machine, from
the time in the alert. Check `systemctl list-timers --all` for missed runs,
because only a failed run sends an alert.

- **04:00, MONSTRINHO**: `sudo journalctl -u flake-update`. The service
  clones `main` and updates `flake.lock`. If the lock file changed, the service
  checks evaluation, builds MONSTRINHO and pushes. If the clone or the push
  fails, check the network, the push key and whether `main` moved. If an
  input, the check or the build fails, reproduce it with `nix flake update` and
  `nix flake check` in a clean clone. Land a fix, or retry with
  `sudo systemctl start flake-update`, which can push. While this job is down,
  packages stop updating on **both** hosts.
- **04:40, either host**: `sudo journalctl -u nixos-upgrade`. Each host builds
  `main` for itself. MONSTRAO only stages it. MONSTRINHO follows the
  [switch or reboot rules above](#when-an-upgrade-takes-effect). Compare
  `readlink -f /run/current-system /nix/var/nix/profiles/system`. For fetch
  errors, check network and cache access. For a build failure, check that host
  with `nix build .#nixosConfigurations.HOST.config.system.build.toplevel` on
  the current `main`, because the lock job did not build MONSTRAO. For boot
  file errors, check `df -h /boot`. For activation errors, check
  `systemctl --failed` and `sudo journalctl -u home-manager-isolino`. Fix or
  revert, then run `sudo systemctl start nixos-upgrade` and check the journal
  and the next boot.

**Lanzaboote** stays on a release tag. If updates fail on both hosts, check it
first. To bump the tag, edit it in `flake.nix`, run
`nix flake update lanzaboote`, review both files and follow the change
procedure for both hosts. Confirm the bump at each host's next boot.

[Replace the shared Pushover credentials](INSTALL.md#owner-only-files) or
[test delivery](INSTALL.md#test-an-alert) on each host. A reboot, or an outage
longer than about an hour, can lose an alert. A lost acknowledgement can send
an alert twice. A successful run sends no alert.
