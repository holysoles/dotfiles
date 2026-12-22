# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# CONTROL FLOW VARS
PLATFORM="linux"
if [ "$(uname)" == "Darwin" ]; then
  PLATFORM="mac"
fi

# SHELL OPTIONS
# don't put duplicate lines or lines starting with space in the history.
HISTCONTROL=ignoreboth
# append to the history file, don't overwrite it
shopt -s histappend
HISTSIZE=1000
HISTFILESIZE=20000
# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize
# If set, the pattern "**" used in a pathname expansion context will
# match all files and zero or more directories and subdirectories.
shopt -s globstar
# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# ENV
if [ -f ~/.local/bin/env ]; then
    . ~/.local/bin/env
fi
if [ -f ~/.bash_env ]; then
    . ~/.bash_env
fi
export NVM_DIR="$HOME/.nvm"
export NODE_EXTRA_CA_CERTS="/etc/ssl/certs/ca-certificates.crt"
export PATH="$HOME/.local/bin:$PATH"
export PATH="$PATH:/usr/local/go/bin"
export PATH="$PATH:$(go env GOPATH)/bin"
if [ -d "$HOME/.platformio/penv/bin" ]; then
    export PATH="$PATH:$HOME/.platformio/penv/bin/"
fi
if [ -d "$HOME/.cargo/bin" ]; then
    export PATH="$PATH:$HOME/.cargo/bin/"
fi
if [ -f ~/.deno/env ]; then
    . ~/.deno/env
fi
if [ -f "$HOME/.cargo/env" ]; then
    . "$HOME/.cargo/env"
fi
if [ -d "$HOME/.npm-global/bin" ]; then
    export PATH="$PATH:$HOME/.npm-global/bin/"
fi
if [ "$PLATFORM" = "mac" ]; then
    export PATH="/opt/homebrew/bin:$PATH"
fi
if command -v nvim > /dev/null; then
    export EDITOR=nvim
else
    export EDITOR=vi
fi
if [ "$USER" == "paevans" ]; then
    export WORK="true"
fi
# bitwarden ssh agent
BW_FLAT="$HOME/.var/app/com.bitwarden.desktop/data/.bitwarden-ssh-agent.sock"
BW_SNAP="$HOME/snap/bitwarden/current/.bitwarden-ssh-agent.sock"
BW_HOME="$HOME/.bitwarden-ssh-agent.sock"
if [ -S $BW_HOME ]; then
    export SSH_AUTH_SOCK=$BW_HOME
elif [ -S $BW_FLAT ]; then
    export SSH_AUTH_SOCK=$BW_FLAT
elif [ -S $BW_SNAP ]; then
    export SSH_AUTH_SOCK=$BW_SNAP
fi

# ALIASES
#if [ -f ~/.bash_aliases ]; then
#    . ~/.bash_aliases
#fi
# alias basic commands to have color
if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    alias dir='dir --color=auto'
    alias vdir='vdir --color=auto'
    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
    alias rgrep='rgrep --color=auto'
fi
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'
alias utc='LC_TIME=C date -u'
alias n='nvim'
alias vim='nvim'
alias dot='/usr/bin/git --git-dir=$HOME/.dotfiles --work-tree=$HOME'
alias gpf='git push --force-with-lease'
alias gfrp="git fetch && git rebase && git push"
alias gfixup="git commit --fixup HEAD && git rebase -i HEAD~2"
alias gru="git fetch upstream && git rebase upstream"
# Add an "alert" alias for long running commands.  Use like so:
#   sleep 10; alert
alias alert='notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(history|tail -n1|sed -e '\''s/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//'\'')"'
alias co='cd ~/code/'
alias rco='cd ~/remote-code/'
alias nx='cd ~/Nextcloud/'
alias k='kubectl'
alias ksw='kubectl config use-context'
alias watchh='watch '
alias flushdns='sudo resolvectl flush-caches'
if command -v bat > /dev/null; then
    alias cat='bat'
elif command -v batcat > /dev/null; then
    alias cat='batcat'
