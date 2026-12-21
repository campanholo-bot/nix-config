{ pkgs, ... }:
{
  imports = [ ../../shared/home.nix ];

  # Session
  xdg.configFile."niri/config.kdl".source = ./niri/config.kdl;
  xdg.configFile."waybar/config.jsonc".source = ./waybar/config.jsonc;
  xdg.configFile."waybar/style.css".source = ./waybar/style.css;
  xdg.configFile."mako/config".source = ./mako/config;
  xdg.configFile."swaylock/config".source = ./swaylock/config;
  xdg.configFile."fuzzel/fuzzel.ini".source = ./fuzzel/fuzzel.ini;

  # Programs
  xdg.configFile."ghostty/config.ghostty".source = ./ghostty/config.ghostty;
  xdg.configFile."fish/config.fish".source = ./fish/config.fish;
  xdg.configFile."sioyek/prefs_user.config".source = ./sioyek/prefs_user.config;
  xdg.configFile."mimeapps.list".source = ./mimeapps.list;

  # Emacs
  programs.emacs = {
    enable = true;
    package = pkgs.emacs-pgtk;
    extraPackages = epkgs: [
      epkgs.evil
      epkgs.evil-collection
      epkgs.envrc
      epkgs.lsp-mode
      epkgs.tuareg
      (epkgs.callPackage ./lean4-mode.nix { })
      epkgs.markdown-mode
      epkgs.magit
      epkgs.vterm
    ];
  };
  xdg.configFile."emacs/init.el".source = ./emacs/init.el;

  # Neovim
  programs.neovim = {
    enable = true;
    viAlias = true;
    vimAlias = true;
    plugins = [ pkgs.vimPlugins.modus-themes-nvim ];
    # The module writes init.lua itself, with lines of its own, so the file is read into it.
    initLua = builtins.readFile ./nvim/init.lua;
  };
  # EDITOR and VISUAL sit in the login shell's file, whose environment niri's session imports.
  home.file.".bash_profile".source = ./bash/.bash_profile;

  # Fonts and theme
  xdg.configFile."fontconfig/fonts.conf".source = ./fontconfig/fonts.conf;
  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
  xdg.configFile."environment.d/qt.conf".source = ./environment.d/qt.conf;

  home.stateVersion = "26.11";
}
