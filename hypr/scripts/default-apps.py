#!/usr/bin/env python3
# default-apps.py - the one place that decides which app opens what. Settings > Apps, yazi (Enter), SUPER + E / B and double clicks use it.
#   default-apps.py open <file or address>...   open with the default app (what yazi-open.sh and open-default.sh call)
#   default-apps.py launch <role>               start the default app of a role without a file (browser, files, editor ...)
#   default-apps.py which <file>...             show the type and the app, for looking into a problem
#   default-apps.py list                        JSON for Settings: the roles with the current app, and all installed apps
#   default-apps.py set <role> <app>            choose the app of a whole role; prints "list" again. <app> = its .desktop file, or
#                                               "cmd:<command>" / "term:<command>" for a program that is not in the app list
#   default-apps.py role-types <role> | mime-find <text>     JSON: file types, each with its app
#   default-apps.py mime-candidates <type> | mime-set <type> <app>
#   default-apps.py use-app <app>               make an app the default for everything it says it can open
#   default-apps.py reset                       back to the recommended apps
#   default-apps.py init                        install.sh and "list": fills in what has no default yet, never changes a choice
#
# The choices are kept in ~/.config/mimeapps.list, the file every Linux desktop uses, so browsers and other apps follow them too.
# Choosing an app for a role sets every file type of that role at once (also the ones with new or old names): the last choice wins.
# A terminal program (Neovim, yazi ...) gets a small launcher that opens it in your terminal, because other apps cannot do that.
import fcntl
import html
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import urllib.parse

HOME = os.path.expanduser("~")
STATE = os.environ.get("KRMV_STATE", HOME + "/.local/state/krmv-setup")
CONFIG = os.environ.get("XDG_CONFIG_HOME", HOME + "/.config")
DATA = os.environ.get("XDG_DATA_HOME", HOME + "/.local/share")
SCRIPTS = os.path.dirname(os.path.abspath(__file__))
data_dirs = [DATA] + [d for d in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if d]
for extra in (DATA + "/flatpak/exports/share", "/var/lib/flatpak/exports/share", "/usr/local/share", "/usr/share"):
    if extra not in data_dirs:
        data_dirs.append(extra)