fi
if [ "$WORK" == "true" ]; then
    alias occ='osdctl cluster context -C'
    alias ocmb='ocm-backplane'
    alias ocmbe='ocm-backplane elevate -n --'
    alias ocmc="ocm-container"
    alias rhb="rosa-boundary"
    alias rhbl="rosa-boundary login"
    alias rhbc="rosa-boundary session create"
    alias rhbuo="rosa-boundary config use-profile"
else
    alias oclaude='ollama launch claude --'
fi
CLIP=xsel
PASTE=xsel
if [ "$XDG_SESSION_TYPE" = 'wayland' ]; then
	CLIP=wl-copy
	PASTE=wl-paste
fi
alias clip=$CLIP
alias paste=$PASTE
alias pi-edit-perms='$EDITOR ~/.pi/agent/extensions/pi-permission-system/config.json'

# functions
function mkcd() {
  mkdir -p "$1" && cd "$1"
}
function find-dupes() {
    find . ! -empty -type f -exec md5sum {} + | sort | uniq -w32 -dD
}
function phone() {
    scrcpy -b16m --new-display=/160 --stay-awake --turn-screen-off --fullscreen --vd-desktop-mode -x
}
import-ovpn() {
  if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo 'Usage: import-ovpn <file.ovpn> [split-dns-domain]' >&2
    return 2
  fi

  local domain=${2:-} dns result uuid

  # An explicit domain overrides the one embedded in the profile.
  if [[ $# -eq 1 ]]; then
    domain=$(awk '$1 == "dhcp-option" && $2 == "DOMAIN-ROUTE" { print $3; exit }' "$1")
  fi

  if [[ -n $domain ]]; then
    dns=$(awk '$1 == "dhcp-option" && $2 == "DNS" { print $3; exit }' "$1")
    if [[ -z $dns ]]; then
      echo "No dhcp-option DNS in $1" >&2
      return 1
    fi
  fi

  result=$(nmcli -c no connection import type openvpn file "$1") || return
  printf '%s\n' "$result"

  # Profiles without a domain retain the ordinary import behavior.
  [[ -n $domain ]] || return 0

  uuid=$(grep -oEm1 '[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}' <<< "$result") || {
    echo "Could not identify imported connection UUID" >&2
    return 1
  }

  nmcli connection modify uuid "$uuid" \
    ipv4.dns "$dns" \
    ipv4.dns-search "~$domain" \
    ipv4.ignore-auto-dns yes \
    ipv4.never-default yes
}
function flux-retry-helm() {
  local NAMESPACE="$1"
  local HELMRELEASE="$2"

  TOKEN="$(date +%s)"
  kubectl annotate helmrelease --field-manager=flux-client-side-apply --overwrite -n "$NAMESPACE" "$HELMRELEASE" \
    "reconcile.fluxcd.io/requestedAt=$TOKEN" "reconcile.fluxcd.io/forceAt=$TOKEN"
}
function ssh-hosts() {
    awk 'tolower($1) == "host" {print $2}' ~/.ssh/config
}
function pi-safe() {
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
}
if [ "$WORK" == "true" ]; then
    function cluster_function() {
        info="$(ocm backplane status 2> /dev/null)"
        if [ $? -ne 0 ]; then return; fi
        clustername=$(grep "Cluster Name" <<< $info | awk '{print $3}')
        baseid=$(grep "Cluster Basedomain" <<< $info | awk '{print $3}' | cut -d'.' -f1,2)
        echo $clustername.$baseid
    }
    export KUBE_PS1_CLUSTER_FUNCTION=cluster_function

    function ocml(){
        ocm login --use-auth-code --url=$1
    }

    function ocmbl(){
        local target="${1:-$CLUSTER_ID}"
        if [[ $# -gt 0 ]]; then
            shift
        fi
        ocm-backplane login "$target" "$@"
    }
fi

# TAB COMPLETIONS
if ! shopt -oq posix; then
  if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
  elif [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
  fi
fi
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
if command -v kubectl > /dev/null; then
    export KUBE_INSTALLED="kubectl"

    # cant lazy load these since needed for prompt
    _kube_contexts() {
      local curr_arg;
      curr_arg=${COMP_WORDS[COMP_CWORD]}
      COMPREPLY=( $(compgen -W "- $(kubectl config get-contexts --output='name')" -- $curr_arg ) );
    }
    alias kctx='kubectx'
    complete -o default -F _kube_contexts kubectx kctx
    _kube_namespaces() {
      local curr_arg;
      curr_arg=${COMP_WORDS[COMP_CWORD]}
      COMPREPLY=( $(compgen -W "- $(kubectl get namespaces -o=jsonpath='{range .items[*].metadata.name}{@}{"\n"}{end}')" -- $curr_arg ) );
    }
    alias kns='kubens'
    complete -o default -F _kube_namespaces kubens kns
fi

if [ "$WORK" == "true" ]; then
    if command -v oc > /dev/null; then
        # override kubectl
        export KUBE_INSTALLED="oc"
        KUBE_PS1_SYMBOL_CUSTOM="oc"
        # lazy load oc completions
        oc() {
            unset -f oc
            command oc "$@"
            local ret=$?
            if [[ -z $OC_COMPLETE ]]; then
                . <(oc completion bash)
                export OC_COMPLETE=1
            fi
            return $ret
        }
        # lazy load oc completions
        osdctl() {
            unset -f osdctl
            command osdctl "$@"
            local ret=$?
            if [[ -z $OSDCTL_COMPLETE ]]; then
                . <(osdctl completion bash)
                export OSDCTL_COMPLETE=1
            fi
            return $ret
        }
        rosa(){
            unset -f rosa
            command rosa "$@"
            local ret=$?
            if [[ -z $ROSA_COMPLETE ]]; then
                . <(rosa completion bash)
                export ROSA_COMPELTE=1
            fi
            return $ret
        }
        rosa-boundary(){
            unset -f rosa-boundary
            command rosa-boundary "$@"
            local ret=$?
            if [[ -z $ROSA_BOUNDARY_COMPLETE ]]; then
                . <(rosa-boundary completion bash)
                complete -o default -F __start_rosa-boundary rhb
                export ROSA_BOUNDARY_COMPELTE=1
            fi
            return $ret
        }
    fi
    if command -v aws_completer > /dev/null; then
        complete -C aws_completer aws
    fi
else
    # lazy load kubectl completions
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
fi
# lazy load nvm completions
nvm() {
    unset -f nvm
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
    [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
    nvm "$@"
}

# PROMPT
# set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(cat /etc/debian_chroot)
fi
# color detection
if [ -x /usr/bin/tput ] && tput setaf 1 >&/dev/null; then
    # We have color support; assume it's compliant with Ecma-48
    # (ISO/IEC-6429). (Lack of such support is extremely rare, and such
    # a case would tend to support setf rather than setaf.)
    color_prompt=yes
else
    color_prompt=
fi

if [ "$color_prompt" = yes ]; then
    PS1='${debian_chroot:+($debian_chroot)}\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
else
    PS1='${debian_chroot:+($debian_chroot)}\u@\h:\w\$ '
fi
unset color_prompt
NORMAL="\[\033[00m\]"
BLUE="\[\033[01;34m\]"
YELLOW="\[\e[1;33m\]"
GREEN="\[\e[1;32m\]"

. ~/.local/bin/kube-ps1.sh
KUBE_PS1_BINARY="$KUBE_INSTALLED"
KUBE_PROMPT='\[\e[38;5;39m\]$(kube_ps1)\[\e[0m\]'

. ~/.git-prompt.sh
GIT_PS1_SHOWCONFLICTSTATE="true"
GIT_PS1_SHOWCOLORHINTS="true"
GIT_PS1_SHOWDIRTYSTATE="true"
GIT_PS1_SHOWUNTRACKEDFILES="true"
GIT_PS1_SHOWUPSTREAM="true"
GIT_PROMPT='$(__git_ps1 "[%s]")'
PS1=$KUBE_PROMPT$GIT_PROMPT' \[\e[94m\]\W\[\e[0m\]> '

# CMDS
if command -v fastfetch > /dev/null; then
    # TODO filter on asahi (kernel name?)
    #sleep 0.1 # sleep since fastfetch fails to retrieve screen size initially on asahi
    fastfetch
fi
