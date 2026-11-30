{
  pkgs,
  username,
  homeDirectory ? "/home/${username}",
  gitName ? username,
  gitEmail ? "",
  ...
}:

{
  home.username = username;
  home.homeDirectory = homeDirectory;
  home.stateVersion = "25.11";

  home.packages = with pkgs; [
    neovim
    firefox
    # Keep Chromium on XWayland so it consistently uses the Fcitx GTK module.
    (vivaldi.override { commandLineArgs = "--ozone-platform=x11"; })
    wofi
    waybar
    (pkgs.writeShellApplication {
      name = "bluetooth-menu";
      runtimeInputs = with pkgs; [
        bluez
        coreutils
        hyprland
        jq
        (python3.withPackages (ps: [ ps.pygobject3 ]))
        util-linux
      ];
      text = ''
        export BLUETOOTH_MENU_STYLE=${../dotfiles/waybar/bluetooth-menu.css}
        export BLUETOOTH_MENU_UI=${../dotfiles/waybar/bluetooth-popup.py}
        export GI_TYPELIB_PATH=${pkgs.lib.makeSearchPathOutput "out" "lib/girepository-1.0" (
          with pkgs; [
            gtk3
            gtk-layer-shell
            pango
            gdk-pixbuf
            atk
            harfbuzz
            glib
            gobject-introspection
          ]
        )}
      '' + builtins.readFile ../dotfiles/waybar/bluetooth-menu.sh;
    })
    eza
    fzf
    starship
    wl-clipboard
    nodejs
    uv
    ffmpeg
    libheif.bin
    kdePackages.dolphin
    kdePackages.gwenview
    kdePackages.okular
    whois
  ];

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "application/pdf" = [ "okularApplication_pdf.desktop" ];
      "image/jpeg" = [ "org.kde.gwenview.desktop" ];
      "image/png" = [ "org.kde.gwenview.desktop" ];
      "image/gif" = [ "org.kde.gwenview.desktop" ];
      "image/webp" = [ "org.kde.gwenview.desktop" ];
      "image/tiff" = [ "org.kde.gwenview.desktop" ];
      "image/bmp" = [ "org.kde.gwenview.desktop" ];
    };
  };

  home.file."Pictures/wallpapers/wallpaper.png".source = ../assets/wallpaper.png;

  xdg.configFile."hypr".source = pkgs.runCommand "hypr-config" { } ''
    mkdir -p "$out"
    ln -s ${../dotfiles/hypr/hyprland.conf} "$out/hyprland.conf"
    cat > "$out/hyprpaper.conf" <<EOF
    wallpaper {
      monitor =
      path = ${homeDirectory}/Pictures/wallpapers/wallpaper.png
      fit_mode = cover
    }
    EOF
  '';
  xdg.configFile."waybar".source = ../dotfiles/waybar;
  xdg.configFile."wofi".source = ../dotfiles/wofi;
  xdg.configFile."nvim".source = ../dotfiles/nvim;
  xdg.configFile."fcitx5".source = ../dotfiles/fcitx5;

  programs.starship.enable = true;

  programs.zsh = {
    enable = true;
    enableCompletion = true;

    initContent = ''
      export PATH="$HOME/.npm-global/bin:$PATH"
    '';

    shellAliases = {
      ls = "eza --icons";
      ll = "eza -al --icons";
      tree = "eza --tree --icons";
      copy = "wl-copy";
      vim = "nvim";
      rebuild = "sudo nixos-rebuild switch --flake ~/nix-config#$(hostname)";
    };
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.git = {
    enable = true;
    settings = {
      user = {
        name = gitName;
        email = gitEmail;
      };

      alias = {
        co = "checkout";
        br = "branch";
        ci = "commit";
        st = "status";
        lg = "log --oneline --graph --decorate --all";
        amend = "commit --amend --no-edit";
      };

      init.defaultBranch = "main";
      core.editor = "nvim";
      color.ui = "auto";
    };
  };
}