MIME_DIRS = [os.environ["MIME_DIR"]] if "MIME_DIR" in os.environ else [d + "/mime" for d in data_dirs]
APP_DIRS = os.environ["APP_DIRS"].split() if "APP_DIRS" in os.environ else [d + "/applications" for d in data_dirs]
OFFICE = "application/vnd.openxmlformats-officedocument."
ODF = "application/vnd.oasis.opendocument."
# id, group, label, app categories that fit, the types that make up the role (the first one is what "current" shows)
WEB, TEXT, DOC, MEDIA, MORE = "Web and mail", "Files and text", "Office and reading", "Media", "Other"
ROLES = [
    ("browser", WEB, "Web browser", "WebBrowser", ["x-scheme-handler/https", "x-scheme-handler/http", "text/html", "application/xhtml+xml"]),
    ("mail", WEB, "Email", "Email", ["x-scheme-handler/mailto", "message/rfc822"]),
    ("calendar", WEB, "Calendar", "Calendar", ["text/calendar", "x-scheme-handler/webcal"]),
    ("torrent", WEB, "Torrents", "P2P", ["application/x-bittorrent", "x-scheme-handler/magnet"]),
    ("files", TEXT, "File manager", "FileManager", ["inode/directory"]),
    ("terminal", TEXT, "Terminal", "TerminalEmulator", []),
    ("editor", TEXT, "Text files", "TextEditor", ["text/plain", "text/markdown", "text/x-log", "application/x-subrip", "application/x-zerosize"]),
    ("code", TEXT, "Code", "TextEditor IDE", ["text/x-python", "application/x-shellscript", "application/json", "application/yaml",
                                              "application/toml", "application/xml", "text/javascript", "text/css", "text/x-csrc",
                                              "text/x-chdr", "text/x-c++src", "text/x-c++hdr", "text/x-csharp", "text/x-java", "text/x-kotlin",
                                              "text/rust", "text/x-go", "text/x-lua", "text/x-qml", "text/x-ruby", "application/x-php",
                                              "application/sql", "text/x-python3", "text/vnd.trolltech.linguist", "text/x-patch",
                                              "text/x-cmake", "text/x-makefile", "application/x-perl", "application/typescript"]),
    ("archive", TEXT, "Archives", "Archiving Compression", ["application/zip", "application/x-tar", "application/x-compressed-tar",
                                            "application/x-7z-compressed", "application/vnd.rar", "application/gzip",
                                            "application/x-xz-compressed-tar", "application/x-bzip2-compressed-tar",
                                            "application/x-zstd-compressed-tar", "application/zstd", "application/x-xz", "application/bzip2"]),
    ("documents", DOC, "Documents", "WordProcessor", [OFFICE + "wordprocessingml.document", "application/msword", ODF + "text", "application/rtf",
                                            "application/vnd.ms-word.document.macroEnabled.12", OFFICE + "wordprocessingml.template"]),
    ("sheets", DOC, "Spreadsheets", "Spreadsheet", [OFFICE + "spreadsheetml.sheet", "application/vnd.ms-excel", ODF + "spreadsheet", "text/csv",
                                             "application/vnd.ms-excel.sheet.macroEnabled.12", "application/vnd.ms-excel.sheet.binary.macroEnabled.12"]),
    ("slides", DOC, "Presentations", "Presentation", [OFFICE + "presentationml.presentation", "application/vnd.ms-powerpoint", ODF + "presentation",
                                                   OFFICE + "presentationml.slideshow"]),
    ("pdf", DOC, "PDF", "", ["application/pdf"]),
    ("ebook", DOC, "E-books and comics", "", ["application/epub+zip", "application/x-mobipocket-ebook", "application/x-fictionbook+xml", "image/vnd.djvu",
                                              "application/vnd.comicbook+zip", "application/vnd.comicbook-rar"]),
    ("image", MEDIA, "Images", "", ["image/png", "image/jpeg", "image/gif", "image/webp", "image/avif", "image/heif", "image/bmp", "image/tiff",
                               "image/jxl", "image/svg+xml", "image/vnd.microsoft.icon"]),
    ("design", MEDIA, "Photo editing", "RasterGraphics", ["image/vnd.adobe.photoshop", "image/x-xcf", "application/x-krita", "image/x-canon-cr2",
                                                          "image/x-canon-cr3", "image/x-nikon-nef", "image/x-sony-arw", "image/x-adobe-dng"]),
    ("video", MEDIA, "Video", "Player", ["video/mp4", "video/x-matroska", "video/webm", "video/vnd.avi", "video/quicktime", "video/mpeg", "video/ogg",
                               "video/x-flv", "video/3gpp", "video/x-ms-wmv", "video/mp2t"]),
    ("audio", MEDIA, "Music", "Player", ["audio/mpeg", "audio/flac", "audio/ogg", "audio/vnd.wave", "audio/mp4", "audio/x-opus+ogg", "audio/aac",
                               "audio/x-ms-wma", "audio/x-vorbis+ogg", "audio/x-mpegurl"]),
    ("model", MEDIA, "3D models", "3DGraphics", ["model/stl", "model/obj", "model/gltf-binary", "model/gltf+json", "model/3mf", "application/x-blender"]),
    ("font", MORE, "Fonts", "", ["font/ttf", "font/otf", "font/woff2", "font/woff", "font/collection"]),
    ("disk", MORE, "Disk images", "DiscBurning", ["application/vnd.efi.iso", "application/vnd.efi.img", "application/x-cd-image", "application/x-raw-disk-image"]),
    ("windows", MORE, "Windows programs", "", ["application/vnd.microsoft.portable-executable", "application/x-msi", "application/x-msdownload"]),
    ("android", MORE, "Android apps", "", ["application/vnd.android.package-archive"]),
]
# the endings people know, to show first
USUAL = {"." + e: i for i, e in enumerate((
    "html txt md log srt py sh json yaml yml toml xml js css c h cpp hpp cs java kt rs go lua qml rb php sql ts diff cmake pl eml ics torrent zip tar "
    "tar.gz 7z rar gz tar.xz tar.bz2 tar.zst zst xz bz2 docx doc odt rtf xlsx xls ods csv pptx ppt odp pdf epub mobi fb2 djvu cbz cbr png jpg jpeg "
    "gif webp avif heic bmp tif tiff jxl svg ico psd xcf kra cr2 cr3 nef arw dng mp4 mkv webm avi mov mpg mpeg ogv flv 3gp wmv mp3 flac ogg wav m4a "
    "opus aac wma m3u stl obj glb gltf 3mf blend ttf otf woff2 woff ttc iso img exe msi apk").split())}
LABEL = {r[0]: r[2] for r in ROLES}
TYPES = {r[0]: r[4] for r in ROLES}
FIRST_CHOICE = {"files": "yazi.desktop", "editor": "nvim.desktop", "code": "nvim.desktop", "android": "krmv-apk.desktop", "video": "mpv.desktop", "audio": "mpv.desktop",
                "image": "swayimg.desktop", "pdf": "org.pwmt.zathura.desktop"}


def notify(title, text=""):
    try:
        subprocess.run(["notify-send", "-a", "Default apps", title, text], check=False, timeout=5)
    except (OSError, subprocess.SubprocessError):
        pass


