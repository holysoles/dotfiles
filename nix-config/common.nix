{ config, lib, pkgs, ... }:

{
  home-manager = {
    config = { pkgs, ... }: {
      # keep for future default compat
      home.stateVersion = "25.11";

      home.packages = with pkgs; [
        neovim
        ripgrep
        fzf
        bat
        openssh
        rtk
        kubectl
        kubectx

        # dev tooling
        dockerfile-language-server
        gcc
        git
        gnumake
        go
        gopls
        jq
        nil
        nodejs_24
        prefetch-npm-deps
        lua-language-server
        stylua
        pyright
        helm-ls
        yaml-language-server
        uv

        (writeShellScriptBin "ssh-hosts" ''
          awk 'tolower($1) == "host" {print $2}' $HOME/.ssh/config
        '')
        (writeShellScriptBin "find-dupes" ''
          find . ! -empty -type f -exec md5sum {} + | sort | uniq -w32 -dD
        '')
        (writeShellScriptBin "flux-retry-helm" ''
          NAMESPACE="$1"
          HELMRELEASE="$2"
          TOKEN="$(date +%s)"
          kubectl annotate helmrelease --field-manager=flux-client-side-apply --overwrite -n "$NAMESPACE" "$HELMRELEASE" \
            "reconcile.fluxcd.io/requestedAt=$TOKEN" "reconcile.fluxcd.io/forceAt=$TOKEN"
        '')
        (writeShellScriptBin "pi-safe" ''
          HERE="$(realpath .)"
          echo "Entering sandbox for $HERE"
          bwrap \
          --ro-bind / / \
          --bind ~/.pi ~/.pi \
          --bind ~/.pi-lens ~/.pi-lens \
          --bind ~/.plannotator ~/.plannotator \
          --dev-bind /dev/null /dev/null \
          --dev-bind /dev/urandom /dev/urandom \
          --tmpfs /tmp \
          --bind "$HERE" "$HERE" \
          --setenv PS1 "sandbox$ " \
          bash -c "cd $HERE && exec $(which pi) $*"
          '')
      ];

      home.shellAliases = {
        n = "nvim";
	      cat = "bat";
        ll = "ls -alF";
        la = "ls -A";
        l = "ls -CF";
        utc = "LC_TIME=C date -u";
        dot = "git --git-dir=$HOME/.dotfiles --work-tree=$HOME";
        gpf = "git push --force-with-lease";
        gfrp = "git fetch && git rebase && git push";
        gfixup = "git commit --fixup HEAD && git rebase -i HEAD~2";
        gru = "git fetch upstream && git rebase upstream";
        # Add an "alert" alias for long running commands.  Use like so:
        #   sleep 10; alert
        # TODO quote escape
        # alert = "notify-send --urgency=low -i \"$([ $? = 0 ] && echo terminal || echo error)" "$(history|tail -n1|sed -e '\''s/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//'\'')\"";
        flushdns ="sudo resolvectl flush-caches";
        co = "cd $HOME/code/";
        nx = "cd $HOME/Nextcloud/";
        watchh = "watch ";
        k = "kubectl";
        ksw = "kubectl config use-context";
        pi-edit-perms = "$EDITOR $HOME/.pi/agent/extensions/pi-permission-system/config.json";
      };
      home.sessionVariables = {
        EDITOR = "nvim";

        GIT_PS1_SHOWCONFLICTSTATE = "true";
        GIT_PS1_SHOWCOLORHINTS = "true";
        GIT_PS1_SHOWDIRTYSTATE = "true";
        GIT_PS1_SHOWUNTRACKEDFILES = "true";
        GIT_PS1_SHOWUPSTREAM = "true";
      };
      programs.bash = {
        enable = true;
	      initExtra = lib.mkBefore ''
          # source the classic dotfile
          source .bashrc_classic
          # misc env
          if [ -f ~/.local/bin/env ]; then
              . ~/.local/bin/env
          fi
          if [ -f ~/.bash_env ]; then
              . ~/.bash_env
          fi

          # funcs
          mkcd() {
            mkdir -p "$1" && cd "$1"
          }

          # lazy load autocompletions
          fzf() {
              unset -f fzf
              command fzf "$@"
              local ret=$?
                  if [[ -z $FZF_COMPLETE ]]; then
                      eval "$(fzf --bash)"
                      export FZF_COMPLETE=1
                  fi
              return $ret
          }
          nvm() {
              unset -f nvm
              [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
              [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
              nvm "$@"
          }
          kubectl() {
              unset -f kubectl
              command kubectl "$@"
              local ret=$?
              if [[ -z $KUBECTL_COMPLETE ]]; then
                  . <(command kubectl completion bash)
                  complete -o default -F __start_kubectl k
                  export KUBECTL_COMPLETE=1
              fi
              return $ret
          }
          if command -v flux > /dev/null; then
              # lazy load flux completions
              flux() {
                  unset -f flux
                  command flux "$@"
                  local ret=$?
                  if [[ -z $FLUX_COMPLETE ]]; then
                      . <(flux completion bash)
                      export FLUX_COMPLETE=1
                  fi
              }
          fi

          fastfetch
	      '';
      };

      programs.fastfetch = {
        enable = true;
        settings = {
          "$schema" = "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json";
          display.size = {
            maxPrefix = "GB";
            ndigits = 2;
            binaryPrefix = "jedec";
          };
          logo = {
            type = "auto";
            source = "$HOME/.config/fastfetch/nixos-small.txt";
            color = { "1" = "#4d6fb7"; "2" = "#77b6e1"; };
            padding = {
              top = 1;
              left = 2;
            };
          };
          modules = [
            "title"
            "separator"
            { type = "os"; format = "{name} (version-id)"; }
            "host"
            { type = "kernel"; format = "{release}"; }
            "uptime"
            "shell"
            { type = "display"; compactType = "original"; key = "Resolution"; }
            "terminal"
            { type = "terminalfont"; format = "{/name}{-}{/}{name}{?size} {size}{?}"; }
            "cpu"
            { type = "gpu"; key = "GPU"; }
            { type = "memory"; format = "{} / {}"; }
            { type = "battery"; key = "Battery"; format = "{capacity} - {time-hours}:{time-minutes} remaining"; }
            { type = "disk"; folders = [ "/data" ]; format = "{size-percentage}: {size-used}/{size-total} used"; }
            {
              type = "localip";
              showIpv6 = false;
              showMac = false;
              showSpeed = true;
              showMtu = false;
              showLoop = false;
              showFlags = false;
              showAllIps = false;
            }
            "break"
            "colors"
          ];
        };
      };

      home.file.".npmrc".text = ''
	      cafile=/etc/ssl/certs/ca-certificates.crt
      '';
    };
  };
}
