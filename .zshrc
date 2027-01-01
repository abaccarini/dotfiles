# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
# Initialization code that may require console input (password prompts, [y/n]
# confirmations, etc.) must go above this block; everything else may go below.

# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:/usr/local/bin:$PATH
# export PATH="/home/alessandro/libraries/vcpkg:$PATH"
ulimit -S -n 65536

export PATH="/usr/local/texlive/2024/bin/x86_64-linux:$PATH"
export IPELATEXPATH="/usr/local/texlive/2024/bin/x86_64-linux"

export MANPATH="/usr/local/texlive/2024/texmf-dist/doc/man:$MANPATH"
export INFOPATH="/usr/local/texlive/2024/texmf-dist/doc/info:$INFOPATH"

export LC_ALL=en_US.UTF-8
export LANG=en_US.UTF-8
DISABLE_MAGIC_FUNCTIONS="true"
# alias clangd='clangd-18' 
DISABLE_UPDATE_PROMPT=true

export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="robbyrussell"
# ZSH_THEME="powerlevel10k/powerlevel10k"
# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"
# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
# zstyle ':omz:update' frequency 13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
# DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

ZVM_INIT_MODE=sourcing
function zvm_config() {
  ZVM_LINE_INIT_MODE=$ZVM_MODE_INSERT
  ZVM_VI_INSERT_ESCAPE_BINDKEY=jk
}

plugins=(
    git
    zsh-autosuggestions
    # zsh-vi-mode
    # F-Sy-H supersedes zsh-syntax-highlighting; run only one highlighter.
    # Keep it last -- it wraps widgets defined by the plugins above.
    F-Sy-H
)
zle_highlight=('paste:none')
source $ZSH/oh-my-zsh.sh

# unset zle_bracketed_paste

# Preferred editor for local and remote sessions
# if [[ -n $SSH_CONNECTION ]]; then
#   export EDITOR='vim'
# else
#   export EDITOR='mvim'
# fi
# Example aliases
# alias zshconfig="mate ~/.zshrc"
# alias ohmyzsh="mate ~/.oh-my-zsh"

# fpath=(~/.my_zsh_functions $fVpath);
# autoload -U $fpath[1]/*(.:t)
unalias ls 2>/dev/null
unalias la 2>/dev/null
unalias ll 2>/dev/null
# ls and ll are functions aliased to use exa by the ls plugin
alias cl='claude'
alias clr='claude -r'
alias ls='lsd'
alias rr='ranger'
alias nf='neofetch'
alias ll='ls -la'
alias llt='ll --tree'
alias llti='ll --tree --git-ignore'
alias lla='ll -a' 
alias vim='nvim' 
alias q='exit' 
alias qq='exit' 
alias py='python3' 
alias !!='sudo $(fc -ln -1)'
alias hxc='cd ~/dotfiles/.config/helix && hx .' 
alias zc='vim ~/.zshrc'
alias nvc='cd ~/dotfiles/.config/nvim && vim' 
alias dfl='cd ~/dotfiles' 
alias est='cd ~/Dropbox/func_eval/estimators/' 
alias p8='cd ~/Dropbox/priv8' 
alias cons='cd ~/Dropbox/consult' 
alias estc='cd ~/Dropbox/estimators' 
alias drop='cd ~/Dropbox/' 
alias cn='cd ~/Dropbox/crypto-notes/' 
alias diss='cd ~/Dropbox/dissertation/' 
# alias pc='cd ~/picco/compute' 
alias pdc='cd ~/work/pogun-docs/technical/' 
alias pdr='cd ~/work/pogun-docs/research/' 
alias bvm='cd ~/work/btc-defi-bitvm-prototype/' 
alias rmpc='cd ~/harm0ny/' 
# alias pc='cd ~/Dropbox/practical-crypto/' 
alias res='cd ~/Dropbox/cv/resume/' 
alias cv='cd ~/Dropbox/cv/' 
alias rg3='./scripts/rigel_login.sh' 
alias up_disc='./scripts/up_disc.sh' 
alias mp='./scripts/mp.sh > /dev/null 2>&1 & disown' 
# alias ipev='$HOME/scripts/ipev.sh' 
alias ipev='$HOME/scripts/ipevp.sh' 
alias proj='cd ~/Dropbox/projects' 
alias lc='cd ~/Dropbox/leet' 
alias mpt='cd ~/Dropbox/mpc_talks/pres' 
# alias res='cd ~/Dropbox/research' 
alias qd='cd ~/Dropbox/private-streaming-statistics/' 
alias dl='cd ~/Downloads/'
alias ipy='python3 -m IPython --no-confirm-exit'
alias cls='clear'
alias upgrade='sudo apt update && sudo apt upgrade -y && sudo apt autoremove -y'
alias tmac="tmux new -A -s"
alias conf='cd ~/.config' 
# alias nvimdiff='nvim -d'

alias mls='cd ~/work/hoth-mls/' 

alias drop='cd ~/Dropbox' 
alias dorp='cd ~/Dropbox' 