# ------------------------------------------------------------------ file types (the shared MIME database)
class Mime:
    def __init__(self):
        self.globs, self.alias, self.parents, self.names = [], {}, {}, set()
        for d in reversed(MIME_DIRS):
            for line in self.lines(d + "/globs2"):
                p = line.split(":")
                if len(p) >= 3 and p[0].isdigit():
                    self.globs.append((int(p[0]), p[2], p[1], "cs" in p[3:]))
            for line in self.lines(d + "/aliases"):
                p = line.split()
                if len(p) == 2:
                    self.alias[p[0]] = p[1]
            for line in self.lines(d + "/subclasses"):
                p = line.split()
                if len(p) == 2:
                    self.parents.setdefault(self.real(p[0]), []).append(self.real(p[1]))
            self.names.update(line for line in self.lines(d + "/types") if "/" in line)
        self.names.update(g[2] for g in self.globs)
        self.old = {}
        for a, m in self.alias.items():
            self.old.setdefault(m, []).append(a)
        self.exact, self.suffix, self.other = {}, {}, []
        for g in self.globs:
            pat = g[1]
            if not re.search(r"[*?\[]", pat):
                self.exact.setdefault(pat.lower(), []).append(g)
            elif pat.startswith("*") and not re.search(r"[*?\[]", pat[1:]):
                self.suffix.setdefault(pat[1:].lower(), []).append(g)
            else:
                self.other.append(g)

    @staticmethod
    def lines(path):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                return [x.strip() for x in f if x.strip() and x[0] != "#"]
        except OSError:
            return []

    def real(self, m):
        return self.alias.get(m, m)

    def all_names(self, m):
        """the type and every other name it has or had"""
        m = self.real(m)
        return [m] + self.old.get(m, [])

    def ancestors(self, m):
        out, todo = [], [self.real(m)]
        while todo:
            x = todo.pop(0)
            if x not in out:
                out.append(x)
                todo += self.parents.get(x, [])
        return out

    def by_name(self, name):
        """the types a file name can mean, the best first"""
        low, hits = name.lower(), []
        for w, pat, m, cs in self.exact.get(low, []):
            if not cs or pat == name:
                hits.append((w, 1000, m))
        for i in range(len(low)):
            for w, pat, m, cs in self.suffix.get(low[i:], []):
                if not cs or name.endswith(pat[1:]):
                    hits.append((w, len(pat), m))
        if not hits:
            return []
        best = max((w, n) for w, n, _ in hits)
        return list(dict.fromkeys(m for w, n, m in hits if (w, n) == best))

    def of_file(self, path):
        if os.path.isdir(path):
            return "inode/directory"
        names = self.by_name(os.path.basename(path))
        if len(names) == 1:
            return self.real(names[0])
        if re.search(r"/(Phone|gvfs)(/|$)", path):            # a phone answers slowly: only the name counts there
            return self.real(names[0]) if names else "application/octet-stream"
        try:                                                  # no ending, or one with two meanings (.ts): look inside
            m = subprocess.run(["file", "-bL", "--mime-type", "--", path], capture_output=True, text=True, timeout=5, check=False).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            m = ""
        m = self.real(m) if re.fullmatch(r"[\w.+-]+/[\w.+-]+", m) else ""
        if m == "inode/x-empty":
            m = "application/x-zerosize"
        if names:
            same = [n for n in names if self.real(n) == m] or [n for n in names if m.startswith("text/") and self.is_text(n)]
            return self.real((same or names)[0])
        return m or "application/octet-stream"

    def endings(self, m, most=3):
        """.png, .jpg ... of a type"""
        m = self.real(m)
        found = sorted(((-w, i, p[1:]) for i, (w, p, t, _) in enumerate(self.globs)
                        if self.real(t) == m and re.fullmatch(r"\*\.[A-Za-z0-9.+-]+", p)),
                       key=lambda x: (x[2].lower() not in USUAL, USUAL.get(x[2].lower(), 0), x[0], x[1]))
        return list(dict.fromkeys(e.lower() for _, _, e in found))[:most]

    def describe(self, m):
        m = self.real(m)
        for d in MIME_DIRS:
            for line in self.lines(d + "/" + m + ".xml"):
                got = re.fullmatch(r"<comment>(.*)</comment>", line)
                if got:
                    return html.unescape(got.group(1))
        return m

    def is_text(self, m):
        m = self.real(m)
        return m.startswith("text/") or "text/plain" in self.ancestors(m)


