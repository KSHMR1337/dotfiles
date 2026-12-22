#!/bin/zsh

THEME_FILE="$HOME/.config/current_theme"
THEME_BASE_DIR="$HOME/.local/share/themes"
DWM_THEME=$(cat "$THEME_FILE" 2>/dev/null || echo "ultraviolence")

declare -A CONFIG_MAPPING=(
[".backgrounds"]="backgrounds"
[".config/dunst/dunstrc"]="dunst"
[".config/gtk-3.0/settings.ini"]="gtk3"
[".config/gtk-4.0/settings.ini"]="gtk4"
[".config/gtk-4.0/gtk.css"]="gtk4.css"
[".config/nvim/lua/config/theme.lua"]="nvim.lua"
[".config/nvim/lua/plugins/lualine-nvim.lua"]="lualine-nvim.lua"
[".config/yazi/theme.toml"]="yazi.toml"
[".dircolors"]="dircolors"
[".gtkrc-2.0"]="gtk2"
[".face.icon"]="faceicon.png"
[".lockscreen"]="lockscreen"
[".splash"]="splash"
[".config/tmux/colors.conf"]="tmux.conf"
[".Xresources"]="Xresources"
[".xsettingsd"]="xsettingsd"
[".zcolors"]="zcolors"
)

declare -A SYSTEM_CONFIG_MAPPING=(
["/etc/sddm.conf.d/10-theme.conf"]="sddm_theme.conf"
["/etc/plymouth/plymouthd.conf"]="plymouthd.conf"
["/etc/gtk-2.0/gtkrc"]="gtk2"
["/etc/gtk-3.0/settings.ini"]="gtk3"
)

mkdir -p "$THEME_BASE_DIR"

get_grub_dir() {
    local has_grub2=0 has_grub=0
    [[ -x "$(command -v grub2-mkconfig)" && -d "/boot/grub2" ]] && has_grub2=1
    [[ -x "$(command -v grub-mkconfig)"  && -d "/boot/grub"  ]] && has_grub=1

    if (( has_grub2 && has_grub )); then
        echo "ERROR: Both Grub2 and Grub detected"
        return 1
    elif (( has_grub2 )); then
        echo "/boot/grub2"
    elif (( has_grub )); then
        echo "/boot/grub"
    else
        echo "ERROR: No grub directory found"
        return 1
    fi
}

