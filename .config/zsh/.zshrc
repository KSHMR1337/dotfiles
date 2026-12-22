# ~/.zshrc — interactive shell configuration
# see /usr/share/doc/zsh/examples/zshrc for examples

# ─── Shell options ─────────────────────────────────────────────────────────
# Empty array, NOT scalar empty string. The scalar form leaves an empty
# element in the array that zsh tries to invoke each precmd, producing
# `command not found:` noise on every prompt.
precmd_functions=()

# Block USR1/USR2 during the heavy sourcing window (compinit, zsh-vi-mode,
# zsh-syntax-highlighting, fzf, atuin — ~100-500ms). Default action for both
# signals is process termination, so a stray `pkill -USR1 -u $UID zsh` from
# change_theme.sh during this window would kill nascent panes outright.
# Once the real TRAPUSR1/TRAPUSR2 functions are defined further down they
# automatically take precedence over this `trap ''` ignore — no need to
# explicitly clear it (and `trap - USR1 USR2` would actually remove the
# function handlers too, restoring kill-on-signal).
trap '' USR1 USR2

setopt autocd              # change directory just by typing its name
#setopt correct            # auto correct mistakes
setopt interactivecomments # allow comments in interactive mode
setopt magicequalsubst     # enable filename expansion for arguments of the form 'anything=expression'
setopt nonomatch           # hide error message if there is no match for the pattern
setopt notify              # report the status of background jobs immediately
setopt numericglobsort     # sort filenames numerically when it makes sense
setopt promptsubst         # enable command substitution in prompt
setopt prompt_subst        # Allow substitutions and expansions in the prompt

WORDCHARS=${WORDCHARS//\/} # Don't consider certain characters part of the word
PROMPT_EOL_MARK=""         # hide EOL sign ('%')
force_color_prompt=yes

# ─── History ───────────────────────────────────────────────────────────────
HISTFILE=~/.zsh_history
HISTSIZE=2000
SAVEHIST=4000
setopt hist_expire_dups_first # delete duplicates first when HISTFILE size exceeds HISTSIZE
setopt hist_ignore_dups       # ignore duplicated commands history list
setopt hist_ignore_space      # ignore commands that start with space
setopt hist_verify            # show command with history expansion to user before running it
#setopt share_history         # share command history data

# ─── Completion ────────────────────────────────────────────────────────────
autoload -Uz compinit
compinit -d ~/.cache/zcompdump

zstyle ':completion:*:*:*:*:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' # case insensitive tab completion
zstyle ':completion:*' auto-description 'specify: %d'
zstyle ':completion:*' completer _expand _complete
zstyle ':completion:*' format 'Completing %d'
zstyle ':completion:*' group-name ''
zstyle ':completion:*' list-colors ''
zstyle ':completion:*' list-prompt %SAt %p: Hit TAB for more, or the character to insert%s
zstyle ':completion:*' rehash true
zstyle ':completion:*' select-prompt %SScrolling active: current selection at %p%s
zstyle ':completion:*' use-compctl false
zstyle ':completion:*' verbose true
zstyle ':completion:*:kill:*' command 'ps -u $USER -o pid,%cpu,tty,cputime,cmd'

# ─── Plugins ───────────────────────────────────────────────────────────────
ZVM_SYSTEM_CLIPBOARD_ENABLED=true

source /usr/share/zsh/plugins/zsh-vi-mode/zsh-vi-mode.plugin.zsh
source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
# source /usr/share/nvm/init-nvm.sh

# ─── Tool integrations ─────────────────────────────────────────────────────
# fzf — defer bindkeys until after zsh-vi-mode finishes rebuilding the viins
# keymap, otherwise Alt-C (and any other Esc-prefix binds) get clobbered.
zvm_after_init_commands+=(
    'source <(fzf --zsh)'
    "bindkey '^R' fzf-cd-widget"      # Ctrl-R: cd into selected dir (replaces history search)
    "zle -N fzf-nvim-widget"          # Ctrl-E: fuzzy-find a file and open it in nvim
    "bindkey '^E' fzf-nvim-widget"
)

fzf-nvim-widget() {
    local file
    file=$(fzf --walker=file,follow,hidden < /dev/tty) || { zle redisplay; return 0; }
    [ -z "$file" ] && { zle redisplay; return 0; }
    BUFFER="nvim ${(q)file}"
    zle accept-line
}

# atuin — shell history search/sync
. "$HOME/.atuin/bin/env"
eval "$(atuin init zsh)"

# conda — load if installed
[ -f /opt/miniforge/etc/profile.d/conda.sh ] && source /opt/miniforge/etc/profile.d/conda.sh

# LM Studio CLI
export PATH="$PATH:/home/kshmr/.lmstudio/bin"

# ─── Keybindings (reference, all disabled) ─────────────────────────────────
# bindkey -v                                        # vi key bindings
# bindkey ' ' magic-space                           # do history expansion on space
# bindkey '^[[3;5~' kill-word                       # ctrl + Supr
# bindkey '^[[3~' delete-char                       # delete
# bindkey '^[[1;5C' forward-word                    # ctrl + ->
# bindkey '^[[1;5D' backward-word                   # ctrl + <-
# bindkey '^[[5~' beginning-of-buffer-or-history    # page up
# bindkey '^[[6~' end-of-buffer-or-history          # page down
# bindkey '^[[H' beginning-of-line                  # home
# bindkey '^[[F' end-of-line                        # end
# bindkey '^[[Z' undo                               # shift + tab undo last action

# ─── Colors ────────────────────────────────────────────────────────────────
case "$TERM" in
    xterm-color|*-256color) color_prompt=yes;;