# ------------------------------------------------------------------ installed apps
class App:
    def __init__(self, ident, path):
        self.id, self.path, self.e = ident, path, {}
        inside = False
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.rstrip("\n")
                if line.startswith("["):
                    inside = line == "[Desktop Entry]"
                elif inside and "=" in line and not line.startswith("#"):
                    k, v = line.split("=", 1)
                    self.e.setdefault(k.strip(), v.strip())
        self.name = self.e.get("Name", ident[:-8])
        self.mimes = [m for m in self.e.get("MimeType", "").split(";") if m]
        self.hidden = self.e.get("NoDisplay") == "true" or self.e.get("Hidden") == "true"
        self.cats = set(self.e.get("Categories", "").split(";"))
        self.browser = "WebBrowser" in self.cats
        self.icon = self.e.get("Icon", "")
        self.own = ident.startswith("krmv-term-")              # our launcher for a terminal program: it stands for the real app
        self.terminal = self.e.get("Terminal") == "true"
        self.twin = False
        self.ok = self.e.get("Type", "Application") == "Application" and self.e.get("Hidden") != "true" and "Exec" in self.e


    def program(self):
        """the name of the program that is started"""
        try:
            words = shlex.split(self.e.get("Exec", ""))
        except ValueError:
            words = []
        while words and (words[0] == "env" or "=" in words[0]):
            words.pop(0)
        return os.path.basename(words[0]) if words else ""


