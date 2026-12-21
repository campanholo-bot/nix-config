# Install or recover NixOS

- **Keep the disk**: [recover an existing system](#recovery). Start here if you are unsure.
- **Erase the disk**: [fresh installation](#fresh-installation), including Windows on MONSTRAO.
- **Already running**: [replace secrets](#owner-only-files), [repair TPM unlock](#tpm-unlock),
  [restore access](#accounts-and-devices) or [diagnose an update](README.md#diagnose-an-update).

You need the official x86_64 NixOS installer on a USB stick, wired Internet, a
keyboard and screen at the machine, and access to the owner's accounts and
Proton Pass. That access must not depend on either host. **Before** changing
firmware, check this host's fallback LUKS passphrase, isolino's password, the
machine account's login and, if Windows is encrypted, the BitLocker recovery
key.
Neither host needs the other to boot.

The owner runs these commands. Use private Bash terminals, with no recording,
tracing or agents. Run one step at a time. Stop on any error, and on any disk,
key, mount or revision you did not expect.

## Recovery

1. If only TPM unlock failed, enter the fallback passphrase at the machine and
   [enrol the TPM again](#tpm-unlock). The laptop may be waiting for the
   passphrase with its lid closed.
2. After a bad update, hold Space as Linux Boot Manager starts and choose an
   older NixOS generation. Up to four are kept. This does not revert `main` or
   any data. If it boots, [land a fix or a revert](README.md#land-a-change)
   before the next upgrade, run `sudo systemctl start nixos-upgrade` and check
   the result after a reboot.
3. If you are locked out or the machine cannot boot, [start the installer](#installer-shell).
   If needed, turn Secure Boot off for now, but **keep the enrolled keys**.
   Leave Windows, the partition table and all filesystems as they are. If only
   the firmware entry is missing, check the disk, then [repair the entry](#boot-entry).

### Reopen and mount

Start from a clean installer shell, after the [disk checks](#installer-shell).
Expect one 1 GiB FAT32 ESP on partition 1 and LUKS2 on the last partition.
Before opening anything, check the links below against `lsblk`. Do not format
anything.

**MONSTRAO**: between the ESP and Linux, expect the Microsoft reserved, Windows
and recovery partitions, in that order. These links must point to p1 and p5 on
the checked disk:

```bash
readlink -e /dev/disk/by-partlabel/{ESP,nixos}
```

Open p5 with the fallback passphrase:

```bash
cryptsetup open /dev/disk/by-partlabel/nixos crypted
```

Continue with [MONSTRAO mounts](#monstrao-mounts).

**MONSTRINHO**: expect only p1 and p2. These links must point to p1 and p2
respectively:

```bash
readlink -e /dev/disk/by-partlabel/{disk-main-ESP,disk-main-luks}
```

Run disko's **mount** output and enter the fallback passphrase once. If `main`
does not evaluate, use `git log` to find a commit on `main` that works and has
the same disk layout. For the mount only, set
`source=github:campanholo-bot/nix-config/GOOD_SHA`, with that commit's full ID
in place of `GOOD_SHA`:

```bash
nix run "$source#nixosConfigurations.MONSTRINHO.config.system.build.mount"
```

[Check the mounts](#check-mounts).

### Repair under /mnt

- **Forgotten password or missing file**: [replace only that file](#owner-only-files)
  and [finish](#finish). The system reads the password at activation.
- **Missing Linux loader or damaged generation**: [install from main](#install-from-main)
  on these mounts, and keep the existing secrets.
- **Broken config**: land the fix below before you reinstall.

### Land a fix from the installer

In the root shell, in `/tmp/nix-config`, confirm the mounts. Use the registered
push key under `/mnt`, or [replace it](#owner-only-files). Edit with `nano`, or
revert with `git revert --no-commit BAD_COMMIT`. Review every change and stage
only the files you meant to change. Run `git add` on each new file too. Set a
commit identity for this clone, then format, review, build and commit:

```bash
git config user.name 'Enzo L. Campanholo'
git config user.email '199099542+enzo-campanholo@users.noreply.github.com'
nix fmt
git diff
git diff --cached
df -h /mnt
```

`nix fmt` runs the nixfmt that `flake.lock` pins, so on a normal `main` it
changes only the files you edited. Stage those formatting changes too. If it
also changed files you did not touch, nixfmt's style has moved. Review that
reformat and commit it alone first, naming only those files:
`git commit -m 'Reformat with nixfmt' FILE...`. Your fix stays staged for its
own commit below, and the push carries both commits.

Check that `git diff` is empty and review `git diff --cached` again. Check
that `/mnt` has room for both systems and their build files. Allow tens of GiB.
Use the mounted disk for the store and temporary files, because the installer's
RAM cannot hold both builds.

```bash
TMPDIR=/mnt nix flake check --store /mnt \
  --option extra-substituters https://cache.numtide.com \
  --option extra-trusted-public-keys 'niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g='
git commit -m 'Restore boot'  # describe the actual fix
git status --short
git log -1 --format='%H %s'
```

Require a clean status and the exact commit you reviewed. A machine that cannot
boot cannot run a trial. Only the owner pushes. Replace `SHA` below with that
full ID. Before you accept the first SSH prompt, compare its fingerprint with
"GitHub's SSH key fingerprints" in GitHub Docs. Stop if they differ or if
GitHub rejects the push.

```bash
GIT_SSH_COMMAND='ssh -i /mnt/etc/secrets/nix-config-push-key -o IdentitiesOnly=yes' \
  git push git@github.com:campanholo-bot/nix-config.git SHA:refs/heads/main
```

[Install from main](#install-from-main) only after you check the new ID.

## Fresh installation

**Everything on this disk will be lost.** First confirm that you have backups
that do not depend on either host. Give each host its own fallback passphrase,
different from the login password. Check the keyboard layout before you type
any secret. In the UEFI settings, enable TPM 2.0, turn Secure Boot off and
enter Setup Mode, so that systemd-boot can enrol the keys automatically later:

- **MONSTRAO (ASUS)**: first flash the BIOS and set the list in section 0 of
  the Windows stick's `windows-config\README.md`. The list turns on EXPO for
  the memory and Resizable BAR for the GPU. Then erase only the
  Platform Key (PK). Under Boot, Secure Boot, set OS Type to Other OS and
  Secure Boot Mode to Custom. Custom shows Key Management. Under Key
  Management, PK Management, choose Delete key. Do not use "Clear All Secure
  Boot Keys". There is no separate Setup Mode switch. Save with F10. After the
  restart, open PK Management again and expect 0 keys. On the first try the
  key came back. Start with Windows below.
- **MONSTRINHO (Dell)**: use the firmware's key management to enter Setup Mode,
  where no PK is present. The exact Dell control is not confirmed. Stop if you
  are unsure. [Start the NixOS installer](#installer-shell), then [wipe with disko](#monstrinho-only).

### MONSTRAO Windows first

Disconnect other storage. Boot the Windows install stick in UEFI mode from
the firmware boot menu (F8). Its answer file erases disk 0, which on MONSTRAO
is the Kingston SKC3000D2048G, and installs Windows 11 Pro without
encryption, with the clock in UTC. Setup stops at the product-key page before
it touches the disk. Switch off there to cancel, or press "I don't have a
product key" to go on. Then follow section 1 of the stick's
`windows-config\README.md`: set the password, let the configuration apply,
and check it.

In Windows, check Disk Management for one 1 GiB ESP, Windows followed
immediately by a 2 GiB recovery partition, then about 676 GiB of free space.
Check the MSR with DiskPart too. Stop on any difference. In Terminal (Admin),
run `manage-bde -status C:` and expect C: to be fully decrypted. Shut down
fully. [Start the NixOS installer](#installer-shell), then [create Linux space](#monstrao-only).

## Installer shell

Boot the official USB stick in UEFI mode on the target machine, and use its
console. For MONSTRINHO, SSH is the usual alternative. At the laptop, run
`passwd` to set a temporary password for `nixos`, then run `ip -brief -4 address`
and `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. From MONSTRAO or
another machine on the same LAN, run
`ssh -o HostKeyAlgorithms=ssh-ed25519 -o UserKnownHostsFile="$(mktemp)" nixos@ADDRESS`
with the wired IPv4 address in place of ADDRESS. Match the fingerprint before
you enter the temporary password. If SSH fails, run the same steps at the
laptop console. There, in the root shell below, run `loadkeys br-abnt2`
before you type MONSTRINHO's fallback passphrase, so that you type it in the
layout of the boot prompt.

On the installer, run `sudo -i`. In this root Bash shell, set `host=MONSTRAO` or
`host=MONSTRINHO`, then run:

```bash
test -d /sys/firmware/efi && echo UEFI
hostname
lsblk -o NAME,SIZE,MODEL,SERIAL,PARTTYPENAME,PARTLABEL,FSTYPE,FSVER,MOUNTPOINTS | cat
git clone --branch main https://github.com/campanholo-bot/nix-config.git /tmp/nix-config
cd /tmp/nix-config
git log -1 --format='%H %s'
source=github:campanholo-bot/nix-config/$(git rev-parse HEAD)
export NIX_CONFIG='experimental-features = nix-command flakes'
```

Require `UEFI`, `nixos`, the expected commit and exactly one internal disk,
`/dev/nvme0n1`. `lsblk` also lists the installer's `loop0` and the USB stick.
Neither is internal. Require no mounts on `/dev/nvme0n1`, no open `crypted`
and nothing mounted under `/mnt`. Match the model, serial, size and partitions
to the intended disk. Stop if anything is unclear.

- MONSTRAO: Kingston SKC3000D2048G, 2 TB.
- MONSTRINHO: CL4-3D256-Q11 NVMe SSSTC 256GB, about 238 GiB. Run
  `cat hosts/MONSTRINHO/disk.nix`, then run `readlink -e` on the exact `device`
  path it shows. Require `/dev/nvme0n1` and a serial that matches `lsblk`.

**Recovery**: return to [reopen and mount](#reopen-and-mount) or [boot entry](#boot-entry).
**Fresh installation**: continue with your host below.

### MONSTRAO only

Compare the `lsblk` output above with `sgdisk -p /dev/nvme0n1`. Expect p1 EFI
(1 GiB FAT32), p2 MSR, p3 Windows, p4 Windows recovery, then free space and
**no p5**. `sgdisk` must print no warning, which shows that the disk is GPT.
Add p5 in the free space and rename the ESP without formatting it:

```bash
sgdisk -n 5:0:0 -c 5:nixos -c 1:ESP /dev/nvme0n1
udevadm settle
sgdisk -p /dev/nvme0n1
readlink -e /dev/disk/by-partlabel/{ESP,nixos}
```

Require p1 to p4 unchanged apart from the ESP's name. Require p5 after p4,
with code `8300` (Linux filesystem), name `nixos` and about 676 GiB. Require
the links to point to `/dev/nvme0n1p1` and `/dev/nvme0n1p5`, in that order.
Encrypt **only the new p5**. Confirm with `YES` and enter the fallback
passphrase:

```bash
cryptsetup luksFormat --type luks2 /dev/disk/by-partlabel/nixos
cryptsetup open /dev/disk/by-partlabel/nixos crypted
cryptsetup status crypted
```

Require LUKS2 on p5. Then, only on this new, empty mapping, run:

```bash
mkfs.btrfs /dev/mapper/crypted
mount /dev/mapper/crypted /mnt
btrfs subvolume create /mnt/root /mnt/home /mnt/home-snapshots
umount /mnt
```

### MONSTRAO mounts

With `crypted` open, for both a fresh installation and recovery, run:

```bash
mount -o subvol=root /dev/mapper/crypted /mnt
mount --mkdir -o subvol=home /dev/mapper/crypted /mnt/home
mount --mkdir -o subvol=home-snapshots /dev/mapper/crypted /mnt/home/.snapshots
mount --mkdir -o umask=077 /dev/disk/by-partlabel/ESP /mnt/boot
```

Go to [check mounts](#check-mounts).

### MONSTRINHO only

**Fresh installation only.** Check `hostname`, `lsblk` and the by-id link above
again. This erases the whole laptop disk:

```bash
nix run "$source#nixosConfigurations.MONSTRINHO.config.system.build.destroyFormatMount"
```

Answer `yes` only if the list holds exactly the by-id path you checked. Enter
MONSTRINHO's fallback passphrase twice.

### Check mounts

```bash
findmnt -R -o TARGET,SOURCE,FSTYPE,OPTIONS /mnt | cat
```

Require `/mnt`, `/mnt/home` and `/mnt/home/.snapshots` on the `crypted` btrfs
subvolumes `root`, `home` and `home-snapshots` respectively. `/mnt/boot` must
be vfat on p1 with `fmask=0077,dmask=0077`. On MONSTRAO, confirm that
`ls /mnt/boot/EFI/Microsoft/Boot/bootmgfw.efi` succeeds. Do not touch the
Microsoft files. For recovery, return to [repair under /mnt](#repair-under-mnt).
For a fresh installation, continue below.

### Install from main

**Recovery**, with or without a config fix: on an established system, run
`test -s /mnt/var/lib/sbctl/keys/db/db.key && echo 'Signing key present'`.
Stop if it prints nothing, or if the install reports `Installing unsigned artifacts`.
An install may run unsigned only on a fresh installation, or on a first
installation interrupted before key generation.

In the installer clone, `git rev-parse HEAD` and `git ls-remote origin main`
must print the same reviewed ID. If you pushed a fix to recover, it is the
fix's ID. Set the source again to that exact commit on GitHub, not to a local
tree or a cached branch:

```bash
source=github:campanholo-bot/nix-config/$(git rev-parse HEAD)
nixos-install --no-root-password --no-channel-copy --flake "$source#$host" \
  --option extra-substituters https://cache.numtide.com \
  --option extra-trusted-public-keys 'niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g='
```

Expect the right revision, `Successfully installed Lanzaboote.` and
`installation finished!`. When you restore a missing loader, an error reading
the old `systemd-bootx64.efi` is expected only if Lanzaboote then replaces it
with a signed binary. The first install may warn about channels, a missing
password hash and unsigned boot files. The install also prints
`Not checking switch inhibitors (action = boot)`. It is harmless.

- **Fresh installation**: create all three files below, then [finish](#finish).
- **Recovery**: keep the existing files, set `dir=/mnt/etc/secrets` and
  [finish](#finish). If you are repairing a failed first install, complete any
  missing setup and resume [first boots](#first-boots).

## Owner-only files

Use the installer root shell on the [checked mounts](#check-mounts):

```bash
dir=/mnt/etc/secrets
install -d -m 700 "$dir"
```

On a **running** system, use `sudo -i`, `dir=/etc/secrets` and `host=$(hostname)`
instead. Check `stat -c '%U:%G %a %n' "$dir"` and expect `root:root 700`.
Keep secrets out of commands, logs, Git and the Nix store. Run only the
sections you need. On a fresh installation, run all three:
[password hash](#password-hash), [push key](#push-key), [Pushover](#pushover).
If you are replacing a key to land a repair, follow the return step under Push
key. Otherwise, [finish](#finish).

### Password hash

Without this file, isolino can be locked out of login and sudo. Root has no
password. Enter isolino's password at the prompt:

```bash
(
  set -eu
  tmp=$(mktemp "$dir/.hash.XXXXXX")
  trap 'rm -f -- "$tmp"' EXIT
  mkpasswd -m yescrypt > "$tmp"
  test -s "$tmp"
  mv -T -- "$tmp" "$dir/isolino-password-hash"
)
```

On a running host, see [when it takes effect](README.md#when-an-upgrade-takes-effect).

### Push key

Generate a separate key for this host. Only the public half leaves the host:

```bash
key=$dir/nix-config-push-key
ssh-keygen -t ed25519 -N '' -C "push key, $host" -f "$key.new"
cat "$key.new.pub"
```

The console has no clipboard. To read the public key on a phone, show it as a
QR code with `nix run nixpkgs#qrencode -- -t ansiutf8 < "$key.new.pub"`.
Do not overwrite a pending key. On a device other than the two hosts, sign in
to GitHub as `campanholo-bot`. In Settings, under SSH and GPG keys, add the
printed public key as an authentication key. Check its fingerprint with
`ssh-keygen -lf "$key.new.pub"`. Then switch to the new key:

```bash
mv -T "$key.new.pub" "$key.pub"
mv -T "$key.new" "$key"
```

Remove the previous key of **this host** from the account. Revoke lost keys at
once. Without the key, this host cannot land changes or push lock updates.

**Before an emergency push**: confirm that the new fingerprint is registered and
that `stat -c '%U:%G %a %n' "$key"` shows `root:root 600`. Keep the disk
mounted and [return to the repair](#land-a-fix-from-the-installer).

### Pushover

Enable notifications for Pushover on the iPhone. The iOS app needs a license
after its trial. Use one application, `nix-config`, created in the Pushover
dashboard. Use its API token and the account's user key on **both** hosts.
Missing credentials stop alerts, but not login or updates. When you set up or
rotate the credentials, write both lines at once, and do so on each host:

```bash
(
  set +x
  set -eu
  tmp=$(mktemp "$dir/.pushover.XXXXXX")
  trap 'rm -f -- "$tmp"' EXIT
  IFS= read -rs -p 'nix-config application token: ' token; echo
  IFS= read -rs -p 'Pushover user key: ' user; echo
  test -n "$token" && test -n "$user" || exit 1
  printf '%s\n%s\n' "$token" "$user" > "$tmp"
  mv -T -- "$tmp" "$dir/pushover"
)
```

If the block is interrupted, run it again. [Test delivery](#test-an-alert)
after the host boots, or after a rotation.

### Finish

```bash
stat -c '%U:%G %a %n' "$dir"/{isolino-password-hash,nix-config-push-key,pushover}
```

Expect `root:root 600` on each file. On a running system, `exit` the root
shell. On the installer, run `cd /`, `umount -R /mnt` and
`cryptsetup close crypted`, then `poweroff`. Remove the USB stick. In recovery,
restore the previous Secure Boot setting, then check that you can log in and
that the repair worked. For a new system, continue below.

## First boots

1. Boot Linux at the machine and enter the fallback passphrase. If Windows
   starts instead, or the firmware boot menu lists no Linux Boot Manager,
   [repair the boot entry](#boot-entry). MONSTRAO needed this after its
   install on 2026-12-20. The first boot is unsigned. Log in as isolino. Check
   `systemctl status generate-sb-keys prepare-sb-auto-enroll`. Both units must
   have succeeded. Together they create the signing keys, sign the loader and
   prepare the enrolment of the keys, Microsoft's included.
2. Run `sudo reboot` and boot Linux again. Let systemd-boot enrol the keys.
   It restarts by itself. Boot Linux and log in, with Secure Boot still off,
   and check the enrolled keys:

   ```bash
   sudo nix run nixpkgs#sbctl -- status
   sudo nix run nixpkgs#sbctl -- list-enrolled-keys
   ```

   Require `Setup Mode: ✓ Disabled`. Require `Platform Key`, the owner's key,
   as the only PK, and `Key Exchange Key` and `Database Key` beside
   Microsoft's keys under KEK and DB. Otherwise stop. The firmware did not
   take the owner's keys, and Secure Boot would refuse to start Linux.
   Enable Secure Boot in the firmware. On ASUS, set OS Type to Windows UEFI
   Mode and leave Secure Boot Mode on Custom. Boot Linux again, [enrol the TPM](#tpm-unlock) and check
   that the disk unlocks automatically.
3. **MONSTRAO**: start Windows from the firmware boot menu (F8), not the
   Linux menu, which cannot start Windows until BitLocker is on. Enable
   BitLocker on C: and save the recovery key in Proton Pass. Check that
   `manage-bde -status C:` shows protection on. Now start Windows from the
   Linux menu. Expect no recovery prompt. If Windows asks for the key, enter
   the saved key and check the firmware boot order.
4. On Linux, check `systemctl --failed` and `systemctl status home-manager-isolino`.
   On MONSTRAO, also check two settings from the firmware list:
   `nvidia-smi -q -d MEMORY` shows a BAR1 total of 16384 MiB, and
   `udevadm info -q property /sys/class/dmi/id | grep CONFIGURED_SPEED` shows
   6000 for each memory module.
   Look into any failure before you rely on the host. [Restore access](#accounts-and-devices).

### Boot entry

If Windows starts first or no boot device appears, use the firmware boot menu,
which F8 opens on ASUS. To repair the boot order, use the
[installer root shell](#installer-shell) with the disk unmounted. Confirm that
p1 is the 1 GiB ESP, then check the loader:

```bash
mount -o ro /dev/nvme0n1p1 /mnt
ls /mnt/EFI/systemd/systemd-bootx64.efi
umount /mnt
efibootmgr -v
```

If the file is missing, unmount p1 and [reinstall](#reopen-and-mount) instead.
If a correct Linux Boot Manager entry exists, put it first in the firmware's
boot order. If there is none, create it:

```bash
efibootmgr --create --disk /dev/nvme0n1 --part 1 --label 'Linux Boot Manager' --loader '\EFI\systemd\systemd-bootx64.efi'
```

Expect `BootOrder:` to start with that entry's number. On MONSTRAO, keep
Windows Boot Manager in the boot order too. Remove the USB stick when you power
off, turn Secure Boot back on if you turned it off, and retry the interrupted
boot.

### TPM unlock

After a firmware update or a change of Secure Boot keys, enter the fallback
passphrase at the machine if it asks for it. On MONSTRAO, before an ASUS BIOS
or GPU firmware update, suspend BitLocker in Windows from Terminal (Admin)
with `manage-bde -protectors -disable C: -RebootCount 1`. It resumes after the
next Windows start. Secure Boot key changes do not affect BitLocker. Update
the laptop's firmware only while someone is at the laptop.

If MONSTRAO's firmware refuses to start Linux under Secure Boot after a BIOS
flash or F5, the firmware may have restored ASUS's factory keys. ASUS does not
document whether a flash or F5 does this. Turn Secure Boot off, boot Linux and
run `sudo nix run nixpkgs#sbctl -- list-enrolled-keys`. If the PK is still
`Platform Key`, the owner's keys are in place, and the fault lies elsewhere.
Otherwise, check that `sudo ls /boot/loader/keys/auto` lists `PK.auth`,
`KEK.auth` and `db.auth`, the enrolment files that the first boots left on
the ESP. In the firmware's key management, erase only the PK again, as in
[fresh installation](#fresh-installation). Boot Linux. systemd-boot enrols
the keys from those files and restarts. Check the keys as in
[first boots](#first-boots) step 2, enable Secure Boot, then enrol the TPM
below. This way back follows the systemd-boot and Lanzaboote documentation,
but nobody has tried it on this board yet.

For the first enrolment and for a replacement, run this on the installed host
as isolino:

```bash
sudo bootctl status | grep 'Secure Boot'
lsblk -o NAME,SIZE,MODEL,SERIAL,PARTLABEL,FSTYPE,FSVER,MOUNTPOINTS | cat
```

Require `enabled (user)` and the expected disk. Set `part=nixos` on MONSTRAO
or `part=disk-main-luks` on MONSTRINHO. Confirm that
`readlink -e /dev/disk/by-partlabel/"$part"` is the partition that holds
`crypted`: p5 on MONSTRAO, p2 on MONSTRINHO. Only then run:

```bash
sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/"$part"
```

Enter the fallback passphrase. This replaces only the TPM slots. Expect
`New TPM2 token enrolled` and **no** warning about an unenforced policy.
Reboot. Expect no passphrase prompt, even with the laptop lid closed.

## Accounts and devices

As isolino on the installed host, at the console if SSH is not ready yet:

- Before you register a replacement, remove the retired device in Tailscale's
  admin console, which frees its name. Run `sudo tailscale up`, open the
  address it prints, sign in and check `tailscale status`. Turn off key expiry
  for MONSTRINHO only. Windows is a separate device. When MONSTRINHO is
  available, compare `tailscale file cp --targets` on it with `taildropTargets`,
  and land any rename.
- Make [both proxy logins](README.md#subscription-proxy-logins). Start `claude`
  and make its own login. Run `codex login`, or `codex login --device-auth` over
  SSH. Start `agy` and sign in with Google. Start Helium, then run
  `gh auth login` for the **personal** GitHub account. If `gh` starts Helium
  itself, it waits until you quit Helium. Check `gh auth status`, and try a
  short request in each client.
- **MONSTRAO**: set the fan curves again in CoolerControl at
  `http://127.0.0.1:11987`. Check that the fans respond.
- **MONSTRINHO**: check that `sudo tailscale serve status` lists T3 on HTTPS
  port 41000 and Rex on HTTPS port 443. Open those addresses on a device in
  the tailnet. In a private terminal, read the latest token from
  `journalctl --user -u t3` and pair T3 with it. If needed,
  `systemctl --user restart t3` issues a new token, but it ends T3's terminals.
- [Test an alert](#test-an-alert) on each new host.

### SSH between hosts

Booting and console login do not need the other host. Finish these changes when
the hosts involved are available. [Land](README.md#land-a-change) only the
public keys. Activate each change on its target host with
`sudo systemctl start nixos-upgrade`, and reboot if the upgrade was only
staged.

- After replacing MONSTRAO, log in there as isolino and run
  `ssh-keygen -t ed25519 -N ''`, keeping the default path. Never overwrite a
  working key. Add the line that `cat ~/.ssh/id_ed25519.pub` prints to
  `users.users.isolino.openssh.authorizedKeys.keys` in
  `hosts/MONSTRINHO/configuration.nix`. If the list holds the replaced
  MONSTRAO's key, put the new line in its place. Remove lost keys promptly.
  Keep console access until the new key works.
- After replacing MONSTRINHO, run `cat /etc/ssh/ssh_host_ed25519_key.pub` and
  `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` at its console and read
  the output. In `hosts/MONSTRAO/configuration.nix`, set
  `programs.ssh.knownHosts."monstrinho".publicKey` to that public key, and list
  the short and the full Tailscale names in the entry's `hostNames`. Do not
  accept a changed key at a prompt.
- On MONSTRAO, `ssh -4 -o StrictHostKeyChecking=yes monstrinho true` should
  succeed without a prompt. If it does not, compare the fingerprint from the
  console and check both declarations before you remove any obsolete personal
  `known_hosts` entry.

### Test an alert

On the installed host, as isolino, make a throwaway job fail, not an update:

```bash
sudo systemd-run --unit=notification-test --property=OnFailure=update-failure@run-TEST-job.service /run/current-system/sw/bin/false
```

Expect one normal-priority `nix-config` alert on the iPhone. It names this
host, the TEST job, the São Paulo time of the failure and
`journalctl -u notification-test.service`. If no alert arrives, read
`sudo journalctl -b -u 'update-failure@*' -u 'update-alert-*'`. Pushover
accepting the alert does not prove that the iPhone received it.
Clear the test failure with `sudo systemctl reset-failed notification-test`.