esac

if [ -n "$force_color_prompt" ]; then
    if [ -x /usr/bin/tput ] && tput setaf 1 >&/dev/null; then
        color_prompt=yes
    else
        color_prompt=
    fi
fi

if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias dir='dir --color=auto'
    alias vdir='vdir --color=auto'
    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
    alias diff='diff --color=auto'
    alias ip='ip --color=auto'

    export LESS_TERMCAP_mb=$'\E[1;31m'     # begin blink
    export LESS_TERMCAP_md=$'\E[1;36m'     # begin bold
    export LESS_TERMCAP_me=$'\E[0m'        # reset bold/blink
    export LESS_TERMCAP_so=$'\E[01;33m'    # begin reverse video
    export LESS_TERMCAP_se=$'\E[0m'        # reset reverse video
    export LESS_TERMCAP_us=$'\E[1;32m'     # begin underline
    export LESS_TERMCAP_ue=$'\E[0m'        # reset underline

    # Take advantage of $LS_COLORS for completion as well
    zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
fi

source $HOME/.zcolors

# ─── Aliases ───────────────────────────────────────────────────────────────
# sudo not required for some system commands
for command in mount umount pacman su shutdown poweroff reboot; do
    alias $command="sudo $command"
done; unset command

# ls (color-aware version overrides the dircolors-conditional one above)
alias ls="ls -hN --color=auto --group-directories-first"
alias ll='ls -l'
alias la='ls -A'
alias l='ls -CF'