class Apps:
    def __init__(self, mime):
        self.mime, self.all, self.lists = mime, {}, []
        for d in APP_DIRS:
            for root, _, files in os.walk(d):
                for f in sorted(files):
                    if f.endswith(".desktop"):
                        ident = os.path.relpath(os.path.join(root, f), d).replace("/", "-")
                        if ident not in self.all:
                            try:
                                self.all[ident] = App(ident, os.path.join(root, f))
                            except OSError:
                                pass
        self.all = {k: a for k, a in self.all.items() if a.ok}
        # Many apps hide the entry that knows the file types (zathura, okular ...) next to a visible one without them: they belong together.
        # A hidden app without a visible twin (swayimg, feh) can still be chosen for what it opens.
        seen = {(a.name, a.program()): a for a in self.all.values() if not a.hidden}
        for a in self.all.values():
            twin = seen.get((a.name, a.program())) if a.hidden and not a.own else None
            if twin:
                twin.mimes += [m for m in a.mimes if m not in twin.mimes]
                a.twin = True
        self.user_file = os.path.realpath(CONFIG + "/mimeapps.list")
        self.load()

    # ---- the choices, the most important file first
    def load(self):
        desk = [d.lower() for d in os.environ.get("XDG_CURRENT_DESKTOP", "Hyprland").split(":") if d]
        dirs = [CONFIG] + os.environ.get("XDG_CONFIG_DIRS", "/etc/xdg").split(":") + APP_DIRS
        self.lists = []
        for d in dirs:
            for n in [x + "-mimeapps.list" for x in desk] + ["mimeapps.list"]:
                got = {}
                section = ""
                for line in Mime.lines(d + "/" + n):
                    if line.startswith("["):
                        section = line
                    elif section == "[Default Applications]" and "=" in line:
                        k, v = line.split("=", 1)
                        got[k.strip()] = [x.strip() for x in v.split(";") if x.strip()]
                if got:
                    self.lists.append(got)

    def chosen(self, m):
        """the app that was chosen for exactly this type (under any of its names)"""
        for got in self.lists:
            for n in self.mime.all_names(m):
                for ident in got.get(n, []):
                    if ident in self.all:
                        return self.all[ident]
        return None

    def declaring(self, types, browsers=False):
        """apps that say they open one of these types, the one that knows most of them first"""
        want = {n for m in types for n in self.mime.all_names(m)}
        out = [(len(want.intersection(a.mimes)), a) for a in self.all.values()
               if not a.own and not a.twin and (browsers or not a.browser)]
        return [a for n, a in sorted((x for x in out if x[0]), key=lambda x: (-x[0], x[1].hidden, x[1].name.lower()))]

    # ---- roles
    def role_of(self, m):
        m = self.mime.real(m)
        for ident, _, _, _, types in ROLES:
            if m in map(self.mime.real, types):
                return ident
        kind = m.split("/")[0]
        if kind in ("image", "video", "audio"):
            return kind
        if kind == "text" or (kind == "application" and "vnd." not in m and self.mime.is_text(m)):
            return "editor"
        return None

    def role_types(self, role, app=None):
        """every type a role sets: its own ones, and for media and text all others of the kind that the app knows"""
        types = [self.mime.real(m) for m in TYPES[role]]
        if role in ("editor", "image", "video", "audio"):
            known = {self.mime.real(m) for m in app.mimes} if app else set()
            types += [m for m in sorted({self.mime.real(n) for n in self.mime.names})
                      if m not in types and self.role_of(m) == role and (role == "editor" or m in known)]
        return types

    def role_app(self, role):
        types = TYPES[role]
        return (self.chosen(types[0]) or next(iter(self.declaring(types, role == "browser")), None)) if types else None

    # ---- which app opens this type?
    def resolve(self, m):
        app = self.chosen(m)
        if app:
            return app
        role = self.role_of(m)
        app = self.role_app(role) if role else None
        if role == "code" and not self.chosen(TYPES["code"][0]):
            app = self.role_app("editor") or app              # code opens in the text editor until it gets its own app
        others = self.declaring([m], role == "browser")
        if app and (role in ("editor", "code") or not others or app in others):
            return app
        if others:
            return others[0]
        for parent in self.mime.ancestors(m)[1:]:             # a docm is a docx, an svg is an xml ...
            if parent in CONTAINERS:                          # ... but nobody wants a presentation in the archive program
                continue
            app = self.chosen(parent) or next(iter(self.declaring([parent])), None)
            if app:
                return app
        return app or next(iter(self.declaring([m], True)), None)            # at last a browser, if it can show it

    # ---- saving
    def launcher_for(self, app):
        """a terminal program: a launcher that opens it in the chosen terminal"""
        if not app.terminal:
            return app.id
        ident = "krmv-term-" + app.id
        path = DATA + "/applications/" + ident
        cmd = " ".join(shlex.quote(x) for x in command(app, [])[0])
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write("[Desktop Entry]\nType=Application\nName=%s\nExec=sh %s/run-in-terminal.sh %s %%F\nTerminal=false\nNoDisplay=true\nMimeType=%s;\n"
                    % (app.name, SCRIPTS, cmd, ";".join(app.mimes)))
        self.all[ident] = App(ident, path)
        return ident

    def save(self, choices, forget=()):
        """{type: app id} -> mimeapps.list, everything in one go, other lines stay as they are"""
        os.makedirs(CONFIG, exist_ok=True)
        os.makedirs(STATE, exist_ok=True)
        with open(STATE + "/default-apps.lock", "w", encoding="utf-8") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            drop = {n for m in list(choices) + list(forget) for n in self.mime.all_names(m)}
            new = {n: a for m, a in choices.items() for n in ([m] + [o for o in self.mime.all_names(m) if o in COMMON_OLD])}
            for path in [self.user_file] + [os.path.realpath(CONFIG + "/" + d.lower() + "-mimeapps.list")
                                            for d in os.environ.get("XDG_CURRENT_DESKTOP", "Hyprland").split(":") if d]:
                own = path == self.user_file
                if not own and not os.path.exists(path):
                    continue
                self.rewrite(path, drop, new if own else {})
        self.load()

    @staticmethod
    def rewrite(path, drop, new):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                lines = f.read().split("\n")
        except FileNotFoundError:
            lines = []
        out, section, done = [], "", False
        added = ["%s=%s" % kv for kv in sorted(new.items())]
        for line in lines:
            if line.startswith("["):
                section = line.strip()
                out.append(line)
                if section == "[Default Applications]" and not done:
                    out += added
                    done = True
                continue
            key = line.split("=", 1)[0].strip()
            if section == "[Default Applications]" and key in drop:
                continue
            if section == "[Removed Associations]" and key in new:      # "never use this app for it" would win over the choice
                left = [x for x in line.split("=", 1)[1].split(";") if x and x != new[key]]
                if left:
                    out.append(key + "=" + ";".join(left) + ";")
                continue
            out.append(line)
        while out and out[-1] == "":
            out.pop()
        if not done and added:
            out += ([""] if out else []) + ["[Default Applications]"] + added
        tmp = path + ".krmv-new"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write("\n".join(out) + "\n")
        os.replace(tmp, path)

    def set_role(self, role, ident):
        app = self.all[ident]
        name = self.launcher_for(app)
        todo = {m: name for m in self.role_types(role, app)}
        if role == "editor":                                  # code follows the text editor as long as both were the same app
            old, code = self.chosen(TYPES["editor"][0]), self.chosen(TYPES["code"][0])
            if not code or (old and base_id(code) == base_id(old)):
                todo.update({m: name for m in self.role_types("code", app)})
        self.save(todo)

    def pick(self, ident):
        """the app for what Settings sends: a .desktop file, or cmd: / term: and a command -> App, or None"""
        kind, _, text = ident.partition(":")
        if kind not in ("cmd", "term"):
            return self.all.get(ident)
        try:
            words = shlex.split(text)
        except ValueError:
            return None
        if not words:
            return None
        words[0] = os.path.expanduser(words[0])
        prog = shutil.which(words[0])
        if not prog:
            return None
        if "/" in words[0]:
            words[0] = os.path.abspath(words[0])
        base = os.path.splitext(os.path.basename(prog))[0]
        ident = "krmv-cmd-" + re.sub(r"[^A-Za-z0-9._-]+", "-", " ".join([base] + words[1:]))[:60] + ("-term" if kind == "term" else "") + ".desktop"
        path = DATA + "/applications/" + ident
        os.makedirs(os.path.dirname(path), exist_ok=True)
        line = " ".join('"%s"' % re.sub(r'(["`$\\\\])', r"\\\\\1", w).replace("%", "%%") for w in words)
        with open(path, "w", encoding="utf-8") as f:
            f.write("[Desktop Entry]\nType=Application\nName=%s\nExec=%s %%F\nTerminal=%s\nNoDisplay=true\n"
                    % (" ".join([base] + words[1:]).replace("\n", " "), line, "true" if kind == "term" else "false"))
        self.all[ident] = App(ident, path)
        return self.all[ident]


