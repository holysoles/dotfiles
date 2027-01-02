{ config, lib, pkgs, rbw, ... }:

{
  environment.packages = with pkgs; [
    bash
    wstunnel
    # pi is managed manually elsewhere to stay on edge
    pi-coding-agent

    # custom
    npm-builds

    # manually install python because of dynamic linking issues
    python314

    (writeShellScriptBin "getprop" ''
      exec env -u LD_PRELOAD -u LD_LIBRARY_PATH /android/system/bin/linker64 /android/system/bin/getprop "$@"
    '')

    # gnu utils
    gawk
    procps
    killall
    curl
    wget
    diffutils
    dig
    findutils
    ncurses
    util-linux
    tzdata
    hostname
    man
    which
    gnugrep
    gnupg
    gnused
    gnutar
    bzip2
    gzip
    xz
    zip
    unzip
  ];

  #user.shell = "bash";
  home-manager = {
    extraSpecialArgs = { inherit rbw; };
    config = { pkgs, rbw, ... }: {
      # keep for future default compat
      home.stateVersion = "25.11";
      home.shellAliases = {
        rebuild = "nix-on-droid switch --flake ~/nix-config";
      };
      home.sessionVariables = {
        SSH_AUTH_SOCK = "/tmp/rbw-10336/ssh-agent-socket";
        UV_PYTHON_DOWNLOADS="never";   
        UV_PYTHON_PREFERENCE="only-system";
      };
      programs.bash = {
        enable = true;
	      initExtra =
          let dnshack = "";
          #let
          #  dnshackSrc = pkgs.fetchFromGitHub {
          #    owner = "ettom";
          #    repo = "dnshack";
          #    rev = "master";
          #    hash = "sha256-KFzzPd1Yjko+aBST0yGC7KR4ENitT6fQqaaJZBAMGcs=";
          #  };
          #  dnshack = pkgs.callPackage dnshackSrc { };
          in ''
            # disable git prompt features for speed
            unset GIT_PS1_SHOWCONFLICTSTATE GIT_PS1_SHOWCOLORHINTS \
            GIT_PS1_SHOWDIRTYSTATE GIT_PS1_SHOWUNTRACKEDFILES GIT_PS1_SHOWUPSTREAM
            export GIT_PS1_OMITSPARSESTATE=1

            # disable kube prompt for speed
            kubeoff

            export TZ="$(getprop persist.sys.timezone)"

            #export DNSHACK_RESOLVER_CMD="${dnshack}/bin/dnshackresolver"
            #export LD_PRELOAD="${dnshack}/lib/libdnshackbridge.so"
	        '';
        logoutExtra =''    
          if command -v rbw >/dev/null 2>&1; then
            rbw stop-agent 2>/dev/null  
          fi
        '';
      };
      programs.rbw = {
        # TODO build in custom repo
        #package = rbw.packages.aarch64-linux.default;
        enable = true;
        settings = {
          email = "pat@pve.dev";
          base_url = "https://vault.pve.dev";
          pinentry = pkgs.pinentry-tty;
        };
      };
    };
  };

  terminal.font = "${pkgs.nerd-fonts.jetbrains-mono}/share/fonts/truetype/NerdFonts/JetBrainsMono/JetBrainsMonoNerdFont-Regular.ttf";
  # Mock Monokai Soda from github.com/Kirlovon/monokai-ghostty
  terminal.colors = {
    background = "#1a1a1a";
    foreground = "#c4c5b5";
    cursor = "#f6f7ec";
    color0 = "#1a1a1a";
    color1 = "#f4005f";
    color2 = "#98e024";
    color3 = "#fa8419";
    color4 = "#9d65ff";
    color5 = "#f4005f";
    color6 = "#58d1eb";
    color7 = "#c4c5b5";
    color8 = "#625e4c";
    color9 = "#f4005f";
    color10 = "#98e024";
    color11 = "#e0d561";
    color12 = "#9d65ff";
    color13 = "#f4005f";
    color14 = "#58d1eb";
    color15 = "#f6f6ef";
  };

  # pin nix version for workaround https://github.com/nix-community/nix-on-droid/issues/553
  nix.package = pkgs.nixVersions.nix_2_34;

  # Simply install just the packages
  # Backup etc files instead of failing to activate generation if a file already exists in /etc
  environment.etcBackupExtension = ".bak";
  environment.etc."resolv.conf".text = lib.mkForce ''
    nameserver 192.168.109.56
    nameserver 1.1.1.1
    nameserver 9.9.9.9
  '';
  environment.motd = lib.mkForce null;
  # Read the changelog before changing this value. Usually best to just keep (prefers old defaults)
  system.stateVersion = "24.05";
  # Set up nix for flakes
  nix.extraOptions = ''
    experimental-features = nix-command flakes
  '';
}