# file ops — interactive/verbose
alias cp="cp -iv"
alias mv="mv -iv"
alias rm="rm -vI"
alias rmdir='rm -rf'
# unalias mkd 2>/dev/null
mkd() {
    local snake
    snake=$(print -r -- "$*" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g; s/[[:space:][:punct:]]+/_/g; s/_+/_/g; s/^_|_$//g' | tr '[:upper:]' '[:lower:]')
    mkdir -pv -- "$snake"
}

# misc
alias bc="bc -ql"
alias history="history 0"
alias vol3='vol'
alias vol2='vol.py'
alias mailspring="mailspring --password-store=gnome-libsecret %U"
alias msfconsole="msfconsole -q"
alias toclip="xclip -selection clipboard"

# Tool-specific venv wrappers
alias vipermonkey="$HOME/tools/ViperMonkey/.venv/bin/python $HOME/tools/ViperMonkey/.venv/bin/vmonkey"
alias stegoveritas="$HOME/tools/stegoveritas/.venv/bin/python $HOME/tools/stegoveritas/.venv/bin/stegoveritas"
alias python2venv="virtualenv -p /usr/bin/python2"

# Use neovim for vim if present.
#[ -x "$(command -v nvim)" ] && alias vim="nvim" vimdiff="nvim -d"

# Use $XINITRC variable if file exists.
[ -f "$XINITRC" ] && alias startx="startx $XINITRC"

# ─── Functions ─────────────────────────────────────────────────────────────
# Wrap nvim to always start a --listen socket (one per shell PID)
nvim() {
    if [ $# -eq 0 ]; then
        command nvim --listen "${TMPDIR:-/tmp}/nvim-${USER}-$$"
    else
        command nvim --listen "${TMPDIR:-/tmp}/nvim-${USER}-$$" "$@"
    fi
}

# yazi wrapper: cd into the directory yazi exits in
y() {
    local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
    yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
    rm -f -- "$tmp"
}

# Unzip Hack The Box challenge archives (default password)
unzip_htb() {
    if [ -z "$1" ]; then
        echo "Usage: unzip_htb file.zip"
        return 1
    fi
    unzip -P hackthebox -j "$1" -d .
}

# Prompt helper: current conda env (empty when inactive)
conda_env() {
    if [[ -n $CONDA_PREFIX ]]; then
        if [[ $(basename $CONDA_PREFIX) == "miniforge" ]]; then
            echo "base"
        else
            echo $(basename $CONDA_PREFIX)
        fi
    fi
}

# Prompt helper: current git branch (empty when not in a repo)
git_branch_name() {
    branch=$(git symbolic-ref HEAD 2> /dev/null | awk 'BEGIN{FS="/"} {print $NF}')
    if [[ $branch == "" ]]; then
        echo ""
    else
        echo $branch
    fi
}

# ─── Prompt / terminal title ───────────────────────────────────────────────
case "$TERM" in
    xterm*|rxvt*|st-256color)
        TERM_TITLE=$'\e]0;%n@$(hostname): $(pwd)\a'
        ;;
    *)
        ;;
esac

new_line_before_prompt=yes

# ─── Hooks: precmd / preexec / signal traps ────────────────────────────────
# Cross-shell variable sync (USR2) and theme reload (USR1).
#
# Architecture:
# * USR2 fires when a peer publishes a `VAR=value` assignment. The trap
#   sources a tiny per-receiver file (just `varname=value`) which only
#   mutates the parameter table — signal-safe, no zle/widget/keymap touch.
#   No prompt redraw from USR2 to avoid disturbing in-flight input.
# * USR1 fires for theme changes. The trap writes one byte to a self-pipe
#   and sets a flag. A `zle -F` callback registered on the pipe's read end
#   fires from inside zle's event loop (the safe context for `zle reset-
#   prompt`), sources ~/.zcolors, and redraws. Idle shells redraw instantly.
#   Non-zle shells (e.g., parent suspended in `tmux attach`) fall back to a
#   precmd hook that drains the flag after the foreground command returns.
# * Per-shell self-pipes (O_RDWR via `<>`) avoid the FIFO open-order
#   deadlock and need no separate reader/writer processes.
# * Opt-in PID registry under /dev/shm/zsh-sync-${UID}/ — only registered
#   shells receive signals, so we never USR-storm unrelated zshes.
# * Sync files use atomic write-then-rename so the receiver never sources
#   a half-written file.

zmodload zsh/datetime 2>/dev/null   # $EPOCHREALTIME for unique timestamps

typeset -g _ZSH_SYNC_DIR="/dev/shm/zsh-sync-${UID}"
typeset -g _ZSH_SYNC_INBOX="${_ZSH_SYNC_DIR}/${$}.inbox"
typeset -g _ZSH_THEME_PIPE="${_ZSH_SYNC_DIR}/${$}.pipe"
typeset -g _ZSH_THEME_PENDING=0
typeset -g _ZSH_INIT_COMPLETE=0
typeset -g _ZSH_THEME_RFD=
typeset -g _ZSH_THEME_WFD=

