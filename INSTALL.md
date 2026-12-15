# Install or recover NixOS

- **Keep the disk**: [recover an existing system](#recovery). Start here if unsure.
- **Erase the disk**: [fresh installation](#fresh-installation), including Windows on MONSTRAO.
- **Already running**: [replace secrets](#owner-only-files), [repair TPM unlock](#tpm-unlock),
  [restore access](#accounts-and-devices) or [diagnose an update](README.md#diagnose-an-update).

Have the official x86_64 NixOS installer on USB, wired Internet, a keyboard and
screen at the machine, and independent access to the owner's accounts and
Proton Pass. Check the fallback LUKS passphrase for this host, isolino's
password, the machine account login and, for encrypted Windows, the BitLocker
recovery key **before** changing firmware. Neither host needs the other to boot.

The owner runs these commands. Use private Bash terminals, without recording,
tracing or agents. Run one step at a time. Stop on any error or unexpected
disk, key, mount or revision.

## Recovery

1. If only TPM unlock failed, enter the fallback passphrase locally and
   [re-enrol](#tpm-unlock). The laptop may be waiting with its lid closed.
2. After a bad update, hold Space as Linux Boot Manager starts. Choose an older
   NixOS generation (up to four retained). This doesn't revert `main` or data.
   If it boots, [land a fix or revert](README.md#land-a-change) before the
   next upgrade, run `sudo systemctl start nixos-upgrade` and verify on reboot.
3. If locked out or unable to boot, [start the installer](#installer-shell).
   Temporarily disable Secure Boot if needed; **retain the enrolled keys**.
   Leave Windows, the partition table and all filesystems intact. For a missing
   firmware entry alone, [repair the entry](#boot-entry) after checking the disk.

### Reopen and mount

Use a clean installer shell after the [disk checks](#installer-shell). Expect
one 1 GiB FAT32 ESP on partition 1 and LUKS2 on the last partition. Check the
links below against `lsblk` before opening anything. No formatting.

**MONSTRAO**: between ESP and Linux expect the Microsoft reserved, Windows
and recovery partitions in that order. These links must resolve to p1 and p5
on the verified disk:

```bash
readlink -e /dev/disk/by-partlabel/{ESP,nixos}
```

Open p5 with the fallback passphrase:

```bash
cryptsetup open /dev/disk/by-partlabel/nixos crypted
```

Continue with [MONSTRAO mounts](#monstrao-mounts).

**MONSTRINHO**: only p1 and p2, respectively:

```bash
readlink -e /dev/disk/by-partlabel/{disk-main-ESP,disk-main-luks}
```

Run disko's **mount** output and enter the fallback passphrase once.
If `main` cannot evaluate, use `git log` to find a working commit on `main`
with this same disk layout. Set `source=github:campanholo-bot/nix-config/GOOD_SHA`
with its full ID for the mount only:

```bash
nix run "$source#nixosConfigurations.MONSTRINHO.config.system.build.mount"
```

[Check the mounts](#check-mounts).

### Repair under /mnt

- **Forgotten password or missing file**: [replace only that file](#owner-only-files)
  and [finish](#finish). The password is read on activation.
- **Missing Linux loader or damaged generation**: [install from main](#install-from-main)
  on these mounts, preserving the existing secrets.
- **Broken config**: land the repair below before reinstalling.

### Land a fix from the installer

In the root shell in `/tmp/nix-config`, confirm the mounts. Use the registered
push key under `/mnt` or [replace it](#owner-only-files). Edit with `nano` or revert
with `git revert --no-commit BAD_COMMIT`. Review all changes and stage only
the intended files (`git add` each new file too). Set a commit identity for
this clone, then format, review, build and commit:

```bash
git config user.name 'Enzo L. Campanholo'
git config user.email '199099542+enzo-campanholo@users.noreply.github.com'
nix fmt
git diff
git diff --cached
df -h /mnt
```

Stage any formatting changes too. Check `git diff` is empty and review
`git diff --cached` again. Check that `/mnt` has room for both systems and
build files (allow tens of GiB). Use the mounted disk for the store and
temporary files: the installer's RAM won't hold both builds.

```bash
TMPDIR=/mnt nix flake check --store /mnt \
  --option extra-substituters https://cache.numtide.com \
  --option extra-trusted-public-keys 'niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g='
git commit -m 'Restore boot'  # describe the actual fix
git status --short
git log -1 --format='%H %s'
```

Require clean status and the exact reviewed commit. A trial on a machine that
cannot boot isn't possible. The owner alone pushes, replacing `SHA` below with
that full ID. Before accepting the first SSH prompt, compare its fingerprint
with “GitHub's SSH key fingerprints” in GitHub Docs. Stop on a mismatch or
a rejected push.

```bash
GIT_SSH_COMMAND='ssh -i /mnt/etc/secrets/nix-config-push-key -o IdentitiesOnly=yes' \
  git push git@github.com:campanholo-bot/nix-config.git SHA:refs/heads/main
```

[Install from main](#install-from-main) only after verifying the new ID.

## Fresh installation

**Everything on this disk will be lost.** Confirm independent backups first.
Use a different fallback passphrase for each host, distinct from the login
password. Check keyboard layout before typing secrets. In UEFI enable TPM 2.0,
turn Secure Boot off and enter Setup Mode for automatic key enrolment:

- **MONSTRAO (ASUS)**: erase only the Platform Key (PK), not “Clear All Secure
  Boot Keys”. There is no separate Setup Mode switch. Start with Windows below.
- **MONSTRINHO (Dell)**: use firmware key management to enter Setup Mode
  (PK absent). The exact Dell control is unconfirmed. Stop if unsure.
  [Start the NixOS installer](#installer-shell), then [wipe with disko](#monstrinho-only).

### MONSTRAO Windows first

Boot the Windows 11 installer in UEFI mode. Shift+F10, `diskpart`, `list disk`,
`select disk N` (substitute its number), `detail disk`, `list partition`.
Match the **only internal disk**, Kingston SKC3000D2048G, 2 TB, and every
existing partition to the machine you're erasing. Disconnect other storage.
Only after confirming the selection:

```text
clean
convert gpt
create partition efi size=1024
format quick fs=fat32
create partition msr size=16
exit
```

In Setup allocate about 1.2 TiB of free space to Windows; leave the rest
unallocated. Install without encryption. In Windows, check Disk Management:
one 1 GiB ESP, Windows followed immediately by recovery, then about 630 GiB
free. Check the MSR too with DiskPart. Stop on any difference. In an
administrator Command Prompt:

```text
manage-bde -status C:
reg add "HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1 /f
```

Expect fully decrypted and a successful UTC clock change. If Windows started
encrypting automatically, save the recovery key and turn off device encryption
or BitLocker; wait for decryption. Shut down fully. [Start the NixOS installer](#installer-shell),
then [create Linux space](#monstrao-only).

## Installer shell

Boot the official USB in UEFI mode on the target. Use its console directly.
For MONSTRINHO the usual alternative is SSH: at the laptop run `passwd` for
`nixos`, `ip -brief -4 address` and `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`.
From MONSTRAO or another client on that LAN run `ssh -o HostKeyAlgorithms=ssh-ed25519 -o UserKnownHostsFile="$(mktemp)" nixos@ADDRESS`
with the wired IPv4 address. Match the fingerprint before entering the temporary
password. If SSH fails, use the laptop console for the same steps.

On the installer, `sudo -i`. In this root Bash shell set `host=MONSTRAO` or
`host=MONSTRINHO`, then:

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

Require `UEFI`, `nixos`, the expected commit and just one internal disk,
`/dev/nvme0n1`. `lsblk` also lists the installer's `loop0` and the USB stick;
neither is internal. Require no mounts on `/dev/nvme0n1`, no open `crypted`
and nothing mounted under `/mnt`. Match model, serial, size and partitions to
the intended disk. Stop on ambiguity.

- MONSTRAO: Kingston SKC3000D2048G, 2 TB.
- MONSTRINHO: CL4-3D256-Q11 NVMe SSSTC 256GB (about 238 GiB). Check
  `cat hosts/MONSTRINHO/disk.nix`. Run `readlink -e` on its exact `device`
  path; require `/dev/nvme0n1` and a serial matching `lsblk`.

**Recovery**: return to [reopen and mount](#reopen-and-mount) or [boot entry](#boot-entry).
**Fresh only**: continue with your host below.

### MONSTRAO only

Check `lsblk` above and `sgdisk -p /dev/nvme0n1` together: p1 EFI
(1 GiB FAT32), p2 MSR, p3 Windows, p4 Windows recovery, then free space
and **no p5**. `sgdisk` must print no warning, which shows the disk is GPT.
Add p5 in the free space and rename the ESP without formatting it:

```bash
sgdisk -n 5:0:0 -c 5:nixos -c 1:ESP /dev/nvme0n1
udevadm settle
sgdisk -p /dev/nvme0n1
readlink -e /dev/disk/by-partlabel/{ESP,nixos}
```

Require p1–4 unchanged except the ESP name, p5 after p4 with code `8300`
(Linux filesystem), name `nixos` and about 630 GiB, and links to
`/dev/nvme0n1p1` and `/dev/nvme0n1p5` in order.
Encrypt **only the new p5**, confirm `YES` and enter the fallback passphrase:

```bash
cryptsetup luksFormat --type luks2 /dev/disk/by-partlabel/nixos
cryptsetup open /dev/disk/by-partlabel/nixos crypted
cryptsetup status crypted
```

Require LUKS2 on p5. Only on this new, empty mapping:

```bash
mkfs.btrfs /dev/mapper/crypted
mount /dev/mapper/crypted /mnt
btrfs subvolume create /mnt/root /mnt/home /mnt/home-snapshots
umount /mnt
```

### MONSTRAO mounts

With `crypted` open, for both fresh installation and recovery:

```bash
mount -o subvol=root /dev/mapper/crypted /mnt
mount --mkdir -o subvol=home /dev/mapper/crypted /mnt/home
mount --mkdir -o subvol=home-snapshots /dev/mapper/crypted /mnt/home/.snapshots
mount --mkdir -o umask=077 /dev/disk/by-partlabel/ESP /mnt/boot
```

Go to [check mounts](#check-mounts).

### MONSTRINHO only

**Fresh only.** Recheck `hostname`, `lsblk` and the by-id link above. This
wipes the entire laptop disk:

```bash
nix run "$source#nixosConfigurations.MONSTRINHO.config.system.build.destroyFormatMount"
```

Answer `yes` only if the list contains exactly the checked by-id path.
Enter MONSTRINHO's fallback passphrase twice.

### Check mounts

```bash
findmnt -R -o TARGET,SOURCE,FSTYPE,OPTIONS /mnt | cat
```

Require `/mnt`, `/mnt/home` and `/mnt/home/.snapshots` on `crypted` btrfs
subvolumes `root`, `home` and `home-snapshots` respectively. `/mnt/boot`
must be vfat on p1 with `fmask=0077,dmask=0077`. On MONSTRAO confirm
`ls /mnt/boot/EFI/Microsoft/Boot/bootmgfw.efi` succeeds. Leave Microsoft
files untouched. For recovery return to [repair under /mnt](#repair-under-mnt).
For a fresh install continue below.

### Install from main

**Recovery**, with or without a config fix: on an established system run
`test -s /mnt/var/lib/sbctl/keys/db/db.key && echo 'Signing key present'`.
Stop if it prints nothing or the install reports `Installing unsigned artifacts`.
Only a fresh install or an interrupted first installation before key generation
can run unsigned.

In the installer clone, `git rev-parse HEAD` and `git ls-remote origin main`
must show the same reviewed ID (the pushed fix if recovering). Refresh the
source to that exact commit on GitHub, not a local tree or cached branch:

```bash
source=github:campanholo-bot/nix-config/$(git rev-parse HEAD)
nixos-install --no-root-password --flake "$source#$host" \
  --option extra-substituters https://cache.numtide.com \
  --option extra-trusted-public-keys 'niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g='
```

Expect the right revision, `Successfully installed Lanzaboote.` and
`installation finished!`. When restoring a missing loader, an error reading
the old `systemd-bootx64.efi` is expected only if Lanzaboote then replaces it
with a signed binary. The first install may warn about channels, missing
password hash and unsigned boot files. The install also prints
`copying channel...` and `Not checking switch inhibitors (action = boot)`.
Both are harmless.

- **Fresh**: create all three files below, then [finish](#finish).
- **Recovery**: keep the existing files, set `dir=/mnt/etc/secrets` and
  [finish](#finish). If repairing a failed first install, complete any missing
  provisioning and resume [first boots](#first-boots).

## Owner-only files

Use the installer root shell on the [checked mounts](#check-mounts):

```bash
dir=/mnt/etc/secrets
install -d -m 700 "$dir"
```

On a **running** system use `sudo -i`, `dir=/etc/secrets` and `host=$(hostname)`
instead. Check `stat -c '%U:%G %a %n' "$dir"`: expect `root:root 700`.
Keep secrets out of commands, logs, Git and the Nix store. Run only the
sections you need, all three on a fresh install: [password hash](#password-hash),
[push key](#push-key), [Pushover](#pushover). If replacing a key to land a
repair, follow the return step under Push key. Otherwise [finish](#finish).

### Password hash

Without this file isolino can be locked out of login and sudo; root has no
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

On a running host see [when it takes effect](README.md#when-an-upgrade-takes-effect).

### Push key

Generate a separate key for this host. Only the public half leaves the host:

```bash
key=$dir/nix-config-push-key
ssh-keygen -t ed25519 -N '' -C "push key, $host" -f "$key.new"
cat "$key.new.pub"
```

Don't overwrite a pending key. Away from both hosts sign in to GitHub as
`campanholo-bot`. In Settings → SSH and GPG keys add the printed public key
as an authentication key. Check its fingerprint with `ssh-keygen -lf "$key.new.pub"`.
Then switch keys:

```bash
mv -T "$key.new.pub" "$key.pub"
mv -T "$key.new" "$key"
```

Remove the previous key for **this host** from the account. Revoke lost keys
immediately. Without the key this host cannot land changes or push lock updates.

**Before an emergency push**: confirm the new fingerprint is registered and
`stat -c '%U:%G %a %n' "$key"` shows `root:root 600`. Keep the disk mounted
and [return to the repair](#land-a-fix-from-the-installer).

### Pushover

Enable notifications in Pushover on the iPhone (iOS license after the trial).
Use one application, `nix-config`, created in the Pushover dashboard. Use its
API token and the account's user key on **both** hosts. Missing credentials
prevent alerts, not login or updates. At setup and rotation write both lines
at once, repeating on each host:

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

Repeat an interrupted block. [Test delivery](#test-an-alert) after boot or rotation.

### Finish

```bash
stat -c '%U:%G %a %n' "$dir"/{isolino-password-hash,nix-config-push-key,pushover}
```

Expect `root:root 600` on each file. On a running system `exit` the root shell.
On the installer, `cd /`, `umount -R /mnt`, `cryptsetup close crypted`, then
`poweroff`. Remove the USB. In recovery restore the previous Secure Boot setting
and verify login and the repair. For a new system continue below.

## First boots

1. Boot Linux locally with the fallback passphrase. The first boot is unsigned.
   Log in as isolino. Check `systemctl status generate-sb-keys prepare-sb-auto-enroll`:
   both must succeed. This creates signing keys, signs the loader and prepares
   enrolment, including Microsoft keys.
2. `sudo reboot` into Linux again. Let systemd-boot enrol the keys. Enable
   Secure Boot in firmware (ASUS may need OS Type → Windows UEFI Mode).
   Boot Linux again, [enrol the TPM](#tpm-unlock) and check automatic unlock.
3. **MONSTRAO**: start Windows from the Linux menu. Enable BitLocker on C:
   and save the recovery key in Proton Pass. Check `manage-bde -status C:`
   for protection on. Start Windows again through the same menu. Expect no
   recovery prompt; if asked, use the saved key and check firmware boot order.
4. On Linux check `systemctl --failed` and `systemctl status home-manager-isolino`.
   Investigate failures before relying on the host. [Restore access](#accounts-and-devices).

### Boot entry

If Windows starts first or no boot device appears, use the firmware menu
(F8 on ASUS). To repair boot order, use the [installer root shell](#installer-shell)
with the disk unmounted. Confirm p1 is the 1 GiB ESP and check the loader:

```bash
mount -o ro /dev/nvme0n1p1 /mnt
ls /mnt/EFI/systemd/systemd-bootx64.efi
umount /mnt
efibootmgr -v
```

If the file is missing, unmount p1 and [reinstall](#reopen-and-mount) instead.
Put an existing correct Linux Boot Manager entry first in firmware. If absent:

```bash
efibootmgr --create --disk /dev/nvme0n1 --part 1 --label 'Linux Boot Manager' --loader '\EFI\systemd\systemd-bootx64.efi'
```

Expect `BootOrder:` to start with its number. On MONSTRAO keep Windows Boot
Manager in the order too. Remove the USB at power-off, restore any temporarily
disabled Secure Boot and retry the interrupted boot.

### TPM unlock

After firmware updates or Secure Boot key changes, unlock locally with the
fallback passphrase if prompted. Update laptop firmware only when present.
For initial enrolment and replacement, on the installed host as isolino:

```bash
sudo bootctl status | grep 'Secure Boot'
lsblk -o NAME,SIZE,MODEL,SERIAL,PARTLABEL,FSTYPE,FSVER,MOUNTPOINTS | cat
```

Require `enabled (user)` and the expected disk. Set `part=nixos` on MONSTRAO
or `part=disk-main-luks` on MONSTRINHO. Confirm `readlink -e /dev/disk/by-partlabel/"$part"`
is the backing partition of `crypted` (p5 or p2 respectively). Only then:

```bash
sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/"$part"
```

Enter the fallback passphrase. This replaces TPM slots only. Expect `New TPM2
token enrolled` and **no** warning about an unenforced policy. Reboot: expect
no passphrase prompt, including with the laptop lid closed.

## Accounts and devices

As isolino on the installed host, using the local console if SSH isn't ready:

- Before registering a replacement, remove the retired device in Tailscale's
  admin console to free its name. Run `sudo tailscale up`, open the address,
  sign in and check `tailscale status`. Disable key expiry for MONSTRINHO only.
  Windows is a separate device. When MONSTRINHO is available, compare
  `tailscale file cp --targets` there with `taildropTargets` and land any rename.
- Make [both proxy logins](README.md#subscription-proxy-logins). Start `claude`
  for its own login, `codex login` (`codex login --device-auth` over SSH),
  `agy` for Google and `gh auth login` for the **personal** GitHub account.
  Check `gh auth status` and a short request in each client.
- **MONSTRAO**: set the fan curves again in CoolerControl at
  `http://127.0.0.1:11987`. Check that the fans respond.
- **MONSTRINHO**: check `sudo tailscale serve status` for T3 (HTTPS 41000)
  and Rex (HTTPS 443). Open those addresses on a tailnet device. Pair T3
  with the latest token from `journalctl --user -u t3` in a private terminal.
  If needed, `systemctl --user restart t3` issues a new one but ends terminals.
- [Test an alert](#test-an-alert) on each new host.

### SSH between hosts

Boot and console login need no peer. Finish these changes when the relevant
hosts are available. [Land](README.md#land-a-change) the public keys only;
activate each change on its target with `sudo systemctl start nixos-upgrade`
and reboot if staged.

- After replacing MONSTRAO, as isolino there generate `ssh-keygen -t ed25519
  -N ''` at the default path. Never overwrite a working key. Put the line from
  `cat ~/.ssh/id_ed25519.pub` in `users.users.isolino.openssh.authorizedKeys.keys`
  in `hosts/MONSTRINHO/configuration.nix`, in place of the replaced MONSTRAO's
  key if the list has one. Remove lost keys promptly. Keep console access until
  the new key works.
- After replacing MONSTRINHO, read `cat /etc/ssh/ssh_host_ed25519_key.pub`
  and `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` at its console. Set
  `programs.ssh.knownHosts."monstrinho".publicKey` in `hosts/MONSTRAO/configuration.nix`
  to that public key and include the short and full Tailscale names in the
  entry's `hostNames`. Don't accept a changed key at a prompt.
- On MONSTRAO `ssh -4 -o StrictHostKeyChecking=yes monstrinho true` should
  succeed without a prompt. If not, compare the console fingerprint and check
  both declarations before removing any obsolete personal `known_hosts` entry.

### Test an alert

On the installed host as isolino, fail a disposable job, not an update:

```bash
sudo systemd-run --unit=notification-test --property=OnFailure=update-failure@run-TEST-job.service /run/current-system/sw/bin/false
```

Expect one normal-priority `nix-config` alert on the iPhone naming this host,
the TEST job, São Paulo failure time and `journalctl -u notification-test.service`.
If absent, inspect `sudo journalctl -b -u 'update-failure@*' -u 'update-alert-*'`.
Provider acceptance alone isn't receipt. Clear the test failure with
`sudo systemctl reset-failed notification-test`.
