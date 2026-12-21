{
  config,
  pkgs,
  inputs,
  ...
}:
let
  t3Port = "31000";
  taildropTargets = [
    "monstrao"
    # MONSTRAO's Windows 11, a tailnet device of its own.
    "monstrao-win"
    "iphone"
    "ipad"
  ];
in
{
  imports = [
    ./hardware-configuration.nix
    ./disk.nix
    ../../shared/configuration.nix
  ];

  networking.hostName = "MONSTRINHO";

  home-manager.users.isolino = ./home.nix;

  # Disk and boot
  console.keyMap = "br-abnt2";
  zramSwap.enable = true;

  # Nightly install
  # Reboots when a new kernel or boot image needs it, only while nobody is working.
  system.autoUpgrade = {
    allowReboot = true;
    rebootWindow = {
      lower = "04:00";
      upper = "06:00";
    };
  };
  systemd.services.nixos-upgrade.onFailure = [ "update-failure@install-main.service" ];

  # The machine
  # It runs headless with the lid closed.
  services.logind.settings.Login.HandleLidSwitch = "ignore";
  # Asleep, it is out of reach until someone opens the lid. It cannot hibernate:
  # it has no swap on disk.
  systemd.sleep.settings.Sleep.AllowSuspend = false;
  # The panel and its backlight go dark with the console.
  boot.kernelParams = [ "consoleblank=60" ];
  services.upower = {
    enable = true;
    criticalPowerAction = "PowerOff";
  };
  # No desktop starts it, so it would otherwise never see the battery run down.
  systemd.services.upower.wantedBy = [ "multi-user.target" ];
  services.fwupd.enable = true;
  environment.systemPackages = [
    pkgs.ghostty.terminfo
    # Wakes MONSTRAO from a Rex shell. Unlike etherwake, it needs no root.
    pkgs.wakeonlan
  ];
  # Browsers that tools download (T3's Chrome, Playwright, Puppeteer) are generic
  # Linux binaries.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      glib
      nspr
      nss
      dbus
      at-spi2-core
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxcb
      libxkbcommon
      libgbm
      expat
      alsa-lib
      fontconfig
      freetype
      cairo
      pango
      cups
    ];
  };

  # Accounts
  users.users.isolino = {
    linger = true;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDPBmDyPVoAlr08ZmAzeEZaOCe0oILJD/6FXgjuTPkVv isolino@MONSTRAO"
    ];
  };

  # SSH
  services.openssh = {
    enable = true;
    # IPv4 only: the public address is IPv6, so SSH is left to the LAN and the tailnet.
    listenAddresses = [ { addr = "0.0.0.0"; } ];
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # T3
  systemd.user.services.t3 = {
    description = "T3 Code server";
    wantedBy = [ "default.target" ];
    unitConfig.ConditionUser = "isolino";
    # The default path would hide the user's own tools from T3's agents and terminals.
    enableDefaultPath = false;
    serviceConfig = {
      # The unwrapped CLI: the wrapper adds unused providers to T3's PATH, and Claude
      # Code and Codex a second time.
      ExecStart = "${
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.t3code.unwrapped
      }/bin/t3 serve --host 127.0.0.1 --port ${t3Port}";
      Restart = "on-failure";
      # T3 exits with 130 when stopped, which would leave the unit failed.
      SuccessExitStatus = 130;
    };
  };

  # Memory caps
  systemd.slices.user.sliceConfig = {
    MemoryMax = "6G";
    MemorySwapMax = "2G";
  };
  # The daemon runs the builds that users start.
  systemd.services.nix-daemon.serviceConfig = {
    MemoryHigh = "2.5G";
    MemoryMax = "3G";
  };
  # T3 puts its agents and terminals in app-t3code-agents.slice, which sits inside this
  # slice in isolino's service manager, and slows that slice itself from half of RAM.
  # MemoryHigh here slows Rex and this slice as a whole; MemoryMax caps all of it. 5G
  # leaves about 1G of the cap for all users to T3's server, the proxy and his shells.
  systemd.user.slices.app-t3code.sliceConfig = {
    MemoryHigh = "4.5G";
    MemoryMax = "5G";
    MemorySwapMax = "1.5G";
    ManagedOOMMemoryPressure = "kill";
    # At 40% an agent running a flake check was killed while it was still making progress.
    ManagedOOMMemoryPressureLimit = "80%";
  };

  # Network
  # Published addresses outlive a Tailscale restart, so each start clears them first:
  # what someone published by hand goes.
  systemd.services.tailnet-publish = {
    description = "Publish T3 and Rex on the tailnet";
    wantedBy = [ "tailscaled.service" ];
    bindsTo = [ "tailscaled.service" ];
    after = [ "tailscaled.service" ];
    path = [ config.services.tailscale.package ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # Publishing needs the host logged in and connected, which can take longer than
      # the wait.
      Restart = "on-failure";
    };
    # Rex's socket is set in home.nix.
    script = ''
      tailscale wait --timeout=1m
      tailscale serve reset
      tailscale serve --bg --https=41000 http://127.0.0.1:${t3Port}
      tailscale serve --bg --https=443 unix:/run/user/${toString config.users.users.isolino.uid}/rex/serve.sock
    '';
  };
  # Only root and Tailscale's operator may send files, and nobody is the operator:
  # isolino's agents drop a file in the folder named after its target device, and
  # root sends it. Only root writes the folders' parent, so none can be swapped.
  systemd.tmpfiles.rules = [
    "d /var/spool/taildrop 0755 root root -"
  ]
  ++ map (target: "d /var/spool/taildrop/${target} 0755 isolino users -") taildropTargets;
  systemd.services.taildrop-outbox = {
    description = "Send the files in the Taildrop outbox";
    wantedBy = [ "multi-user.target" ];
    path = [ config.services.tailscale.package ];
    serviceConfig = {
      ExecStart = "${pkgs.python3.interpreter} -u ${./taildrop-outbox.py} /var/spool/taildrop ${toString config.users.users.isolino.uid} ${builtins.concatStringsSep " " taildropTargets}";
      Restart = "on-failure";
      # During a switch the folders may not exist yet; spaced restarts outlast that
      # without reaching the start limit.
      RestartSec = 10;
    };
  };

  # Package updates
  # Each run clones main afresh, so a run that failed leaves nothing behind.
  systemd.services.flake-update = {
    description = "Update flake.lock on main";
    startAt = "04:00";
    onFailure = [ "update-failure@update-flake.lock-on-main.service" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ] ++ config.systemd.services.flake-update.onFailure;
    path = [
      pkgs.git
      config.nix.package
      config.programs.ssh.package
    ];
    # The machine account's key, the only one that may update main.
    environment.GIT_SSH_COMMAND = "ssh -i /etc/secrets/nix-config-push-key -o IdentitiesOnly=yes";
    serviceConfig = {
      Type = "oneshot";
      RuntimeDirectory = "flake-update";
      WorkingDirectory = "/run/flake-update";
    };
    # The check builds nothing, so a nixfmt whose style moved cannot hold the update
    # back. MONSTRINHO's toplevel is what its 04:40 install builds anyway.
    script = ''
      git clone --quiet --branch main git@github.com:campanholo-bot/nix-config.git .
      git config user.name MONSTRINHO
      git config user.email root@MONSTRINHO
      nix flake update --commit-lock-file
      if ! git diff --quiet origin/main; then
        nix flake check --no-build
        nix build --no-link .#nixosConfigurations.MONSTRINHO.config.system.build.toplevel
        git push origin main
      fi
    '';
  };

  system.stateVersion = "26.11";
}