_zsync_startup() {
    mkdir -p "$_ZSH_SYNC_INBOX" 2>/dev/null

    # Purge stale PID registrations from prior crashed shells before we
    # register ourselves. Without this, a recycled PID could match a stale
    # entry and the next sender would route a USR2 + inbox file to us
    # mid-startup. We also purge their orphaned inbox dirs.
    setopt local_options null_glob
    local stale_pid_file stale_pid
    for stale_pid_file in "$_ZSH_SYNC_DIR"/*.pid; do
        stale_pid="${${stale_pid_file:t}%.pid}"
        if ! kill -0 "$stale_pid" 2>/dev/null; then
            command rm -f "$stale_pid_file" 2>/dev/null
            command rm -rf "${_ZSH_SYNC_DIR}/${stale_pid}.inbox" 2>/dev/null
            command rm -f "${_ZSH_SYNC_DIR}/${stale_pid}.pipe" 2>/dev/null
        fi
    done

    # Self-pipe via FIFO opened O_RDWR (`<>`) — neither end blocks on open
    # and both fds belong to this shell. The path is unlinked immediately;
    # the open fds keep the kernel pipe alive.
    [[ -p "$_ZSH_THEME_PIPE" ]] || mkfifo -m 600 "$_ZSH_THEME_PIPE" 2>/dev/null
    exec {_ZSH_THEME_RFD}<>"$_ZSH_THEME_PIPE"
    exec {_ZSH_THEME_WFD}<>"$_ZSH_THEME_PIPE"
    command rm -f "$_ZSH_THEME_PIPE"

    # NB: zsh has no builtin to set FD_CLOEXEC, and shelling out to python
    # would only set it on the CHILD's fd-table copy — which is destroyed
    # on python exit. The leak (these fds being inherited by tmux server
    # forks and propagating into pane shells) is mitigated on the spawning
    # side instead: scripts like start_servers.sh that fork tmux explicitly
    # close fds 10-19 in bash before the `tmux new-session` call.

    # Register the read fd with zle. The callback fires inside zle's event
    # loop whenever the pipe becomes readable — zle is active, so calling
    # `zle reset-prompt` from there is safe.
    zle -F $_ZSH_THEME_RFD _zsync_theme_handler

    # Only NOW publish our PID. By this point: zle -F is wired and the real
    # TRAPUSR1/TRAPUSR2 functions are defined (they were declared before
    # this function is called). The early `trap '' USR1 USR2` from the top
    # of zshrc is automatically overridden by the function-style handlers —
    # do NOT call `trap - USR1 USR2` here, that would also remove the
    # function handlers and restore the default signal-kills-process
    # disposition.
    print -r -- "$$" > "${_ZSH_SYNC_DIR}/${$}.pid"
}

_zsync_cleanup() {
    [[ -n "$_ZSH_THEME_RFD" ]] && {
        zle -F $_ZSH_THEME_RFD 2>/dev/null
        exec {_ZSH_THEME_RFD}<&- 2>/dev/null
    }
    [[ -n "$_ZSH_THEME_WFD" ]] && exec {_ZSH_THEME_WFD}>&- 2>/dev/null
    command rm -f "${_ZSH_SYNC_DIR}/${$}.pid" "$_ZSH_THEME_PIPE" 2>/dev/null
    command rm -rf "$_ZSH_SYNC_INBOX" 2>/dev/null
}
zshexit_functions+=(_zsync_cleanup)

# zle -F callback: drains pipe, sources ~/.zcolors, redraws prompt.
# Runs in the zle event loop, so zle operations are safe here.
_zsync_theme_handler() {
    local fd=$1 reason=${2:-}
    if [[ -n "$reason" ]]; then
        zle -F $fd 2>/dev/null
        return 0
    fi
    # Drain all buffered bytes — coalesce multiple wakeups into one redraw.
    local discard
    while IFS= read -k 1 -t 0 -u $fd discard 2>/dev/null; do :; done

    if (( _ZSH_THEME_PENDING )); then
        # If zvm hasn't finished initializing yet, leave the flag set so
        # the precmd fallback handles it after init completes.
        if (( ! _ZSH_INIT_COMPLETE )); then
            return 0
        fi
        _ZSH_THEME_PENDING=0
        color_prompt=yes
        [[ -r ~/.zcolors ]] && source ~/.zcolors
        zle reset-prompt
    fi
    return 0
}

# zvm runs zvm_after_init_commands at the end of zvm_init, so when this
# fires keymaps are fully installed and zle reset-prompt is safe.
zvm_after_init_commands+=('_ZSH_INIT_COMPLETE=1')

# ── Pane-bootstrap hook ──
# When a pane is spawned with `env ZSH_PANE_CMD='...' zsh`, the interactive
# shell starts normally (full zvm-vi-mode init, syntax highlighting, fzf,
# etc.). Once zvm_after_init_commands fires — keymap fully wired, prompt
# about to draw — we push $ZSH_PANE_CMD onto the editor buffer with `print
# -z` so it appears at the prompt exactly as if the user typed it but hadn't
# hit Enter yet. The user can then press Enter to run it (or edit it first).
# This mirrors `tmux new` + manually typing the command.
zvm_after_init_commands+=('_zsync_run_pane_cmd')

_zsync_run_pane_cmd() {
    [[ -z "${ZSH_PANE_CMD:-}" ]] && return 0
    local cmd="$ZSH_PANE_CMD"
    unset ZSH_PANE_CMD
    # Add to history so Up-arrow recalls it after the process exits, then
    # eval it. Runs from zvm_after_init_commands — keymap is fully wired,
    # but zle isn't active yet, so eval (not zle accept-line) is correct.
    # End state: zsh is the pane's parent, cmd runs as foreground child,
    # Ctrl-C / exit drops you at a zsh prompt with the cmd in history.
    print -s -- "$cmd"
    eval "$cmd"
}

# ── Signal handlers ── kept minimal: no zle calls, no plugin sourcing.

# USR1: theme reload. Just set the flag and poke the pipe.
TRAPUSR1() {
    _ZSH_THEME_PENDING=1
    [[ -n "$_ZSH_THEME_WFD" ]] && print -nu $_ZSH_THEME_WFD t 2>/dev/null
}

# USR2: drain the inbox. `source` of a `varname=value` file only mutates
# the parameter table — safe from any context including signal traps.
TRAPUSR2() {
    setopt local_options null_glob
    local f
    for f in "$_ZSH_SYNC_INBOX"/*; do
        # Skip half-written files (still being moved into place).
        [[ "$f" == *.tmp ]] && continue
        source "$f" 2>/dev/null
        command rm -f "$f"
    done
}

# ── Sender side: detect bare `VAR=value` and broadcast in precmd ──
precmd() {
    print -Pnr -- "$TERM_TITLE"

    if [ "$new_line_before_prompt" = yes ]; then
        if [ -z "$_NEW_LINE_BEFORE_PROMPT" ]; then
            _NEW_LINE_BEFORE_PROMPT=1
        else
            print ""
        fi
    fi

    # Catch-up theme reload for non-zle contexts (e.g., parent shell that
    # was suspended in `tmux attach` while USR1 fired). The zle -F handler
    # only runs when zle is active; this path covers everything else.
    if (( _ZSH_THEME_PENDING )) && (( _ZSH_INIT_COMPLETE )); then
        _ZSH_THEME_PENDING=0
        color_prompt=yes
        [[ -r ~/.zcolors ]] && source ~/.zcolors
    fi

    # Broadcast queued assignment to every registered peer.
    # Runs in precmd (post-command) so the variable is already set.
    if [[ -n "$_pending_sync_var" ]]; then
        local var_name="$_pending_sync_var"
        local payload="${var_name}=${(q)${(P)var_name}}"
        local sender_pid=$$ stamp="$EPOCHREALTIME"

        local pid_file pid inbox tmp final
        for pid_file in "$_ZSH_SYNC_DIR"/*.pid(N); do
            pid="${${pid_file:t}%.pid}"
            [[ "$pid" == "$sender_pid" ]] && continue
            if ! kill -0 "$pid" 2>/dev/null; then
                command rm -f "$pid_file" 2>/dev/null
                command rm -rf "${_ZSH_SYNC_DIR}/${pid}.inbox" 2>/dev/null
                continue
            fi
            inbox="${_ZSH_SYNC_DIR}/${pid}.inbox"
            [[ -d "$inbox" ]] || continue
            # Atomic publish: write to .tmp then rename. Receiver's trap
            # skips .tmp files so it never sees a half-written payload.
            tmp="${inbox}/${stamp}-${sender_pid}.tmp"
            final="${inbox}/${stamp}-${sender_pid}"
            print -r -- "$payload" > "$tmp" 2>/dev/null && \
                command mv -f "$tmp" "$final" 2>/dev/null && \
                kill -USR2 "$pid" 2>/dev/null
        done

        unset _pending_sync_var
    fi
}

# Capture bare `VAR=value` (not `export VAR=...`) so precmd can broadcast.
preexec() {
    local cmd="$1"
    if [[ "$cmd" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
        [[ "$cmd" =~ ^[[:space:]]*export ]] && return
        _pending_sync_var="${match[1]}"
    fi
}

_zsync_startup
