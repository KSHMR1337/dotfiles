#!/usr/bin/env bash
# Spawn a tmux session laid out exactly like manually doing:
#   tmux new -s transfers
#   <split-window thrice>
#   <type the command in each pane>
#
# Every pane is a regular interactive zsh. Top pane has `nvim notes.txt`
# pre-typed; the three bottom panes have the server commands pre-typed.
# Press Enter in each pane to start the program. When you exit (`:q`,
# Ctrl-C, etc.) you're back at a zsh prompt — same as manual workflow.
#
# Implementation notes:
# * `env ZSH_PANE_CMD='<cmd>' zsh` is the pane process. The .zshrc hook
#   `_zsync_run_pane_cmd` (registered via `zvm_after_init_commands`) runs
#   AFTER zsh-vi-mode finishes async init — keymap is fully wired before
#   anything touches the buffer — and uses `print -z` to pre-type the cmd
#   at the prompt and `print -s` to add it to history (so Up-arrow works
#   after you exit the program).
# * No `remain-on-exit` — panes behave like normal tmux panes. Exit zsh
#   with `exit`/Ctrl-D to close the pane.
# * Before any tmux call we close fds 10-19. The parent zsh's sync system
#   opens an O_RDWR FIFO on high-numbered fds; without FD_CLOEXEC those
#   leak into bash → into tmux's daemon() server fork → into every pane
#   shell, where they confuse the pane's own _zsync_startup fd allocation.
# * `sudo -v` preflight caches credentials so the two sudo panes don't
#   silently block on password prompts you don't notice after attach.
# * No `exec tmux attach-session` — leaves the parent zsh alive so its
#   sync-system zshexit cleanup runs when the user eventually exits it.

set -euo pipefail

SESSION="transfers"
SERVERS_DIR="$HOME/current/servers"
CWD="$(pwd)"

# ── Preflight ────────────────────────────────────────────────────────────────
[[ -d "$SERVERS_DIR" ]] || { echo "ERROR: $SERVERS_DIR does not exist" >&2; exit 1; }
command -v http_server.py >/dev/null || { echo "ERROR: http_server.py not in PATH" >&2; exit 1; }
command -v smbserver.py   >/dev/null || { echo "ERROR: smbserver.py not in PATH"   >&2; exit 1; }
command -v nvim           >/dev/null || { echo "ERROR: nvim not in PATH"           >&2; exit 1; }

# Cache sudo credentials so the two sudo panes don't silently block waiting
# for passwords you'd have to hunt down across panes after attach.
echo "Caching sudo credentials for server panes..."
sudo -v || { echo "ERROR: sudo -v failed" >&2; exit 1; }

# ── Close inherited high-numbered fds before forking tmux ────────────────────
# Bash internals stay below fd 10 (it relocates user fds out of the way), so
# closing 10-19 is safe. The parent zsh's sync FIFOs typically land at 10-13;
# 14-19 covers any aux fds (e.g. from zvm/syntax-highlighting).
for fd in 10 11 12 13 14 15 16 17 18 19; do
    eval "exec ${fd}>&-" 2>/dev/null || true
done

# ── Tear down any existing session ───────────────────────────────────────────
if tmux has-session -t "$SESSION" 2>/dev/null; then
    tmux detach-client -s "$SESSION" 2>/dev/null || true
    tmux kill-session  -t "$SESSION"
fi

# ── Build the layout ─────────────────────────────────────────────────────────
# Top pane: zsh with `nvim notes.txt` pre-typed. Hit Enter to launch nvim;
# `:q` returns you to a zsh prompt, just like manual usage.
tmux new-session -d -s "$SESSION" -n "main" -c "$CWD" \
    env "ZSH_PANE_CMD=nvim notes.txt" zsh

# Bottom row: three zsh panes, each with a server command pre-typed.
tmux split-window -v -d -t "$SESSION:main.1" -l "30%" -c "$SERVERS_DIR" \
    env "ZSH_PANE_CMD=http_server.py 8000" zsh

tmux split-window -h -d -t "$SESSION:main.2" -c "$SERVERS_DIR" \
    env "ZSH_PANE_CMD=sudo python3 -m pyftpdlib --port 21 --write" zsh

tmux split-window -h -d -t "$SESSION:main.2" -c "$SERVERS_DIR" \
    env "ZSH_PANE_CMD=sudo smbserver.py share ./ -smb2support" zsh

# Balance the bottom row.
tmux select-layout -t "$SESSION:main" main-horizontal

# Focus the nvim pane.
tmux select-pane -t "$SESSION:main.1"

# Attach (without exec) — the parent zsh stays alive in the background so
# its sync-system zshexit cleanup runs when the user eventually exits it.
tmux attach-session -t "$SESSION"
