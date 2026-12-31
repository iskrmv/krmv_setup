#!/usr/bin/env python3
"""The heaviest programs, for the CPU and RAM popups of the bar.
  procs.py list cpu|mem    JSON: [{"id","name","value","can"}, ...] the five heaviest, all windows and helpers of one app counted together
  procs.py end <id>        ask all processes of that program to close; whatever is still there after 3 seconds is stopped
Only your own programs can be ended, and never the desktop itself."""
import glob, json, os, re, signal, sys, time

UID = os.getuid()
TICK = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
CPUS = os.cpu_count() or 1
# without these the session breaks
KEEP = {"hyprland", "start-hyprland", "qs", "quickshell", ".quickshell-wrapped", "systemd", "(sd-pam)", "dbus-broker", "dbus-broker-launch", "dbus-daemon",
        "pipewire", "pipewire-pulse", "wireplumber", "xwayland", "xdg-desktop-portal", "xdg-document-portal", "xdg-permission-store",
        "hypridle", "hyprlock", "hyprpolkitagent", "sddm", "sddm-helper", "login", "networkmanager", "upowerd", "polkitd", "python3-procs"}
NICE = {"telegram-desktop": "Telegram", "steamwebhelper": "Steam", "steam": "Steam", "chrome": "Chrome", "chromium": "Chromium", "firefox": "Firefox",
        "brave": "Brave", "discord": "Discord", "code": "VS Code", "zen": "Zen", "kitty": "Kitty", "nvim": "Neovim", "mpv": "mpv", "btop": "btop",
        "hyprland": "Hyprland", "qs": "Quickshell", "quickshell": "Quickshell", "xwayland": "XWayland"}
HELPER = re.compile(r"[-_ ]?(bin|wrapped|content|webhelper|helper|gpu-process|renderer|wrapper)$")


def read(pid, name):
    with open(f"/proc/{pid}/{name}", "rb") as f:
        return f.read()


def program(pid):
    """The name of the program: the file that runs, or the script when an interpreter runs it."""
    comm = read(pid, "comm").decode(errors="replace").strip()
    argv = [a.decode(errors="replace") for a in read(pid, "cmdline").split(b"\0") if a]
    if not argv:
        return None                                      # a kernel thread
    exe = ""
    try:
        exe = os.path.basename(os.readlink(f"/proc/{pid}/exe")).removesuffix(" (deleted)")
    except OSError:
        pass
    name = exe or comm
    if re.fullmatch(r"(python|node|ruby|perl|bash|sh|dash|zsh|electron)[\d.]*", name) and len(argv) > 1:
        script = "" if argv[1] in ("-c", "-lc", "-ic", "-m") else next((a for a in argv[1:] if not a.startswith("-")), "")
        name = os.path.basename(script) or name
        if script.endswith(".asar"):
            name = os.path.basename(os.path.dirname(script)) or name
    if name.startswith(("wine", "wine64")) and argv:
        name = argv[0].replace("\\", "/").rsplit("/", 1)[-1] or name
    low = name.lower()
    if low.startswith("."):
        low = low[1:]
    short = HELPER.sub("", low)
    return short if len(short) > 1 else low


def snapshot():
    out = {}
    for path in glob.glob("/proc/[0-9]*"):
        pid = path[6:]
        try:
            stat = read(pid, "stat").decode(errors="replace").rsplit(")", 1)[1].split()
            out[pid] = (int(stat[11]) + int(stat[12]), stat[19])          # CPU time used, start time (a pid can be used again)
        except (OSError, IndexError, ValueError):
            pass
    return out


def groups():
    found = {}
    for path in glob.glob("/proc/[0-9]*"):
        pid = path[6:]
        if pid == str(os.getpid()):
            continue
        try:
            name = program(pid)
            if name:
                found.setdefault(name, []).append((pid, os.stat(path).st_uid))
        except OSError:
            pass
    return found


def allowed(name, members):
    return name not in KEEP and all(uid == UID for _, uid in members) and UID != 0


def listing(kind):
    use = {}
    if kind == "cpu":
        first = snapshot(); t = time.monotonic(); time.sleep(0.7)
        last = snapshot(); passed = time.monotonic() - t
        for pid, (used, born) in last.items():
            if pid in first and first[pid][1] == born:
                use[pid] = (used - first[pid][0]) / TICK / passed / CPUS * 100
    else:
        for path in glob.glob("/proc/[0-9]*"):
            pid = path[6:]
            try:
                f = read(pid, "statm").split()
                use[pid] = (int(f[1]) - int(f[2])) * PAGE        # without the parts that are shared with other programs
            except (OSError, IndexError):
                pass
    rows = []
    for name, members in groups().items():
        rows.append((sum(use.get(p, 0) for p, _ in members), name, members))
    rows.sort(key=lambda r: -r[0])
    out = []
    for value, name, members in rows[:5]:
        if kind == "cpu":
            text = f"{value:.0f}%" if value >= 9.95 else f"{value:.1f}%"
        else:
            text = f"{value / 2**30:.1f} GB" if value >= 2**30 else f"{value / 2**20:.0f} MB"
        nice = NICE.get(name) or (name if any(c in name for c in ".") else name[:1].upper() + name[1:])
        out.append({"id": name, "name": nice, "value": text, "can": allowed(name, members)})
    print(json.dumps(out))


def end(name):
    members = groups().get(name, [])
    if not members or not allowed(name, members):
        return 1
    born = snapshot()
    for pid, _ in members:
        try:
            os.kill(int(pid), signal.SIGTERM)
        except OSError:
            pass
    time.sleep(3)
    now = snapshot()
    for pid, _ in members:
        if pid in now and now[pid][1] == born.get(pid, (0, None))[1]:
            try:
                os.kill(int(pid), signal.SIGKILL)
            except OSError:
                pass
    return 0


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["list"] and a[1:] in (["cpu"], ["mem"]):
        listing(a[1])
    elif a[:1] == ["end"] and len(a) == 2:
        sys.exit(end(a[1]))
    else:
        print(__doc__)
        sys.exit(1)
