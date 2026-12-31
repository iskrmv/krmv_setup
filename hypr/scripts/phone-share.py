#!/usr/bin/env python3
"""Files to and from a phone over the local Wi-Fi: the phone scans a QR code and uses its browser, nothing has to be installed on it.
  phone-share.py add <file> ...   offer files (and start the server when it is not running)
  phone-share.py start            start it without files, to receive only
  phone-share.py state            JSON for the window: {"on","url","rows","files":[{"name","size"}],"got":[names],"dir"}
  phone-share.py remove <n>       take file number n off the list
  phone-share.py stop
  phone-share.py pick             (in a terminal) choose files in yazi, then "add" them
The window is theme/quickshell/PhoneShare.qml. The address contains a random word, a new one every time, and only somebody who has seen the
code knows it. The server stops by itself 15 minutes after the last transfer."""
import html, http.server, json, mimetypes, os, re, secrets, socket, subprocess, sys, tempfile, threading, time, urllib.parse

RUN = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir(), f"krmv-share-{os.getuid()}")
SOCK = RUN + ".sock"
IDLE = 15 * 60
PORTS = range(8590, 8600)
QS = os.path.expanduser("~/.config/hypr/theme/quickshell/shell.qml")


def downloads():
    d = quiet("xdg-user-dir", "DOWNLOAD").strip()
    home = os.path.expanduser("~")
    return d if d and os.path.abspath(d) != home else os.path.join(home, "Downloads")


def address():
    """The address of this computer in the local network (no packet is sent)."""
    for target in ("192.168.0.1", "10.255.255.255", "1.1.1.1"):
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            try:
                s.connect((target, 9))
                ip = s.getsockname()[0]
                if not ip.startswith("127."):
                    return ip
            except OSError:
                pass
    return ""


def size(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f} {unit}" if unit in ("B", "KB") else f"{n:.1f} {unit}"
        n /= 1024


def notify(title, text):
    quiet("notify-send", title, text)


def quiet(*cmd):
    try:
        return subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


PAGE = """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>%(host)s</title><style>
*{box-sizing:border-box}body{margin:0;background:#1a1b26;color:#c0caf5;font:17px system-ui,sans-serif}main{max-width:560px;margin:auto;padding:20px 16px 40px}
h1{font-size:20px;margin:4px 0 20px}h2{font-size:14px;color:#8b90b4;margin:28px 0 10px;font-weight:600}
a.f,label{display:flex;justify-content:space-between;gap:14px;align-items:center;padding:15px 14px;margin-bottom:8px;background:#20212e;border:1px solid #333750;color:#c0caf5;text-decoration:none;overflow-wrap:anywhere}
a.f span:last-child{color:#8b90b4;white-space:nowrap;font-size:15px}a.f:active,label:active{background:#2a2c3d}
label{background:#0db9d7;color:#1a1b26;border:0;justify-content:center;font-weight:700}input{display:none}p{color:#8b90b4;margin:8px 0}
.up{background:#20212e;border:1px solid #333750;padding:12px 14px;margin-bottom:8px;overflow-wrap:anywhere}.bar{height:4px;background:#333750;margin-top:9px}.bar i{display:block;height:4px;width:0;background:#0db9d7}
</style><main><h1>%(host)s</h1>%(files)s<h2>Send to the computer</h2><label>Choose files<input type="file" multiple></label><div id="l"></div></main><script>
const l=document.getElementById('l');let q=Promise.resolve();
document.querySelector('input').onchange=e=>{for(const f of e.target.files){const d=document.createElement('div');d.className='up';d.textContent=f.name;
const b=document.createElement('div');b.className='bar';const i=document.createElement('i');b.append(i);d.append(b);l.append(d);
q=q.then(()=>new Promise(r=>{const x=new XMLHttpRequest();x.open('PUT','up/'+encodeURIComponent(f.name));
x.upload.onprogress=p=>{if(p.lengthComputable)i.style.width=100*p.loaded/p.total+'%%'};
const end=ok=>{i.style.width='100%%';if(!ok)i.style.background='#f7768e';d.firstChild.textContent=f.name+(ok?'  \\u2713':'  - not sent');r()};
x.onload=()=>end(x.status===201);x.onerror=()=>end(false);x.send(f)}))}e.target.value=''}</script></html>"""


