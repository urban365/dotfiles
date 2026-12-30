# Aliases
alias l 'eza -lag --icons=auto'
alias ls 'eza --icons=auto'
alias ll 'eza -l --icons=auto'
alias la 'eza -la --icons=auto'
alias lt 'eza --tree --level=2 --icons=auto'
alias lta 'eza --tree --level=2 -a --icons=auto'
alias py 'python'
alias pn 'pnpm'
alias n 'nvim'
alias activate 'eval (poetry env activate)'
alias c 'code .'
alias grub-update 'sudo grub-mkconfig -o /boot/grub/grub.cfg'
alias sr 'source ~/.config/fish/config.fish'
alias cat 'bat'
alias df 'df -h'
alias du 'du -h'
alias mkdir 'mkdir -p'
alias grep 'grep --color=auto'
alias ports 'lsof -i -P -n | grep LISTEN'
alias myip 'curl -s ifconfig.me'
alias weather 'curl -s wttr.in/?format=3'
alias clean-screen '/Users/michalurban/Desktop/personal/clean-screen.swift'

# ripgrep
alias rga 'rg --hidden --no-ignore'

# fd
alias fda 'fd --hidden --no-ignore'

# fzf-powered helpers
alias fzp 'fzf --preview "bat --color=always --style=numbers {}"'

# lazygit / lazydocker
alias lg 'lazygit'
alias ld 'lazydocker'

# AI CLI agents
alias oc 'opencode'
alias ai 'opencode'
alias cpe 'gh copilot explain'
alias cps 'gh copilot suggest'

# git shortcuts
alias g 'git'
alias gs 'git status -sb'
alias ga 'git add'
alias gaa 'git add -A'
alias gc 'git commit'
alias gcm 'git commit -m'
alias gca 'git commit --amend'
alias gp 'git push'
alias gpf 'git push --force-with-lease'
alias gl 'git pull'
alias gd 'git diff'
alias gds 'git diff --staged'
alias glog 'git log --oneline --graph --decorate -20'
alias gco 'git checkout'
alias gsw 'git switch'
alias gbr 'git branch'
alias gst 'git stash'
alias gstp 'git stash pop'

# Branch comparison
set -gx RELEASE_BRANCH origin/release/19.1

function gbs -d 'Show diff stat vs origin/master or RELEASE_BRANCH'
    set base origin/master
    if test "$argv" = release
        set base $RELEASE_BRANCH
    end
    git diff --stat (git merge-base HEAD $base)..HEAD | tail -1
end
function gbc -d 'Show commit count vs origin/master or RELEASE_BRANCH'
    set base origin/master
    if test "$argv" = release
        set base $RELEASE_BRANCH
    end
    git shortlog (git merge-base HEAD $base)..HEAD -s --no-merges
end

# GitHub CLI
alias prc 'gh pr create'
alias prv 'gh pr view --web'
alias prl 'gh pr list'

# jq / yq
alias jqc 'jq -C . | less -R'

# httpie
alias https 'http --verify=yes'

# hyperfine
alias bench 'hyperfine --warmup 3'

# dust / duf
alias dua 'dust -r'
alias dfp 'duf --only local'

# tldr
alias h 'tldr'

# User abbreviations
abbr ytmp3 'yt-dlp --extract-audio --audio-format mp3'

# Set locales
set -gx LC_ALL en_US.UTF-8

# Greeting
set fish_greeting

# Editor / pager defaults for development workflows
set -gx EDITOR nvim
set -gx VISUAL nvim
set -gx PAGER less
set -gx LESS '-FRX'

function __sync_shell_appearance --description 'Match Starship and bat to the current macOS appearance'
    set -l dark_config ~/.config/starship.toml
    set -l light_config ~/.config/starship.light.toml

    if test (uname) = Darwin; and command -q defaults
        if command defaults read -g AppleInterfaceStyle >/dev/null 2>&1
            set -gx STARSHIP_CONFIG $dark_config
            set -gx BAT_THEME 'Catppuccin Macchiato'
        else
            set -gx STARSHIP_CONFIG $light_config
            set -gx BAT_THEME 'Catppuccin Latte'
        end
    else
        set -gx STARSHIP_CONFIG $dark_config
        set -gx BAT_THEME 'Catppuccin Macchiato'
    end
end

__sync_shell_appearance

# fzf
if command -q fzf
    fzf --fish | source
end

# starship
if command -q starship
	starship init fish | source
end

# Use delta as default git pager
set -gx GIT_PAGER delta

# fzf defaults — use fd, preview with bat
set -gx FZF_DEFAULT_COMMAND 'fd --type f --hidden --follow --exclude .git'
set -gx FZF_CTRL_T_COMMAND $FZF_DEFAULT_COMMAND
set -gx FZF_ALT_C_COMMAND 'fd --type d --hidden --follow --exclude .git'
set -gx FZF_DEFAULT_OPTS '--height 40% --border --layout=reverse'

# Prompt is provided by Starship.

# Pi
fish_add_path "/Users/michalurban/.local/share/fnm/node-versions/v24.14.1/installation/bin"

# opencode
fish_add_path /Users/michalurban/.opencode/bin

# pnpm
set -gx PNPM_HOME '/Users/michalurban/Library/pnpm'
if not string match -q -- "$PNPM_HOME/bin" $PATH
  set -gx PATH "$PNPM_HOME/bin" $PATH
end
# pnpm end

set PATH $PATH /Users/michalurban/.local/bin

# Added by LM Studio CLI (lms)
set -gx PATH $PATH /Users/michalurban/.lmstudio/bin
# End of LM Studio CLI section