get_available_themes() {
    local themes=()
    if [[ -d "$THEME_BASE_DIR" ]]; then
        for theme_dir in "$THEME_BASE_DIR"/*(/N); do
            themes+=($(basename "$theme_dir"))
        done
    fi
    echo "${themes[@]}"
}

get_next_theme() {
    local current="$1"
    local themes=($(get_available_themes))

    if [[ ${#themes[@]} -eq 0 ]]; then
        echo "ultraviolence"
        return
    fi

    for i in {1..${#themes[@]}}; do
        if [[ "${themes[$i]}" == "$current" ]]; then
            local next_index=$(( (i % ${#themes[@]}) + 1 ))
            echo "${themes[$next_index]}"
            return
        fi
    done

    echo "${themes[1]}"
}

flip_symlink() {
    local symlink_path="$1"
    local new_target="$2"

    if [[ ! -f "$new_target" ]]; then
        echo "Warning: Theme file $new_target does not exist, skipping"
        return 1
    fi

    local symlink_dir=$(dirname "$symlink_path")
    mkdir -p "$symlink_dir"

    rm -rf "$symlink_path"
    ln -s "$new_target" "$symlink_path" && echo "Flipped $(basename "$symlink_path")"
}

flip_all_configs() {
    local theme_name="$1"
    local theme_dir="$THEME_BASE_DIR/$theme_name"

    if [[ ! -d "$theme_dir" ]]; then
        echo "Error: Theme directory $theme_dir does not exist"
        return 1
    fi

    for dotfile_path clean_name in ${(kv)CONFIG_MAPPING}; do
        local theme_config="$theme_dir/$clean_name"
        local target_path="$HOME/$dotfile_path"

        if [[ -f "$theme_config" ]]; then
            flip_symlink "$target_path" "$theme_config"
        else
            echo "  - Skipping $dotfile_path (not found in theme as $clean_name)"
        fi
    done
}

flip_system_configs() {
    local theme_name="$1"
    local theme_dir="$THEME_BASE_DIR/$theme_name"

    if [[ ! -d "$theme_dir" ]]; then
        echo "Error: Theme directory $theme_dir does not exist"
        return 1
    fi

    for system_path clean_name in ${(kv)SYSTEM_CONFIG_MAPPING}; do
        local theme_config="$theme_dir/$clean_name"

        if [[ -f "$theme_config" ]]; then
            local system_dir=$(dirname "$system_path")
            sudo mkdir -p "$system_dir"
            sudo rm -rf "$system_path"
            sudo ln -s "$theme_config" "$system_path" && echo "System: Flipped $(basename "$system_path")"
        else
            echo "  - Skipping system $system_path (not found in theme as $clean_name)"
        fi
    done
}

set_grub_theme() {
    local theme_name="$1"
    local theme_dir="$THEME_BASE_DIR/$theme_name"
    local grub_theme_file="$theme_dir/grubtheme"

    if [[ ! -f "$grub_theme_file" ]]; then
        echo "  - Skipping GRUB theme (grubtheme file not found)"
        return 0
    fi

    local grub_theme_name=$(cat "$grub_theme_file" 2>/dev/null)
    if [[ -z "$grub_theme_name" ]]; then
        echo "  - Skipping GRUB theme (empty grubtheme file)"
        return 0
    fi

    local grub_dir
    grub_dir=$(get_grub_dir)
    if [[ $? -ne 0 ]]; then
        echo "  - Skipping GRUB theme ($grub_dir)"
        return 0
    fi

    local grub_config="/etc/default/grub"
    local theme_txt="$grub_dir/themes/$grub_theme_name/theme.txt"

    if [[ ! -f "$theme_txt" ]]; then
        echo "  - Skipping GRUB theme (theme.txt not found at $theme_txt)"
        return 0
    fi

    if [[ ! -f "$grub_config.bak" ]]; then
        sudo cp "$grub_config" "$grub_config.bak"
    fi

    if sudo grep -q "^GRUB_THEME=" "$grub_config"; then
        sudo sed -i "s|^GRUB_THEME=.*|GRUB_THEME=\"$theme_txt\"|" "$grub_config"
    else
        echo "GRUB_THEME=\"$theme_txt\"" | sudo tee -a "$grub_config" >/dev/null
    fi

    echo "GRUB: Set theme to $grub_theme_name"

    if [[ -x "$(command -v update-grub)" ]]; then
        sudo update-grub 2>&1
    elif [[ -x "$(command -v grub2-mkconfig)" ]]; then
        sudo grub2-mkconfig -o "$grub_dir/grub.cfg" 2>&1
    elif [[ -x "$(command -v grub-mkconfig)" ]]; then
        sudo grub-mkconfig -o "$grub_dir/grub.cfg" 2>&1
    else
        echo "  - Warning: Unable to update GRUB configuration automatically"
    fi
}

set_plymouth_theme() {
    local theme_name="$1"
    local plymouth_conf="$THEME_BASE_DIR/$theme_name/plymouthd.conf"

    [[ -f "$plymouth_conf" ]] || { echo "  - Skipping Plymouth (no plymouthd.conf in $theme_name)"; return 0; }
    command -v plymouth-set-default-theme >/dev/null || { echo "  - Skipping Plymouth (plymouth-set-default-theme not installed)"; return 0; }

    local plymouth_theme
    plymouth_theme=$(awk -F= '/^[[:space:]]*Theme[[:space:]]*=/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}' "$plymouth_conf")
    [[ -n "$plymouth_theme" ]] || { echo "  - Skipping Plymouth (no Theme= in $plymouth_conf)"; return 0; }

    if [[ ! -d "/usr/share/plymouth/themes/$plymouth_theme" ]]; then
        echo "  - Skipping Plymouth ($plymouth_theme not installed under /usr/share/plymouth/themes)"
        return 0
    fi

    sudo plymouth-set-default-theme -R "$plymouth_theme" && echo "Plymouth: Set theme to $plymouth_theme (initramfs rebuilt)"
}

reload_dwm() {
    xrdb merge "$HOME/.Xresources"
    xdotool key --window 0 alt+shift+s
}

reload_st() {
    pgrep st >/dev/null && pkill -USR1 st
}

reload_tabbed() {
    pgrep tabbed >/dev/null && pkill -USR1 tabbed
}

reload_xsettingsd() {
    killall xsettingsd 2>/dev/null
    xsettingsd &!
}

reload_zsh() {
    pgrep zsh >/dev/null && pkill -USR1 -u "$(id -u)" zsh
}

reload_tmux() {
    local sock_dir="${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)"
    [[ -d "$sock_dir" ]] || return 0

    local colors_conf="$HOME/.config/tmux/colors.conf"
    local theme_conf="$HOME/.config/tmux/theme.conf"

    local sock count=0
    for sock in "$sock_dir"/*(=N); do
        tmux -S "$sock" list-sessions >/dev/null 2>&1 || continue
        
        # 1. Source the new colors
        tmux -S "$sock" source-file "$colors_conf" 2>/dev/null
        
        # 2. Source the theme file so all `set -gF` commands re-evaluate with new colors
        if tmux -S "$sock" source-file "$theme_conf" 2>/dev/null; then
            # Force every attached client to redraw status + panes
            local clients
            clients=$(tmux -S "$sock" list-clients -F '#{client_tty}' 2>/dev/null)
            if [[ -n "$clients" ]]; then
                while IFS= read -r tty; do
                    [[ -z "$tty" ]] && continue
                    tmux -S "$sock" refresh-client -t "$tty" -S 2>/dev/null
                    tmux -S "$sock" refresh-client -t "$tty" 2>/dev/null
                done <<< "$clients"
            fi
            ((count++))
            echo "Tmux: Reloaded ${sock:t}"
        fi
    done
    (( count == 0 )) && echo "Tmux: No live sockets found"
}

update_atuin() {
    local theme_name="$1"
    local theme_src="$THEME_BASE_DIR/$theme_name/atuin.toml"
    local atuin_themes_dir="$HOME/.atuin/themes"
    local atuin_config="$HOME/.config/atuin/config.toml"
    local atuin_theme_link="$atuin_themes_dir/$theme_name.toml"

    if [[ ! -f "$theme_src" ]]; then
        echo "  - Skipping Atuin theme (atuin.toml not found in $theme_name)"
        return 0
    fi

    mkdir -p "$atuin_themes_dir"
    rm -rf "$atuin_theme_link"
    ln -s "$theme_src" "$atuin_theme_link"

    [[ -f "$atuin_config" ]] || touch "$atuin_config"

    if grep -q '^\[theme\]' "$atuin_config"; then
        if awk '/^\[theme\]/{f=1;next} /^\[/{f=0} f && /^name[[:space:]]*=/{found=1} END{exit !found}' "$atuin_config"; then
            awk -v name="$theme_name" '
                /^\[theme\]/ { in_theme=1; print; next }
                in_theme && /^\[/ { in_theme=0 }
                in_theme && /^name[[:space:]]*=/ { print "name = \"" name "\""; next }
                { print }
            ' "$atuin_config" > "$atuin_config.tmp" && mv "$atuin_config.tmp" "$atuin_config"
        else
            awk -v name="$theme_name" '
                /^\[theme\]/ { print; print "name = \"" name "\""; next }
                { print }
            ' "$atuin_config" > "$atuin_config.tmp" && mv "$atuin_config.tmp" "$atuin_config"
        fi
    else
        printf '\n[theme]\nname = "%s"\n' "$theme_name" >> "$atuin_config"
    fi

    echo "Atuin: Theme set to $theme_name"
}

update_nvim() {
    local theme_name="$1"
    local colorscheme=$(cat "$THEME_BASE_DIR/$theme_name/nvimtheme" 2>/dev/null || echo "ultraviolence")

    find "${TMPDIR:-/tmp}" -name "nvim-${USER}-*" -type s -print0 2>/dev/null |
        xargs -0 -I{} nvim --server {} --remote-send "<Esc>:colorscheme $colorscheme<CR>"
    
    sleep 1
    
    find "${TMPDIR:-/tmp}" -name "nvim-${USER}-*" -type s -print0 2>/dev/null |
        xargs -0 -I{} nvim --server {} --remote-send '<Esc>:Lazy reload lualine.nvim<CR>'
}

yazi-restart() {
    if pgrep -x yazi >/dev/null; then
        local pids=($(pgrep -x yazi))
        local restarted=0

        for pid in "${pids[@]}"; do
            local current_pid=$pid
            local wid=""

            while [[ $current_pid -gt 1 && -z "$wid" ]]; do
                wid=$(xdotool search --all --pid $current_pid 2>/dev/null | head -1)

                if [[ -n "$wid" ]]; then
                    break
                fi

                current_pid=$(ps -o ppid= -p $current_pid 2>/dev/null | tr -d ' ')
                [[ -z "$current_pid" ]] && break
            done

            kill $pid

            if [[ -n "$wid" ]]; then
                printf "Restarting yazi in window %s (found via PID %s)\\\\n" "$wid" "$current_pid"

                xdotool windowactivate "$wid"
                sleep 0.1
                xdotool type --window "$wid" "yazi"
                xdotool key --window "$wid" Return
                ((restarted++))
            else
                printf "Could not find window for yazi PID %s\\\\n" "$pid"
            fi
        done

        printf "Restarted yazi in %d window(s)\\\\n" "$restarted"
    fi
}

set_background() {
    killall screenweaver 2>/dev/null || true
    set_background.sh "$HOME/.backgrounds"
}

set_theme() {
    local theme_name="$1"
    local theme_dir="$THEME_BASE_DIR/$theme_name"

    if [[ ! -d "$theme_dir" ]]; then
        echo "Error: Theme '$theme_name' does not exist"
        return 1
    fi

    echo "$theme_name" > "$THEME_FILE"
    flip_all_configs "$theme_name"
    flip_system_configs "$theme_name"
    xrdb merge "$HOME/.Xresources"
    set_grub_theme "$theme_name"
    set_plymouth_theme "$theme_name"
    set_background
    reload_st
    reload_tabbed
    update_nvim "$theme_name"
    update_atuin "$theme_name"
    reload_xsettingsd
    reload_zsh
    reload_tmux
    killall dunst 2>/dev/null
    yazi-restart
    reload_dwm

    echo "${(C)theme_name} theme activated!"
}

list_themes() {
    local themes=($(get_available_themes))
    if [[ ${#themes[@]} -eq 0 ]]; then
        echo "No themes found in $THEME_BASE_DIR"
        return 1
    fi

    for theme in "${themes[@]}"; do
        if [[ "$theme" == "$DWM_THEME" ]]; then
            echo "$theme (current)"
        else
            echo "$theme"
        fi
    done
}

case "${1:-}" in
    "list")
        list_themes
        ;;
    "")
        next_theme=$(get_next_theme "$DWM_THEME")
        set_theme "$next_theme"
        ;;
    *)
        set_theme "$1"
        ;;
esac