alias vsc='code' 
alias bib='nvim ~/Dropbox/bib/refs.bib' 

# fpath=( ~/.zsh_functions "${fpath[@]}" )
# autoload -Uz $fpath[1]/*(.:t)

# Pick a worktree and cd into it. oh-my-zsh's own gwt alias would win over this.
unalias gwt 2>/dev/null
function gwt {
  local target
  target=$(git worktree list | fzf --height 40% --reverse | awk '{print $1}')
  if [ -n "$target" ]; then
    cd "$target"
  fi
}

# `git switch <branch>` / `git checkout <branch>`: when another worktree already
# has the branch, cd into that worktree (same subfolder if it exists) instead of failing.
function git {
  if [[ -o interactive && ( $1 == switch || $1 == checkout ) && $# -eq 2 && $2 != -* ]]; then
    local here wt prefix
    here=$(command git rev-parse --show-toplevel 2>/dev/null)
    wt=$(command git worktree list --porcelain 2>/dev/null | awk -v ref="refs/heads/$2" '
      /^worktree / { path = substr($0, 10) }
      $0 == "branch " ref { print path; exit }')
    if [[ -n $wt && $wt != $here ]]; then
      if [[ -d $wt ]]; then
        prefix=$(command git rev-parse --show-prefix 2>/dev/null)
        print -r -- "$2 is checked out in $wt: going there"
        [[ -n $prefix && -d $wt/$prefix ]] && cd "$wt/$prefix" || cd "$wt"
        return
      fi
      # That worktree's folder was deleted; drop its stale entry so the branch is free.
      command git worktree prune
    fi
  fi
  command git "$@"
}

# Ctrl+Delete deletes the previous word. kitty sends it as ^H (the same as
# Ctrl+H), which zsh's emacs keymap treats as a plain backspace.
bindkey '^H' backward-kill-word

# export CLAUDE_CODE_EFFORT_LEVEL=max
# While claude/agent run, set kitty user vars so kitty.conf can remap keys
# just for those TUIs (Claude: Ctrl+Delete -> Alt+D; Agent: Ctrl+Delete -> Alt+Backspace).
if [[ $TERM == xterm-kitty ]]; then
    autoload -Uz add-zsh-hook
    _kitty_tui_start() {
        local -a words=(${(z)3})
        case $words[1] in
            claude|*/claude)
                printf '\e]1337;SetUserVar=in_claude=MQ==\a' ;;
            agent|cursor-agent|*/agent|*/cursor-agent)
                printf '\e]1337;SetUserVar=in_agent=MQ==\a' ;;
        esac
    }
    _kitty_tui_end() {
        printf '\e]1337;SetUserVar=in_claude\a'
        printf '\e]1337;SetUserVar=in_agent\a'
    }
    add-zsh-hook preexec _kitty_tui_start
    add-zsh-hook precmd _kitty_tui_end
fi
export FZF_DEFAULT_OPTS="--extended"
export VISUAL=nvim
export EDITOR="$VISUAL"
#
# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
# [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
#
# precmd () {print -Pn "\e]0;%~\a"}
DISABLE_AUTO_TITLE="true"
# function stitle() { echo -en "\e]2;$@\a" }
# used to disable history sharing between splits in tmux
setopt noincappendhistory
setopt nosharehistory
if [[ "$OSTYPE" == "linux-gnu"* ]]; then
    . "/home/alessandro/.deno/env"
    [ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
    FZF_CTRL_R_COMMAND= FZF_ALT_C_COMMAND= source <(fzf --zsh)
elif [[ "$OSTYPE" == "darwin"* ]]; then
    [ -s "$HOME/.config/envman/load.sh" ] && source "$HOME/.config/envman/load.sh"
    (( $+commands[fzf] )) && FZF_CTRL_R_COMMAND= source <(fzf --zsh)
fi
# Generated for envman. Do not edit.
#
export PATH="$HOME/.local/bin:$PATH"
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"

# Machine-local settings and aliases (untracked).
if [[ -f ~/.zshrc.local ]]; then source ~/.zshrc.local; fi

# unz: unzip like Archive Utility — keep a single top-level folder as-is,
# otherwise extract into a folder named after the zip. Drops __MACOSX.
unz() {
  local zip name tmp dest src
  local -a items
  for zip in "$@"; do
    name=${zip:t:r}
    tmp=$(mktemp -d "./.unz.XXXXXX") || return 1
    unzip -q "$zip" -d "$tmp" || { rm -rf "$tmp"; return 1; }
    rm -rf "$tmp/__MACOSX"
    items=("$tmp"/*(DN))
    if (( ${#items} == 1 )) && [[ -d ${items[1]} ]]; then
      dest=${items[1]:t}; src=${items[1]}
    else
      dest=$name; src=$tmp
    fi
    if [[ -e $dest ]]; then
      echo "unz: '$dest' already exists; left contents in $tmp" >&2
      continue
    fi
    mv "$src" "./$dest"
    [[ -d $tmp ]] && rmdir "$tmp" 2>/dev/null
    echo "→ $dest/"
  done
}
