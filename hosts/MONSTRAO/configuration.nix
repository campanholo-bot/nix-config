{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ../../shared/configuration.nix
  ];

  networking.hostName = "MONSTRAO";

  home-manager.users.isolino = ./home.nix;

  # Nightly install
  # Staged for the next boot, so the NVIDIA driver never changes under a running session.
  system.autoUpgrade.operation = "boot";
  systemd.services.nixos-upgrade.onFailure = [ "update-failure@stage-main-for-next-boot.service" ];

  # Disk and boot
  # The partitions are made by hand beside Windows, and these names are given to them at install.
  boot.initrd.luks.devices.crypted.device = "/dev/disk/by-partlabel/nixos";
  fileSystems."/" = {
    device = "/dev/mapper/crypted";
    fsType = "btrfs";
    options = [ "subvol=root" ];
  };
  fileSystems."/home" = {
    device = "/dev/mapper/crypted";
    fsType = "btrfs";
    options = [ "subvol=home" ];
  };
  fileSystems."/home/.snapshots" = {
    device = "/dev/mapper/crypted";
    fsType = "btrfs";
    options = [ "subvol=home-snapshots" ];
  };
  fileSystems."/boot" = {
    device = "/dev/disk/by-partlabel/ESP";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };
  boot.lanzaboote.settings.reboot-for-bitlocker = true;

  # Hardware
  # NixOS switches the NVIDIA driver on through this list, though no X server runs.
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    # Blackwell cards are supported only by the open kernel module.
    open = true;
    powerManagement.enable = true;
    # On by default; nothing uses NVIDIA's settings app.
    nvidiaSettings = false;
  };
  services.pipewire.enable = true;
  security.rtkit.enable = true;
  programs.coolercontrol.enable = true;
  # Nothing loads the driver for the board's Nuvoton fan controller by itself.
  boot.kernelModules = [ "nct6775" ];

  # Network
  # Received files wait where only root can read them. Root moves them to a
  # directory isolino reads and only root writes, so no planted symlink can
  # redirect root's writes.
  systemd.services.taildrop-inbox = {
    description = "Collect files received by Taildrop";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = "${lib.getExe config.services.tailscale.package} file get --loop --conflict=rename /var/lib/taildrop";
      StateDirectory = "taildrop";
      Restart = "on-failure";
    };
  };

  # Session
  programs.niri.enable = true;
  services.greetd = {
    enable = true;
    useTextGreeter = true;
    settings.default_session.command = "${lib.getExe pkgs.tuigreet} --time --remember --background doom --asterisks --cmd niri-session";
  };
  console.font = "ter-v24b";
  console.packages = [ pkgs.terminus_font ];
  # The NVIDIA driver replaces the firmware framebuffer after the console font
  # is set, and the kernel font returns. systemd sets it again only for a new
  # vtcon device, which the swap does not create.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="graphics", KERNEL=="fb[0-9]*", RUN+="${config.systemd.package}/bin/systemctl --no-block restart systemd-vconsole-setup.service"
    # The Logitech receiver wakes the machine seconds after every suspend; only
    # the keyboard and the power button should wake it.
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="046d", ATTR{idProduct}=="c547", ATTR{power/wakeup}="disabled"
  '';
  systemd.user.services.swaybg = {
    description = "Wallpaper";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    requisite = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${lib.getExe pkgs.swaybg} --mode fill --image ${./monk-by-the-sea.jpg}";
      Restart = "on-failure";
    };
  };
  programs.waybar.enable = true;
  security.soteria.enable = true;
  systemd.user.services.swayidle = {
    description = "Lock before suspend";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    requisite = [ "graphical-session.target" ];
    path = [ pkgs.swaylock ];
    serviceConfig = {
      ExecStart = "${lib.getExe pkgs.swayidle} -w before-sleep 'swaylock -f'";
      Restart = "on-failure";
    };
  };
  # Without it, dead keys do not compose in GTK 4 apps under niri.
  environment.sessionVariables.GTK_IM_MODULE = "simple";

  # Programs
  environment.systemPackages = with pkgs; [
    # niri starts it from the PATH when an X11 app connects.
    xwayland-satellite
    # Its packaged user service starts on the first notification.
    mako
    swaylock
    fuzzel
    ghostty
    inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.helium
    # Under Qt's Wayland platform on the NVIDIA driver, EGL refuses Sioyek's
    # OpenGL context (EGL_BAD_MATCH) and no window appears; X11 draws it.
    (symlinkJoin {
      name = "sioyek";
      paths = [ sioyek ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = "wrapProgram $out/bin/sioyek --set QT_QPA_PLATFORM xcb";
    })
    loupe
    # Its MPRIS script lets playerctl, and so the media keys, reach it.
    (mpv.override { scripts = [ mpvScripts.mpris ]; })
    nautilus
    wl-clipboard
    playerctl
    pavucontrol
    # nixpkgs' comma has no package index; this one carries the prebuilt one.
    inputs.nix-index-database.packages.${pkgs.stdenv.hostPlatform.system}.comma-with-db
  ];
  programs.fish.enable = true;
  # Nautilus's trash and disk mounting.
  services.gvfs.enable = true;
  fonts.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

  system.stateVersion = "26.11";
}
