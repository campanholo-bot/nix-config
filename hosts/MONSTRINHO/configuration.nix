{
  config,
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./disk.nix
    ../../shared/configuration.nix
    (import ./t3.nix "isolino")
    (import ./t3.nix "lavietos")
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
  environment.systemPackages = [ pkgs.ghostty.terminfo ];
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
  users.users.lavietos = {
    isNormalUser = true;
    uid = 1001;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJU9VqlHeLAvukPFLKW8vN4BedMxQBasFvn6JYD4NCZe"
    ];
    linger = true;
  };
  users.users.isolino.linger = true;

  # SSH
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      # Off the public IPv6 address, which leaves SSH to the LAN and the tailnet. This
      # line comes before the `AddressFamily any` that NixOS writes, and sshd takes
      # the first.
      AddressFamily = "inet";
    };
  };

  # Hermes
  systemd.user.services.hermes = {
    description = "Hermes Agent gateway";
    wantedBy = [ "default.target" ];
    unitConfig = {
      ConditionUser = "lavietos";
      ConditionPathExists = "%h/.hermes/config.yaml";
    };
    # The default path would hide his own tools from the agent.
    enableDefaultPath = false;
    serviceConfig = {
      ExecStart = "${
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.hermes-agent
      }/bin/hermes gateway run";
      UMask = "0077";
      Restart = "on-failure";
      # Hermes takes the terminate signal for a crash: it exits with 1, which leaves the
      # unit failed, and records itself as still running. An interrupt is a planned stop.
      KillSignal = "SIGINT";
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
  # slice in each user's own service manager.
  systemd.user.slices.app-t3code.sliceConfig = {
    MemoryHigh = "1792M";
    MemoryMax = "2G";
    MemorySwapMax = "768M";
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
    # Each T3 listens on 3 followed by its user's uid; Rex's socket is set in home.nix.
    script = ''
      tailscale wait --timeout=1m
      tailscale serve reset
      tailscale serve --bg --https=41000 http://127.0.0.1:31000
      tailscale serve --bg --https=41001 http://127.0.0.1:31001
      tailscale serve --bg --https=443 unix:/run/user/1000/rex/serve.sock
    '';
  };
  # The subscription proxy takes no keys of its own, so only isolino (uid 1000) and root
  # may connect to its port, the one in shared/cli-proxy-api/config.yaml.
  networking.nftables.tables.cli-proxy-api = {
    family = "inet";
    content = ''
      chain output {
        type filter hook output priority filter; policy accept;
        tcp dport 8317 meta skuid != { 0, 1000 } reject
      }
    '';
  };

  # Package updates
  # Each run clones main afresh, so a run that failed leaves nothing behind.
  systemd.services.flake-update = {
    description = "Update flake.lock on main";
    startAt = "04:00";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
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
    script = ''
      git clone --quiet --branch main git@github.com:campanholo-bot/nix-config.git .
      git config user.name MONSTRINHO
      git config user.email root@MONSTRINHO
      nix flake update --commit-lock-file
      if ! git diff --quiet origin/main; then
        git push origin main
      fi
    '';
  };

  system.stateVersion = "26.11";
}