CONTAINERS = {"application/zip", "application/gzip", "application/x-ole-storage", "application/octet-stream", "application/x-tar"}
# names programs still ask for although the database calls them old
COMMON_OLD = {"text/x-python", "application/x-yaml", "text/yaml", "audio/x-wav", "audio/wav", "audio/x-flac", "audio/mp3", "audio/x-m4a",
              "video/x-msvideo", "video/avi", "image/heic", "image/x-bmp", "application/x-rar", "application/x-zip-compressed",
              "application/x-gzip", "text/rtf", "text/xml", "application/x-pdf", "text/x-markdown", "image/svg", "text/x-csv"}


# ------------------------------------------------------------------ starting apps
def term_name():
    try:
        with open(STATE + "/apps.conf", encoding="utf-8") as f:
            for line in f:
                if line.startswith("TERMINAL=") and line[9:].strip():
                    return line[9:].strip()
    except OSError:
        pass
    return "kitty"


def split_exec(line):
    """the words of an Exec line; inside quotes a backslash protects the next character (shlex does that only for some)"""
    words, word, quoted, i = [], None, False, 0
    while i < len(line):
        c = line[i]
        if c == "\\" and i + 1 < len(line):
            word = (word or "") + line[i + 1]
            i += 1
        elif c == '"':
            quoted, word = not quoted, word or ""
        elif c.isspace() and not quoted:
            if word is not None:
                words.append(word)
            word = None
        else:
            word = (word or "") + c
        i += 1
    return words + ([word] if word is not None else [])


def command(app, args):
    """the Exec line with the files filled in -> a list of commands (an app that takes one file at a time is started once per file)"""
    line = re.sub(r"\\(.)", lambda m: {"s": " ", "n": "\n", "t": "\t", "r": "\r"}.get(m.group(1), m.group(0)), app.e["Exec"])
    words = split_exec(line)
    forwarded = "@@u" in words                                # a Flatpak app: only file:// addresses are let into its sandbox

    def uri(a):
        return a if "://" in a or not forwarded else "file://" + urllib.parse.quote(os.path.abspath(a))

    def build(files):
        out, used = [], False
        for w in words:
            if w in ("%F", "%U"):
                out += [uri(a) if w == "%U" else a for a in files]
                used = True
            elif re.search(r"%[fu]", w):
                used = True
                if files:
                    a = uri(files[0]) if "%u" in w else files[0]
                    out.append(re.sub(r"%[fu]", lambda _: a, w))
            elif w == "%i":
                out += ["--icon", app.e["Icon"]] if "Icon" in app.e else []
            else:
                w2 = re.sub(r"%(.)", lambda m: {"%": "%", "c": app.name, "k": app.path}.get(m.group(1), ""), w)
                if w2 or w == "":
                    out.append(w2)
        return out if used else out + files

    single = not any(w in ("%F", "%U") for w in words) and any(re.search(r"%[fu]", w) for w in words)
    return [build([a]) for a in args] if single and args else [build(list(args))]


