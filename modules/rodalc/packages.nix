{
  flake.modules.homeManager.rodalc = { pkgs, ... }: {
    home.packages = with pkgs; [
      file
      anki
      cargo
      nodejs_26
      brightnessctl
      grim
      slurp
      pulseaudio
      signal-desktop
      discord
      hyprpaper
      waybar
      gpclient
      nerd-fonts.dejavu-sans-mono
      pavucontrol
      wl-clipboard
      kitty
      typst
      nixfmt
      arduino-cli

      age
      sops

      ripgrep # for nvim telescope

      libreoffice

      networkmanagerapplet
      elan

      opencode

      thunderbird
    ];
    programs.direnv.enable = true;
  };
}