class Share:
    def __init__(self):
        self.token = secrets.token_hex(6)
        self.files, self.got, self.busy, self.last = [], [], 0, time.monotonic()
        self.lock = threading.Lock()
        self.dir = downloads()
        self.url = ""

    def add(self, paths):
        with self.lock:
            for p in paths:
                p = os.path.realpath(p)
                if os.path.isfile(p) and p not in self.files:
                    self.files.append(p)
                elif os.path.isdir(p):                          # a folder: the files in it, not deeper
                    for n in sorted(os.listdir(p)):
                        f = os.path.join(p, n)
                        if os.path.isfile(f) and not n.startswith(".") and f not in self.files:
                            self.files.append(f)
        self.last = time.monotonic()

    def state(self):
        with self.lock:
            files = [{"name": os.path.basename(f), "size": size(os.path.getsize(f)) if os.path.exists(f) else "gone"} for f in self.files]
            return {"on": True, "url": self.url, "files": files, "got": self.got[-20:], "dir": self.dir}


def handler(share):
    class Page(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        server_version, sys_version = "krmv", ""
        timeout = 60

        def log_message(self, *a):
            pass

        def path_parts(self):
            """The parts behind the secret word, or None for everybody who does not know it."""
            parts = urllib.parse.urlsplit(self.path).path.split("/")[1:]
            if not parts or not secrets.compare_digest(parts[0].encode(), share.token.encode()):
                return None
            share.last = time.monotonic()
            return [urllib.parse.unquote(p) for p in parts[1:]]

        def answer(self, code, body=b"", kind="text/plain; charset=utf-8", extra=()):
            self.send_response(code)
            for k, v in (("Content-Type", kind), ("Content-Length", str(len(body))), ("Cache-Control", "no-store"), ("Referrer-Policy", "no-referrer"), *extra):
                self.send_header(k, v)
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)

        def do_GET(self):
            p = self.path_parts()
            if p is None:
                return self.answer(404)
            if p == []:                                                  # without the slash at the end the links would not work
                return self.answer(301, extra=(("Location", f"/{share.token}/"),))
            if p == [""]:
                rows = "".join(f'<a class="f" href="f/{i}/{urllib.parse.quote(f["name"])}"><span>{html.escape(f["name"])}</span><span>{f["size"]}</span></a>'
                               for i, f in enumerate(share.state()["files"]))
                page = PAGE % {"host": html.escape(socket.gethostname()), "files": ("<h2>From the computer</h2>" + rows) if rows else ""}
                return self.answer(200, page.encode(), "text/html; charset=utf-8")
            if len(p) == 3 and p[0] == "f" and p[1].isdigit() and int(p[1]) < len(share.files):
                return self.send(share.files[int(p[1])])
            self.answer(404)

        do_HEAD = do_GET

        def send(self, path):
            try:
                f = open(path, "rb")
            except OSError:
                return self.answer(404)
            with f:
                total = os.fstat(f.fileno()).st_size
                start, stop, code = 0, total - 1, 200
                m = re.fullmatch(r"bytes=(\d*)-(\d*)", self.headers.get("Range", ""))
                if m and (m[1] or m[2]) and total:                       # a download that goes on where it stopped
                    if m[1]:
                        start, stop = int(m[1]), min(int(m[2]) if m[2] else total - 1, total - 1)
                    else:
                        start = max(0, total - int(m[2]))
                    if start > stop:
                        return self.answer(416, extra=(("Content-Range", f"bytes */{total}"),))
                    code = 206
                name = urllib.parse.quote(os.path.basename(path))
                self.send_response(code)
                self.send_header("Content-Type", mimetypes.guess_type(path)[0] or "application/octet-stream")
                self.send_header("Content-Length", str(stop - start + 1))
                self.send_header("Accept-Ranges", "bytes")
                self.send_header("X-Content-Type-Options", "nosniff")
                self.send_header("Content-Disposition", f"attachment; filename*=UTF-8''{name}")
                if code == 206:
                    self.send_header("Content-Range", f"bytes {start}-{stop}/{total}")
                self.end_headers()
                if self.command == "HEAD":
                    return
                f.seek(start)
                left = stop - start + 1
                while left > 0:
                    part = f.read(min(left, 1 << 18))
                    if not part:
                        break
                    self.wfile.write(part)
                    left -= len(part)
                    share.last = time.monotonic()

        def do_PUT(self):
            p = self.path_parts()
            length = self.headers.get("Content-Length", "")
            if p is None or len(p) != 2 or p[0] != "up" or not length.isdigit():
                self.close_connection = True
                return self.answer(404)
            left = int(length)
            # only the name counts, never a folder, and nothing that is there already is overwritten
            name = re.sub(r"[\x00-\x1f\x7f]", "", p[1].replace("\\", "/").rsplit("/", 1)[-1]).lstrip(".").strip() or "file"
            stem, ext = os.path.splitext(name)
            while len((stem + ext).encode()) > 200:
                stem, ext = stem[:-1] or "f", ext[:20]
            os.makedirs(share.dir, exist_ok=True)
            fd, tmp = tempfile.mkstemp(prefix=".krmv-", dir=share.dir)
            try:
                with os.fdopen(fd, "wb") as out:
                    if left > os.fstatvfs(out.fileno()).f_bavail * os.fstatvfs(out.fileno()).f_frsize:
                        self.close_connection = True
                        return self.answer(507)
                    while left > 0:
                        part = self.rfile.read(min(left, 1 << 18))
                        if not part:
                            raise ConnectionError
                        out.write(part)
                        left -= len(part)
                        share.last = time.monotonic()
                os.chmod(tmp, 0o644)
                n, final = 1, os.path.join(share.dir, stem + ext)
                while True:
                    try:
                        os.link(tmp, final)                              # fails when the name is taken
                        break
                    except FileExistsError:
                        n += 1
                        final = os.path.join(share.dir, f"{stem} ({n}){ext}")
                    except OSError:                                      # a file system without hard links (exFAT)
                        while os.path.exists(final):
                            n += 1
                            final = os.path.join(share.dir, f"{stem} ({n}){ext}")
                        os.rename(tmp, final)
                        break
            except (OSError, ConnectionError):
                self.close_connection = True
                return
            finally:
                if os.path.exists(tmp):
                    os.unlink(tmp)
            with share.lock:
                share.got.append(os.path.basename(final))
            notify("From the phone", os.path.basename(final))
            self.answer(201)
    return Page


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):                    # a phone that goes away in the middle is not worth a message
        pass


