# nix-config

NixOS configuration for two machines.

- **MONSTRAO**: a desktop with the niri Wayland session, dual-booting Windows 11.
- **MONSTRINHO**: a laptop run headless as a home server.

The rules for changing this repo are in [CLAUDE.md](CLAUDE.md).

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

## Files made by hand in `/etc/secrets`

Each machine needs two files that no commit makes. They live in
`/etc/secrets`, owned by root with mode 0700, outside this repo and the Nix
store.

- `/etc/secrets/isolino-password-hash`: isolino's password hash, mode 600.
  Accounts exist only as declared, so without this file isolino is locked
  out, and root has no password to fall back on. It must exist before the
  machine's first boot.
- `/etc/secrets/nix-config-push-key`: an SSH key of the machine account
  `campanholo-bot`, and the only key that can update `main`. The owner lands
  with it, and MONSTRINHO's daily lock-file update pushes with it. Without it,
  nothing on that machine can update `main`.

During an install, as root, after `nixos-install` and before the first boot:

    install -d -m 700 /mnt/etc/secrets
    mkpasswd -m yescrypt > /mnt/etc/secrets/isolino-password-hash
    chmod 600 /mnt/etc/secrets/isolino-password-hash
    ssh-keygen -t ed25519 -N '' -C 'push key, <MACHINE>' -f /mnt/etc/secrets/nix-config-push-key
    cat /mnt/etc/secrets/nix-config-push-key.pub

As `campanholo-bot`, from a phone or another machine, add the printed public
half as an SSH key of the account.

To change isolino's password, on each machine, as root, write a new hash with
`mkpasswd -m yescrypt` to `/etc/secrets/isolino-password-hash`. The new
password takes effect at the next system activation, not at staging.

- **MONSTRAO**: reboot. Upgrades only stage the system for the next boot.
- **MONSTRINHO**: run `sudo systemctl start nixos-upgrade` or wait for the
  nightly run. If the kernel, its modules and the initrd match the booted
  system, the upgrade switches immediately. If any differ, it checks the time
  after the build. After 04:00 and before 06:00 (São Paulo time), it schedules
  a reboot. Outside that window, even a successful run only stages the upgrade.
  Reboot or wait for a later activation.
