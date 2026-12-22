#!/usr/bin/env python3
"""Flip system and user theme by swapping symlinks and reloading live apps.

Reads a per-theme manifest at <theme_dir>/theme.toml. Mirrors the behavior of
change_theme.sh but with atomic symlink swaps, structured config, and a dry-run
flag. Run with no args to cycle to the next theme, `list` to list, or a theme
name to switch to it.
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import tomllib
from dataclasses import dataclass
from pathlib import Path

HOME = Path.home()
THEME_FILE = HOME / ".config" / "current_theme"
THEME_BASE_DIR = HOME / ".local" / "share" / "themes"
DEFAULT_THEME = "ultraviolence"


@dataclass
class Manifest:
    name: str
    grub_theme: str | None
    nvim_colorscheme: str | None
    plymouth_theme: str | None
    user_links: dict[str, str]
    system_links: dict[str, str]
    theme_dir: Path

    @classmethod
    def load(cls, theme_dir: Path) -> "Manifest":
        with (theme_dir / "theme.toml").open("rb") as f:
            data = tomllib.load(f)
        return cls(
            name=data["name"],
            grub_theme=data.get("grub_theme"),
            nvim_colorscheme=data.get("nvim_colorscheme"),
            plymouth_theme=data.get("plymouth_theme"),
            user_links=data.get("user_links", {}),
            system_links=data.get("system_links", {}),
            theme_dir=theme_dir,
        )


class Runner:
    def __init__(self, dry_run: bool):
        self.dry_run = dry_run

    def say(self, msg: str) -> None:
        print(msg)

    def run(self, cmd: list[str], *, check: bool = False, capture: bool = False,
            quiet: bool = False) -> subprocess.CompletedProcess | None:
        if self.dry_run:
            self.say(f"  [dry-run] {' '.join(cmd)}")
            return None
        return subprocess.run(
            cmd,
            check=check,
            text=True,
            capture_output=capture,
            stdout=subprocess.DEVNULL if quiet and not capture else None,
            stderr=subprocess.DEVNULL if quiet and not capture else None,
        )

    def atomic_symlink(self, target: Path, link: Path, *, sudo: bool = False) -> bool:
        if not target.exists():
            self.say(f"  - Skipping {link} (source {target} missing)")
            return False
        if self.dry_run:
            self.say(f"  [dry-run] ln -sfn {target} {link}")
            return True
        parent = link.parent
        tmp = parent / f".{link.name}.tmp-{os.getpid()}"
        try:
            if sudo:
                subprocess.run(["sudo", "mkdir", "-p", str(parent)], check=True)
                subprocess.run(["sudo", "ln", "-sfn", str(target), str(tmp)], check=True)
                subprocess.run(["sudo", "mv", "-Tf", str(tmp), str(link)], check=True)
            else:
                parent.mkdir(parents=True, exist_ok=True)
                if tmp.is_symlink() or tmp.exists():
                    tmp.unlink()
                tmp.symlink_to(target)
                os.replace(tmp, link)
        except subprocess.CalledProcessError as e:
            self.say(f"  ! Failed to link {link} -> {target}: {e}")
            return False
        self.say(f"Flipped {link.name}")
        return True


def available_themes() -> list[str]:
    if not THEME_BASE_DIR.is_dir():
        return []
    return sorted(
        p.name for p in THEME_BASE_DIR.iterdir()
        if p.is_dir() and (p / "theme.toml").is_file()
    )


def current_theme() -> str:
    try:
        return THEME_FILE.read_text().strip() or DEFAULT_THEME
    except FileNotFoundError:
        return DEFAULT_THEME


def next_theme(current: str) -> str:
    themes = available_themes()
    if not themes:
        return DEFAULT_THEME
    if current not in themes:
        return themes[0]
    return themes[(themes.index(current) + 1) % len(themes)]


def flip_user_links(r: Runner, m: Manifest) -> None:
    for src, rel_dst in m.user_links.items():
        r.atomic_symlink(m.theme_dir / src, HOME / rel_dst)


def flip_system_links(r: Runner, m: Manifest) -> None:
    for src, abs_dst in m.system_links.items():
        r.atomic_symlink(m.theme_dir / src, Path(abs_dst), sudo=True)


def get_grub_dir() -> Path | None:
    has_grub2 = shutil.which("grub2-mkconfig") and Path("/boot/grub2").is_dir()
    has_grub = shutil.which("grub-mkconfig") and Path("/boot/grub").is_dir()
    if has_grub2 and has_grub:
        print("  - Skipping GRUB (both grub and grub2 detected)")
        return None
    if has_grub2:
        return Path("/boot/grub2")
    if has_grub:
        return Path("/boot/grub")
    print("  - Skipping GRUB (no grub directory found)")
    return None


def set_grub_theme(r: Runner, m: Manifest) -> None:
    if not m.grub_theme:
        r.say("  - Skipping GRUB (no grub_theme in manifest)")
        return
    grub_dir = get_grub_dir()
    if grub_dir is None:
        return
    theme_txt = grub_dir / "themes" / m.grub_theme / "theme.txt"
    if not theme_txt.is_file():
        r.say(f"  - Skipping GRUB ({theme_txt} missing)")
        return
    grub_cfg = Path("/etc/default/grub")
    bak = grub_cfg.with_suffix(".bak")
    if not bak.exists():
        r.run(["sudo", "cp", str(grub_cfg), str(bak)], check=True)

    current = grub_cfg.read_text() if grub_cfg.exists() else ""
    new_line = f'GRUB_THEME="{theme_txt}"'
    if re.search(r"^GRUB_THEME=", current, flags=re.M):
        new_content = re.sub(r"^GRUB_THEME=.*$", new_line, current, flags=re.M)
    else:
        new_content = current.rstrip() + "\n" + new_line + "\n"
    if r.dry_run:
        r.say(f"  [dry-run] write GRUB_THEME={theme_txt} to {grub_cfg}")
    else:
        tmp = Path(f"/tmp/grub-{os.getpid()}")
        tmp.write_text(new_content)
        subprocess.run(["sudo", "mv", "-f", str(tmp), str(grub_cfg)], check=True)
    r.say(f"GRUB: Set theme to {m.grub_theme}")

    for cmd in (["update-grub"], ["grub2-mkconfig", "-o", str(grub_dir / "grub.cfg")],
                ["grub-mkconfig", "-o", str(grub_dir / "grub.cfg")]):
        if shutil.which(cmd[0]):
            r.run(["sudo", *cmd])
            return
    r.say("  - Warning: no grub-mkconfig/update-grub found")


def set_plymouth_theme(r: Runner, m: Manifest) -> None:
    if not m.plymouth_theme:
        r.say("  - Skipping Plymouth (no plymouth_theme in manifest)")
        return
    if not shutil.which("plymouth-set-default-theme"):
        r.say("  - Skipping Plymouth (plymouth-set-default-theme not installed)")
        return
    if not Path(f"/usr/share/plymouth/themes/{m.plymouth_theme}").is_dir():
        r.say(f"  - Skipping Plymouth ({m.plymouth_theme} not installed)")
        return
    r.run(["sudo", "plymouth-set-default-theme", "-R", m.plymouth_theme])
    r.say(f"Plymouth: Set theme to {m.plymouth_theme} (initramfs rebuilt)")


def signal_processes(name: str, sig: int) -> None:
    try:
        out = subprocess.check_output(["pgrep", "-x", name], text=True)
    except subprocess.CalledProcessError:
        return
    for line in out.splitlines():
        try:
            os.kill(int(line.strip()), sig)
        except (OSError, ValueError):
            pass


def reload_st(r: Runner) -> None:
    if r.dry_run:
        r.say("  [dry-run] pkill -USR1 st"); return
    signal_processes("st", signal.SIGUSR1)


def reload_tabbed(r: Runner) -> None:
    if r.dry_run:
        r.say("  [dry-run] pkill -USR1 tabbed"); return
    signal_processes("tabbed", signal.SIGUSR1)


def reload_zsh(r: Runner) -> None:
    if r.dry_run:
        r.say(f"  [dry-run] pkill -USR1 -u {os.getuid()} zsh"); return
    try:
        out = subprocess.check_output(
            ["pgrep", "-x", "-u", str(os.getuid()), "zsh"], text=True)
    except subprocess.CalledProcessError:
        return
    for line in out.splitlines():
        try:
            os.kill(int(line.strip()), signal.SIGUSR1)
        except (OSError, ValueError):
            pass


def reload_xsettingsd(r: Runner) -> None:
    r.run(["killall", "xsettingsd"], quiet=True)
    if not r.dry_run:
        subprocess.Popen(["xsettingsd"], start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def reload_dwm(r: Runner) -> None:
    r.run(["xrdb", "merge", str(HOME / ".Xresources")])
    r.run(["xdotool", "key", "--window", "0", "alt+shift+s"])


def reload_tmux(r: Runner) -> None:
    sock_dir = Path(os.environ.get("TMUX_TMPDIR", "/tmp")) / f"tmux-{os.getuid()}"
    if not sock_dir.is_dir():
        return
    colors_conf = HOME / ".config" / "tmux" / "colors.conf"
    theme_conf = HOME / ".config" / "tmux" / "theme.conf"
    count = 0
    for sock in sock_dir.iterdir():
        if not sock.is_socket():
            continue
        if subprocess.run(["tmux", "-S", str(sock), "list-sessions"],
                          capture_output=True).returncode != 0:
            continue
        r.run(["tmux", "-S", str(sock), "source-file", str(colors_conf)], quiet=True)
        r.run(["tmux", "-S", str(sock), "source-file", str(theme_conf)], quiet=True)
        if not r.dry_run:
            clients = subprocess.run(
                ["tmux", "-S", str(sock), "list-clients", "-F", "#{client_tty}"],
                capture_output=True, text=True,
            ).stdout.splitlines()
            for tty in clients:
                if tty:
                    subprocess.run(["tmux", "-S", str(sock), "refresh-client", "-t", tty, "-S"],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    subprocess.run(["tmux", "-S", str(sock), "refresh-client", "-t", tty],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        count += 1
        r.say(f"Tmux: Reloaded {sock.name}")
    if count == 0:
        r.say("Tmux: No live sockets found")


def update_nvim(r: Runner, m: Manifest) -> None:
    colorscheme = m.nvim_colorscheme or m.name
    tmpdir = Path(os.environ.get("TMPDIR", "/tmp"))
    user = os.environ.get("USER", "")
    if not user:
        return
    sockets = [s for s in tmpdir.glob(f"nvim-{user}-*") if s.is_socket()]
    if not sockets:
        return
    for s in sockets:
        r.run(["nvim", "--server", str(s), "--remote-send",
               f"<Esc>:colorscheme {colorscheme}<CR>"], quiet=True)
    if not r.dry_run:
        time.sleep(1)
    for s in sockets:
        r.run(["nvim", "--server", str(s), "--remote-send",
               "<Esc>:Lazy reload lualine.nvim<CR>"], quiet=True)


def update_atuin(r: Runner, m: Manifest) -> None:
    src = m.theme_dir / "atuin.toml"
    if not src.is_file():
        r.say(f"  - Skipping Atuin (no atuin.toml in {m.name})")
        return
    link = HOME / ".atuin" / "themes" / f"{m.name}.toml"
    r.atomic_symlink(src, link)

    config = HOME / ".config" / "atuin" / "config.toml"
    if r.dry_run:
        r.say(f"  [dry-run] set [theme].name = \"{m.name}\" in {config}")
        return
    config.parent.mkdir(parents=True, exist_ok=True)
    config.touch(exist_ok=True)

    lines = config.read_text().splitlines()
    out: list[str] = []
    in_theme = False
    saw_theme = False
    replaced = False
    for ln in lines:
        if re.match(r"^\[theme\]\s*$", ln):
            in_theme = True; saw_theme = True
            out.append(ln); continue
        if in_theme and ln.startswith("["):
            if not replaced:
                out.append(f'name = "{m.name}"'); replaced = True
            in_theme = False
        if in_theme and re.match(r"^name\s*=", ln):
            out.append(f'name = "{m.name}"'); replaced = True; continue
        out.append(ln)
    if in_theme and not replaced:
        out.append(f'name = "{m.name}"'); replaced = True
    if not saw_theme:
        out += ["", "[theme]", f'name = "{m.name}"']
    config.write_text("\n".join(out) + "\n")
    r.say(f"Atuin: Theme set to {m.name}")


def set_background(r: Runner) -> None:
    r.run(["killall", "screenweaver"], quiet=True)
    r.run(["set_background.sh", str(HOME / ".backgrounds")])


def restart_yazi(r: Runner) -> None:
    try:
        out = subprocess.check_output(["pgrep", "-x", "yazi"], text=True)
    except subprocess.CalledProcessError:
        return
    pids = [int(p) for p in out.split()]
    for pid in pids:
        cur = pid
        wid = ""
        while cur > 1 and not wid:
            try:
                wid = subprocess.check_output(
                    ["xdotool", "search", "--all", "--pid", str(cur)],
                    text=True, stderr=subprocess.DEVNULL,
                ).splitlines()[0]
            except (subprocess.CalledProcessError, IndexError):
                try:
                    cur = int(subprocess.check_output(
                        ["ps", "-o", "ppid=", "-p", str(cur)], text=True).strip())
                except (subprocess.CalledProcessError, ValueError):
                    break
        if r.dry_run:
            r.say(f"  [dry-run] restart yazi pid={pid} wid={wid or '?'}"); continue
        try:
            os.kill(pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        if wid:
            subprocess.run(["xdotool", "windowactivate", wid], check=False)
            time.sleep(0.1)
            subprocess.run(["xdotool", "type", "--window", wid, "yazi"], check=False)
            subprocess.run(["xdotool", "key", "--window", wid, "Return"], check=False)
            r.say(f"Restarted yazi in window {wid}")


def apply_theme(name: str, dry_run: bool) -> int:
    theme_dir = THEME_BASE_DIR / name
    if not theme_dir.is_dir():
        print(f"Error: theme '{name}' does not exist at {theme_dir}", file=sys.stderr)
        return 1
    if not (theme_dir / "theme.toml").is_file():
        print(f"Error: no manifest at {theme_dir / 'theme.toml'}", file=sys.stderr)
        return 1

    m = Manifest.load(theme_dir)
    r = Runner(dry_run=dry_run)

    if not dry_run:
        THEME_FILE.parent.mkdir(parents=True, exist_ok=True)
        THEME_FILE.write_text(name + "\n")

    flip_user_links(r, m)
    flip_system_links(r, m)
    r.run(["xrdb", "merge", str(HOME / ".Xresources")])
    set_grub_theme(r, m)
    set_plymouth_theme(r, m)
    set_background(r)
    reload_st(r)
    reload_tabbed(r)
    update_nvim(r, m)
    update_atuin(r, m)
    reload_xsettingsd(r)
    reload_zsh(r)
    reload_tmux(r)
    r.run(["killall", "dunst"], quiet=True)
    restart_yazi(r)
    reload_dwm(r)
    r.say(f"{name.capitalize()} theme activated!")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Flip themes across the stack.")
    ap.add_argument("target", nargs="?", help="theme name, or 'list', or omit to cycle")
    ap.add_argument("--dry-run", action="store_true", help="print actions without executing")
    args = ap.parse_args()

    if args.target == "list":
        cur = current_theme()
        for t in available_themes():
            print(f"{t} (current)" if t == cur else t)
        return 0

    target = args.target or next_theme(current_theme())
    return apply_theme(target, dry_run=args.dry_run)


if __name__ == "__main__":
    sys.exit(main())