def serve(first):
    """The server itself. The other commands talk to it over a socket that only this user can open."""
    share = Share()
    share.add(first)
    web = None
    for port in PORTS:
        try:
            web = Server(("0.0.0.0", port), handler(share))
            break
        except OSError:
            continue
    if web is None:
        return 1
    share.url = f"http://{address()}:{web.server_port}/{share.token}/"
    if os.path.exists(SOCK):
        os.unlink(SOCK)
    old = os.umask(0o077)
    ctl = socket.socket(socket.AF_UNIX)
    ctl.bind(SOCK)
    os.umask(old)
    ctl.listen(5)
    ctl.settimeout(20)
    threading.Thread(target=web.serve_forever, daemon=True).start()
    try:
        while time.monotonic() - share.last < IDLE:
            try:
                c, _ = ctl.accept()
            except TimeoutError:
                continue
            with c:
                c.settimeout(3)
                try:
                    cmd = json.loads(c.makefile("rb").readline())
                    if cmd[0] == "add":
                        share.add(cmd[1:])
                    elif cmd[0] == "remove" and 0 <= int(cmd[1]) < len(share.files):
                        with share.lock:
                            del share.files[int(cmd[1])]
                    c.sendall(json.dumps(share.state()).encode() + b"\n")
                    if cmd[0] == "stop":
                        return 0
                except (OSError, ValueError, IndexError):
                    pass
    finally:
        ctl.close()
        if os.path.exists(SOCK):
            os.unlink(SOCK)
        web.shutdown()
    return 0


def tell(*cmd):
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(5)
            s.connect(SOCK)
            s.sendall(json.dumps(cmd).encode() + b"\n")
            return json.loads(s.makefile("rb").readline())
    except (OSError, ValueError):
        return None


def with_code(st):
    out = quiet("qrencode", "-8", "-l", "M", "-m", "0", "-t", "ASCII", "-o", "-", st["url"])
    st["rows"] = [line[::2] for line in out.splitlines() if line]
    return st


def main(a):
    if not a:
        print(__doc__)
        return 1
    if a[0] == "serve":
        return serve(a[1:])
    if a[0] in ("start", "add"):
        files = [os.path.abspath(f) for f in a[1:]]
        if not address():
            notify("Send to phone", "Connect to the Wi-Fi first: the phone and this computer have to be in the same network.")
            return 1
        if tell("add", *files) is None:
            subprocess.Popen([sys.executable, os.path.abspath(__file__), "serve", *files], start_new_session=True,
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            for _ in range(40):
                if tell("state"):
                    break
                time.sleep(0.05)
        if a[0] == "add":
            quiet("qs", "-p", QS, "ipc", "call", "phone", "open")
        return 0
    if a[0] == "pick":
        with tempfile.NamedTemporaryFile() as t:
            print("Space selects files, Enter sends them, q goes back.")
            subprocess.run(["yazi", os.path.expanduser("~"), "--chooser-file", t.name])
            files = [f for f in t.read().decode(errors="surrogateescape").splitlines() if f]
        return main(["add", *files]) if files else 0
    if a[0] in ("state", "stop", "remove"):
        st = tell(*a)
        if a[0] != "state":
            print("ok")
        elif st:
            print(json.dumps(with_code(st)))
        else:
            print(json.dumps({"on": False, "url": "", "rows": [], "files": [], "got": [], "dir": downloads()}))
        return 0
    print(__doc__)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