def start(app, args):
    ok = True
    for cmd in command(app, args):
        if app.terminal:
            cmd = ["sh", SCRIPTS + "/run-in-terminal.sh"] + cmd
        cwd = app.e.get("Path") or (os.path.dirname(os.path.abspath(args[0])) if args and "://" not in args[0] else HOME)
        try:
            p = subprocess.Popen(cmd, cwd=cwd if os.path.isdir(cwd) else HOME, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
            try:
                ok = p.wait(1.5) == 0 and ok                  # still running after that = fine
            except subprocess.TimeoutExpired:
                pass
        except OSError:
            ok = False
    if not ok:
        notify(app.name + " did not open it", "Choose another app in Settings > Apps.")
    return ok


def ask(what):
    notify("No app opens " + what, "Choose one in Settings > Apps.")
    subprocess.run(["qs", "-p", HOME + "/.config/hypr/theme/quickshell/shell.qml", "ipc", "call", "settings", "openPage", "7"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def type_of(mime, a):
    m = re.match(r"([A-Za-z][A-Za-z0-9+.-]*):", a)
    if m and not os.path.exists(a) and len(m.group(1)) > 1:
        return "x-scheme-handler/" + m.group(1).lower()
    return mime.of_file(a)


def open_all(mime, apps, items):
    groups, code = {}, 0
    for a in items:
        if a.startswith("file://"):
            a = urllib.parse.unquote(urllib.parse.urlparse(a).path)
        m = type_of(mime, a)
        if "://" not in a and not os.path.exists(a):
            notify("File not found", a)
            code = 1
            continue
        app = apps.resolve(m)
        if app is None:
            # yazi can unpack an archive by itself
            if apps.role_of(m) == "archive" and os.environ.get("YAZI_ID") and shutil.which("ya"):
                subprocess.run(["ya", "pub", "extract", "--list", a], check=False)
                continue
            ext = os.path.splitext(a)[1]
            ask((ext + " files") if ext and "://" not in a else (m if "://" in a else '"%s"' % os.path.basename(a)))
            code = 1
            continue
        groups.setdefault(app.id, (app, []))[1].append(a)
    for app, args in groups.values():
        if not start(app, args):
            code = 1
    return code


# ------------------------------------------------------------------ answers for Settings
def base_id(app):
    """a launcher made by launcher_for stands for the real app"""
    return app.id[10:] if app and app.id.startswith("krmv-term-") else (app.id if app else "")


def icon_of(app):
    return app.icon if app else ""


def fitting(apps, role):
    """the apps to recommend for a role: those that say they open its files, then those of the right kind"""
    out = apps.declaring(TYPES[role], True) if TYPES[role] else []
    if role == "code":
        out += [a for a in apps.declaring(["text/plain"], False) if a not in out]
    cats = next(set(r[3].split()) for r in ROLES if r[0] == role)
    kind = {"video": "Video", "audio": "Audio"}.get(role)
    out += sorted((a for a in apps.all.values() if not a.hidden and a not in out and a.cats & cats
                   and (not kind or kind in a.cats or "AudioVideo" in a.cats)), key=lambda a: a.name.lower())
    if role not in ("browser", "pdf", "image"):               # browsers list dozens of types: at the end
        out.sort(key=lambda a: a.browser)
    return out


def real_app(apps, app):
    return apps.all.get(base_id(app), app) if app else None


def type_row(mime, apps, m):
    app = real_app(apps, apps.resolve(m))
    ends = mime.endings(m)
    return {"mime": m, "ext": " ".join(ends) or (m.split("/")[1] + ":" if m.startswith("x-scheme") else ""),
            "desc": m if m.startswith("x-scheme") else mime.describe(m), "current": app.name if app else "", "file": app.id if app else "", "icon": icon_of(app)}


def as_list(mime, apps):
    roles = []
    for ident, group, label, _, types in ROLES:
        rec = fitting(apps, ident)
        if ident == "terminal":
            name = os.path.basename(term_name())
            app = next((a for a in rec if a.program() == name), None)
            cur, other = app.name if app else name, []
        else:
            app = real_app(apps, apps.role_app(ident) or (apps.resolve(types[0]) if ident == "code" else None))
            cur = app.name if app else ""
            # types of this role that were given another app
            other = sorted({x.name for x in (real_app(apps, apps.chosen(m)) for m in types[1:]) if x and x is not app})
        ends = [e for m in types for e in mime.endings(m, 1)]
        roles.append({"id": ident, "group": group, "label": label, "current": cur, "file": app.id if app else "", "icon": icon_of(app), "also": ", ".join(other[:3]),
                      "types": " ".join(list(dict.fromkeys(ends))[:6]), "rec": [a.id for a in rec]})
    return {"roles": roles, "apps": [{"file": a.id, "name": a.name, "icon": a.icon, "hidden": a.hidden}
                                     for a in sorted(apps.all.values(), key=lambda a: a.name.lower()) if not a.own and not a.twin]}


def role_rows(mime, apps, role):
    head = real_app(apps, apps.resolve(TYPES[role][0])) if TYPES[role] else None
    types = [mime.real(m) for m in TYPES[role]]
    for m in apps.role_types(role) if TYPES[role] else []:    # and every other type of this kind that was given its own app
        own = real_app(apps, apps.chosen(m))
        if m not in types and own and own is not head:
            types.append(m)
    rows = [type_row(mime, apps, m) for m in dict.fromkeys(types)]
    return [x for x in rows if x["ext"]][:60]


def mime_find(mime, apps, text):
    q = re.sub(r"^[*.]+", "", text.lower()).strip()
    if not q:
        return []
    hits = [mime.real(m) for m in mime.by_name("x." + q)]
    known = {mime.real(m) for m in mime.names} | {mime.real(m) for a in apps.all.values() for m in a.mimes}
    hits += sorted(m for m in known if q in m.lower())
    return [type_row(mime, apps, m) for m in list(dict.fromkeys(hits))[:20]]


def use_app(mime, apps, app):
    """an app becomes the default for everything it says it can open"""
    name = apps.launcher_for(app)
    known = {mime.real(m) for m in app.mimes}
    todo = {m: name for m in known}
    for role in ("editor", "code"):                           # "text/plain" means every kind of text
        if "text/plain" in known:
            todo.update({m: name for m in apps.role_types(role, app)})
    apps.save(todo)
    return len(known)


def set_terminal(prog):
    os.makedirs(STATE, exist_ok=True)
    lines = [x for x in Mime.lines(STATE + "/apps.conf") if not x.startswith("TERMINAL=")] + ["TERMINAL=" + prog]
    with open(STATE + "/apps.conf.new", "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(STATE + "/apps.conf.new", STATE + "/apps.conf")


def init(mime, apps):
    """Write down what opens each role now, so every program on the computer gives the same answer. Choices are never changed."""
    for role, types in TYPES.items():
        if not types:
            continue
        app = apps.chosen(types[0]) or apps.all.get(FIRST_CHOICE.get(role, "")) or apps.role_app(role)
        if not app:
            continue
        name = apps.launcher_for(app)
        todo = {}
        for m in apps.role_types(role, app):
            now = apps.chosen(m)
            if not now:
                todo[m] = name
            elif now.terminal:                                # chosen, but without the launcher that makes it work everywhere
                todo[m] = apps.launcher_for(now)
        if todo:
            apps.save(todo)


def main():
    cmd, args = (sys.argv[1] if len(sys.argv) > 1 else ""), sys.argv[2:]
    mime = Mime()
    apps = Apps(mime)
    if cmd == "open" and args:
        return open_all(mime, apps, args)
    if cmd == "launch" and args and args[0] in LABEL:
        app = apps.resolve(TYPES[args[0]][0]) if TYPES[args[0]] else None
        if not app:
            ask(LABEL[args[0]].lower())
            return 1
        return 0 if start(app, args[1:]) else 1
    if cmd == "which" and args:
        for a in args:
            m = type_of(mime, a)
            app = apps.resolve(m)
            print("%s\t%s\t%s" % (a, m, app.id if app else "-"))
        return 0
    if cmd == "list":
        init(mime, apps)                                      # an app was installed or removed since the last time
        print(json.dumps(as_list(mime, apps)))
        return 0
    if cmd == "set" and len(args) == 2 and args[0] in LABEL:
        app = apps.pick(args[1])
        if args[0] == "terminal" and (app or shutil.which(args[1])):
            set_terminal((command(app, [])[0][0] if app.id.startswith("krmv-cmd-") else app.program()) if app else args[1])
        elif app:
            apps.set_role(args[0], app.id)
        else:
            notify("This program was not found", args[1].partition(":")[2] or args[1])
            print(json.dumps({"error": "This program was not found."}))
            return 0
        print(json.dumps(as_list(mime, apps)))
        return 0
    if cmd == "role-types" and args and args[0] in LABEL:
        print(json.dumps(role_rows(mime, apps, args[0])))
        return 0
    if cmd == "mime-find" and args:
        print(json.dumps(mime_find(mime, apps, args[0])))
        return 0
    if cmd == "mime-candidates" and args:
        rec = apps.declaring(args[:1], True)
        role = apps.role_of(args[0])
        rec += [a for a in (fitting(apps, role) if role else []) if a not in rec]
        print(json.dumps([a.id for a in rec]))
        return 0
    if cmd == "mime-set" and len(args) == 2 and re.fullmatch(r"[\w.+-]+/[\w.+-]+", args[0]):
        app = apps.pick(args[1])
        if app:
            apps.save({mime.real(args[0]): apps.launcher_for(app)})
        else:
            notify("This program was not found", args[1].partition(":")[2] or args[1])
        print(json.dumps(as_list(mime, apps) if app else {"error": "This program was not found."}))
        return 0
    if cmd == "use-app" and args and args[0] in apps.all:
        n = use_app(mime, apps, apps.all[args[0]])
        print(json.dumps(dict(as_list(mime, apps), msg="%s opens %d file types now." % (apps.all[args[0]].name, n))))
        return 0
    if cmd == "reset":
        if os.path.exists(apps.user_file):
            shutil.copy(apps.user_file, STATE + "/mimeapps.before-reset")
        apps.save({}, {m for role in TYPES for m in apps.role_types(role)} | {m for got in apps.lists[:1] for m in got})
        init(mime, apps)
        print(json.dumps(as_list(mime, apps)))
        return 0
    if cmd == "init":
        init(mime, apps)
        return 0
    print("Usage: default-apps.py open <file>... | launch <role> | which <file>... | list | set <role> <app> | mime-find <text> | "
          "role-types <role> | mime-candidates <type> | mime-set <type> <app> | use-app <app> | reset | init", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
