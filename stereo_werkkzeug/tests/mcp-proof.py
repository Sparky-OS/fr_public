#!/usr/bin/env python3
"""The partners' server, proved over its own wire: a scripted partner talks MCP to swz-mcp on standard input and
output, a scripted person answers on the person's socket, and every claim is checked against something outside the
server (the file's own SHA-256, the reference table, the wz command, a PNG decoded here).

    tests/mcp-proof.py BUILD_DIR [FR_PUBLIC_DIR]

One line per check; the last line is the count, and the exit status is 1 when any check failed.
Needs Python 3 (standard library only). Licence: BSD 2-clause, see LICENSE.txt.
"""
import base64, hashlib, json, os, re, select, shutil, socket, struct, subprocess, sys, tempfile, threading, time, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
B = os.path.abspath(sys.argv[1])
FR = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else os.path.abspath(os.path.join(HERE, "..", ".."))
K_SOURCE = os.path.join(FR, "werkkzeug3", "data", "kkrieger.k")
T = tempfile.mkdtemp(prefix="swz-mcp-")
K = os.path.join(T, "project.k")
shutil.copyfile(K_SOURCE, K)
ORIGINAL = hashlib.sha256(open(K, "rb").read()).hexdigest()
TEXTURE = "f.wall.bricks.01"
LEGACY, MODERN = "2025-11-25", "2026-07-28"
PV, CC, CI, SI = ("io.modelcontextprotocol/" + x for x in ("protocolVersion", "clientCapabilities", "clientInfo", "serverInfo"))

passed = failed = 0


def check(name, good, detail=""):
    global passed, failed
    if good:
        passed += 1
        print("ok    %s%s" % (name, (": " + str(detail)[:210]) if detail != "" else ""))
    else:
        failed += 1
        print("FAIL  %s: %s" % (name, str(detail)[:600]))
    sys.stdout.flush()


class Server:
    """swz-mcp as a client starts it: a child process, one JSON-RPC message per line each way."""

    def __init__(self, settings, extra=(), project=K, socket_path=None):
        self.err_path = os.path.join(T, "server-%d.err" % int(time.time() * 1e6))
        args = [os.path.join(B, "swz-mcp"), "--project", project, "--settings", settings] + list(extra)
        if socket_path:
            args += ["--person-socket", socket_path]
        self.p = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(self.err_path, "wb"))
        self.n = 0
        self.bad_lines = []
        self.buf = b""

    def pairs(self, items):
        """A JSON object as a dict; a name that stands twice in one object is a fault of the server."""
        d = dict(items)
        if len(d) != len(items):
            self.bad_lines.append("a name twice in one object: %s" % sorted(k for k, _ in items if [x for x, _ in items].count(k) > 1)[:3])
        return d

    def send_raw(self, text):
        self.p.stdin.write(text.encode() + b"\n")
        self.p.stdin.flush()

    def recv(self, timeout=90):
        end = time.time() + timeout
        while b"\n" not in self.buf:
            left = end - time.time()
            if left <= 0 or not select.select([self.p.stdout], [], [], left)[0]:
                return None
            chunk = os.read(self.p.stdout.fileno(), 1 << 20)
            if not chunk:
                return None
            self.buf += chunk
        line, self.buf = self.buf.split(b"\n", 1)
        try:
            m = json.loads(line.decode("utf-8"), object_pairs_hook=self.pairs)
            # the stdio rule: nothing but one MCP message per line, a response with exactly one of result and error
            if not (isinstance(m, dict) and m.get("jsonrpc") == "2.0" and ("result" in m) != ("error" in m) and "id" in m):
                self.bad_lines.append(line[:200])
            if "error" in m and not (isinstance(m["error"].get("code"), int) and isinstance(m["error"].get("message"), str)):
                self.bad_lines.append(line[:200])
        except Exception:
            self.bad_lines.append(line[:200])
            return None
        return m

    def rpc(self, method, params=None, modern=None, timeout=90):
        self.n += 1
        m = {"jsonrpc": "2.0", "id": self.n, "method": method}
        if params is not None:
            m["params"] = dict(params)
        if modern is not None:
            m.setdefault("params", {})["_meta"] = modern
        self.send_raw(json.dumps(m))
        r = self.recv(timeout)
        if r is None or r.get("id") != self.n:
            self.bad_lines.append(("answer to %s" % method, r))
            return {"error": {"code": 0, "message": "no answer"}}
        return r

    def init(self, name="proof-partner", version=LEGACY):
        r = self.rpc("initialize", {"protocolVersion": version, "capabilities": {}, "clientInfo": {"name": name, "version": "1"}})
        self.send_raw(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}))
        return r

    def call(self, name, args=None, modern=None, timeout=90):
        r = self.rpc("tools/call", {"name": name, "arguments": args or {}}, modern, timeout)
        return r.get("result", r)

    def data(self, name, args=None):
        r = self.call(name, args)
        return r.get("structuredContent", {})

    def refusal(self, name, args=None):
        """The sentence of a refused tool call, or "" when it was not refused that way."""
        r = self.call(name, args)
        if r.get("isError") is True and "structuredContent" not in r:
            return r["content"][0]["text"]
        return ""

    def close(self):
        self.p.stdin.close()
        try:
            return self.p.wait(20)
        except subprocess.TimeoutExpired:
            self.p.kill()
            return -1


class Person:
    """The person's front end: what the editor will be. One line out, one line back."""

    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        for _ in range(100):
            try:
                self.s.connect(path)
                break
            except OSError:
                time.sleep(0.05)
        self.f = self.s.makefile("rwb", buffering=0)
        self.greeting = self.line()

    def line(self, timeout=30):
        self.s.settimeout(timeout)
        try:
            return self.f.readline().decode().rstrip("\n")
        except OSError:
            return ""

    def cmd(self, text):
        """Send a command; its answer is the next line that begins with ok or refused (other lines are notices)."""
        self.f.write(text.encode() + b"\n")
        for _ in range(20):
            answer = self.line()
            if answer.startswith(("ok", "refused")) or answer == "":
                return answer
        return ""

    def close(self):
        self.s.close()


def settings(mode=None, name="rc"):
    path = os.path.join(T, name + "-%d" % int(time.time() * 1e6))
    if mode is not None:
        open(path, "w").write("[General]\nLanguage=en\n\n[Partners]\nMode=%s\n" % mode)
    return path


def wz(*args):
    return subprocess.run([os.path.join(B, "wz")] + list(args), stdout=subprocess.PIPE, stderr=subprocess.PIPE)


def find_hscb(s):
    """The texture's id and the first HSCB operator above it: found by walking the inputs, as a partner would."""
    tex = [t for t in s.data("list_textures", {"contains": TEXTURE})["textures"] if t["name"] == TEXTURE][0]["id"]
    queue, seen = [tex], set()
    while queue:
        x = queue.pop(0)
        if x in seen:
            continue
        seen.add(x)
        o = s.data("read_operator", {"id": x})
        if o["class"] == "HSCB":
            return tex, o
        queue += o["inputs"]
    raise SystemExit("no HSCB operator above " + TEXTURE)


def sha_of(s, tex):
    return s.data("draw_texture", {"texture": tex, "picture": "none"}).get("sha256")


def project_sha(s):
    return s.data("project_info").get("sha256_as_it_would_be_written")


def png_pixels(png):
    """Width, height and the RGBA bytes of a PNG, every chunk's CRC checked."""
    assert png[:8] == b"\x89PNG\r\n\x1a\n"
    pos, idat, w, h = 8, b"", 0, 0
    while pos < len(png):
        n, kind = struct.unpack(">I4s", png[pos:pos + 8])
        body = png[pos + 8:pos + 8 + n]
        assert struct.unpack(">I", png[pos + 8 + n:pos + 12 + n])[0] == zlib.crc32(kind + body), "CRC of " + kind.decode()
        if kind == b"IHDR":
            w, h, depth, colour = struct.unpack(">IIBB", body[:10])
            assert (depth, colour) == (8, 6)
        if kind == b"IDAT":
            idat += body
        pos += 12 + n
    raw = zlib.decompress(idat)
    row = w * 4 + 1
    assert len(raw) == row * h and all(raw[y * row] == 0 for y in range(h))
    return w, h, b"".join(raw[y * row + 1:(y + 1) * row] for y in range(h))


# ---- 1. the protocol, 2025-11-25 ------------------------------------------------------------------------------------
s = Server(settings())
r = s.rpc("tools/list")
check("2025-11-25: a request before initialize is refused, -32602", r.get("error", {}).get("code") == -32602, r.get("error", {}).get("message"))
r = s.rpc("ping")
check("2025-11-25: ping is answered before initialize, with an empty result", r.get("result") == {})
r = s.init()
res = r.get("result", {})
check("2025-11-25: initialize answers the version asked, the tools capability and the server's name",
      res.get("protocolVersion") == LEGACY and res.get("capabilities") == {"tools": {"listChanged": False}} and res.get("serverInfo", {}).get("name") == "stereo-werkkzeug" and isinstance(res.get("instructions"), str), res.get("serverInfo"))
r = s.rpc("ping")
check("2025-11-25: a notification gets no answer (the next line is the ping's)", r.get("result") == {})
r = s.rpc("tools/list")
tools = r.get("result", {}).get("tools", [])
names = [t["name"] for t in tools]
check("tools/list: 33 tools, every name within the specification's characters, every input schema an object",
      len(tools) == 33 and len(set(names)) == 33 and all(re.fullmatch(r"[A-Za-z0-9_.-]{1,128}", n) for n in names) and all(t["inputSchema"].get("type") == "object" and isinstance(t.get("description"), str) for t in tools), " ".join(names))
check("tools/list: no tool saves, chooses the partner mode, or answers a suggestion",
      not any(re.search(r"save|mode|take|drop|accept|redo", n) for n in names))
classes_wz = [l.split(" ", 1)[1].split(":")[0] for l in wz("classes").stdout.decode("latin-1").splitlines()[1:] if re.match(r"0x[0-9a-f]+ ", l)]
enum = [t for t in tools if t["name"] == "add_operator"][0]["inputSchema"]["properties"]["class"]["enum"]
check("tools/list: add_operator's class list is the operator table (267 names, the ones `wz classes` prints: werkkzeug3's 218, the 19 modern operators and the 30 of pull request #108)", len(enum) == 267 and enum == classes_wz, "%d and %d" % (len(enum), len(classes_wz)))
check("tools/list: reading tools are marked read-only, changing tools are not",
      all(t["annotations"]["readOnlyHint"] == (t["name"] in ("project_info", "list_pages", "list_operators", "read_operator", "list_textures", "list_classes", "describe_class", "draw_texture", "export_texture", "export_project_text", "journal", "read_stereo", "draw_stereo", "draw_material", "list_fonts", "list_glyphs")) for t in tools))
r = s.rpc("tools/list", {"cursor": "abc"})
check("tools/list: a cursor that was never given is refused, -32602", r.get("error", {}).get("code") == -32602)
s2 = Server(settings())
r = s2.init(version="2024-11-05")
check("2025-11-25: asked for a version it does not serve, the server answers with the one it does", r.get("result", {}).get("protocolVersion") == LEGACY)
s2.close()

# malformed messages, each by the code the specification gives it
def raw(text):
    s.send_raw(text)
    return s.recv() or {}

for name, text, code, null_id in (
    ("a line that is not JSON", '{"jsonrpc":"2.0","id":1,"method":', -32700, True),
    ("a list of messages (a batch)", '[{"jsonrpc":"2.0","id":1,"method":"ping"}]', -32600, True),
    ("a message that is a number", "17", -32600, True),
    ("no jsonrpc member", '{"id":901,"method":"ping"}', -32600, False),
    ("jsonrpc 1.0", '{"jsonrpc":"1.0","id":902,"method":"ping"}', -32600, False),
    ("an id that is null", '{"jsonrpc":"2.0","id":null,"method":"ping"}', -32600, True),
    ("an id that is a fraction", '{"jsonrpc":"2.0","id":1.5,"method":"ping"}', -32600, True),
    ("no method", '{"jsonrpc":"2.0","id":903}', -32600, False),
    ("params that are a list", '{"jsonrpc":"2.0","id":904,"method":"tools/list","params":[1]}', -32602, False),
    ("a method the server does not have", '{"jsonrpc":"2.0","id":905,"method":"resources/list"}', -32601, False),
    ("tools/call for a tool that is not there", '{"jsonrpc":"2.0","id":906,"method":"tools/call","params":{"name":"no_such_tool","arguments":{}}}', -32602, False),
    ("tools/call without a name", '{"jsonrpc":"2.0","id":907,"method":"tools/call","params":{"arguments":{}}}', -32602, False),
    ("tools/call with arguments that are a text", '{"jsonrpc":"2.0","id":908,"method":"tools/call","params":{"name":"journal","arguments":"x"}}', -32602, False),
    ("_meta that is a text", '{"jsonrpc":"2.0","id":909,"method":"tools/list","params":{"_meta":"x"}}', -32602, False),
):
    m = raw(text)
    want_id = None if null_id else json.loads(text)["id"]
    check("malformed: %s is %d" % (name, code), m.get("error", {}).get("code") == code and m.get("id", "missing") == want_id, m.get("error", {}).get("message"))
s.p.stdin.write(b'{"jsonrpc":"2.0","id":910,"method":"ping","params":{"x":"\xff\xfe"}}\n')
s.p.stdin.flush()
m = s.recv() or {}
check("malformed: text that is not UTF-8 is -32700", m.get("error", {}).get("code") == -32700 and m.get("id", "missing") is None, m.get("error", {}).get("message"))
s.p.stdin.write(b'{"jsonrpc":"2.0","id":911,"method":"ping","params":{"x":"' + b"a" * (17 << 20) + b'"}}\n')
s.p.stdin.flush()
m = s.recv() or {}
check("malformed: a line longer than 16 MiB is -32600, and the server goes on", m.get("error", {}).get("code") == -32600 and m.get("id", "missing") is None and s.rpc("ping").get("result") == {}, m.get("error", {}).get("message"))
m = raw('{"jsonrpc":"2.0","id":"text-id","method":"ping"}')
check("an id that is a text comes back as that text", m.get("id") == "text-id" and m.get("result") == {})
s.send_raw('{"jsonrpc":"2.0","id":77,"result":{}}')  # a response nobody asked for: not answered
s.send_raw('{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":3}}')
r = s.rpc("ping")
check("a response and a notification get no answer", r.get("result") == {})

# ---- 2. the protocol, 2026-07-28 ------------------------------------------------------------------------------------
meta = {PV: MODERN, CC: {}, CI: {"name": "modern-partner", "version": "2"}}
m = Server(settings("ApplyAndShow"))
r = m.rpc("server/discover", modern=meta)
res = r.get("result", {})
check("2026-07-28: server/discover without any initialize: versions, capabilities, name, cache hints",
      res.get("resultType") == "complete" and res.get("supportedVersions") == [MODERN] and res.get("capabilities") == {"tools": {"listChanged": False}} and res.get("_meta", {}).get(SI, {}).get("name") == "stereo-werkkzeug" and isinstance(res.get("ttlMs"), int) and res.get("cacheScope") in ("public", "private"), res.get("supportedVersions"))
r = m.rpc("tools/list", modern=meta)
res = r.get("result", {})
check("2026-07-28: tools/list is the same 33 tools, a complete result with cache hints",
      res.get("resultType") == "complete" and [t["name"] for t in res.get("tools", [])] == names and isinstance(res.get("ttlMs"), int) and res.get("cacheScope") == "private")
r = m.rpc("tools/list", modern={PV: "1900-01-01", CC: {}})
e = r.get("error", {})
check("2026-07-28: a version it does not serve is -32022 with the versions it does", e.get("code") == -32022 and e.get("data", {}).get("requested") == "1900-01-01" and MODERN in e.get("data", {}).get("supported", []), e.get("data"))
r = m.rpc("tools/list", modern={PV: MODERN})
check("2026-07-28: a request without clientCapabilities is -32602", r.get("error", {}).get("code") == -32602)
r = m.rpc("server/discover")
check("2026-07-28: server/discover without _meta is -32602", r.get("error", {}).get("code") == -32602)
r = m.rpc("ping", modern=meta)
check("2026-07-28: ping, removed from this revision, is -32601", r.get("error", {}).get("code") == -32601)
r = m.rpc("initialize", {"protocolVersion": MODERN, "capabilities": {}, "clientInfo": {"name": "x", "version": "1"}}, modern=meta)
check("2026-07-28: initialize is not a method of this revision, -32601", r.get("error", {}).get("code") == -32601)
r = m.call("project_info", modern=meta)
check("2026-07-28: a tool call needs no handshake and is a complete result", r.get("resultType") == "complete" and r.get("isError") is False and r.get("structuredContent", {}).get("operators") == 29347)
tex_m = [t for t in m.call("list_textures", {"contains": TEXTURE}, modern=meta)["structuredContent"]["textures"] if t["name"] == TEXTURE][0]["id"]
r = m.call("rename_operator", {"id": tex_m, "name": TEXTURE + ".b"}, modern=meta)
j = m.call("journal", modern=meta)["structuredContent"]
check("2026-07-28: the step is signed with the name the request itself carries", r.get("structuredContent", {}).get("outcome") == "applied" and j["steps"][0]["author"] == "modern-partner" and j["steps"][0]["by"] == "partner", j["steps"])
r = m.call("rename_operator", {"id": tex_m, "name": TEXTURE + ".c"}, modern={PV: MODERN, CC: {}})
j = m.call("journal", modern=meta)["structuredContent"]
check("2026-07-28: a request that names no client is signed \"an unnamed partner\", and the answer says so", r.get("structuredContent", {}).get("author") == "an unnamed partner" and j["steps"][1]["author"] == "an unnamed partner")
check("2026-07-28: every line was one well-formed message", not m.bad_lines, m.bad_lines)
check("the server ends when standard input closes", m.close() == 0)

# ---- 3. reading the project ---------------------------------------------------------------------------------------
info = s.data("project_info")
check("project_info: kkrieger.k as it is (version 13, 217 pages, 29,347 operators, 854 named textures)",
      (info.get("format_version"), info.get("pages"), info.get("operators"), info.get("named_textures")) == (13, 217, 29347, 854))
check("project_info: the SHA-256 of what would be written is the SHA-256 of the file on disk", info.get("sha256_as_it_would_be_written") == ORIGINAL, ORIGINAL)
check("project_info: no way of working is chosen, and none is assumed", info.get("partner_mode") == "not chosen")
pages = s.data("list_pages")["pages"]
check("list_pages: 217 pages whose operator counts add up to 29,347", len(pages) == 217 and sum(p["operators"] for p in pages) == 29347)
big = max(pages, key=lambda p: p["operators"])
got, off = [], 0
while off is not None:
    part = s.data("list_operators", {"page": big["page"], "offset": off, "limit": 150})
    got += part["operators"]
    off = part.get("next_offset")
check("list_operators: the largest page read in parts gives every operator once", len(got) == big["operators"] and len(set(o["id"] for o in got)) == len(got), "page %d, %d operators" % (big["page"], len(got)))
tex, hscb = find_hscb(s)
check("read_operator: an HSCB above %s has the panel's four names" % TEXTURE, sorted(hscb["parameters"]) == ["Brightness", "Contrast", "Hue", "Saturation"], hscb["parameters"])
d = s.data("describe_class", {"class": "HSCB"})
check("describe_class: the schema's names are the parameters' names, made from the table",
      sorted(d["values_schema"]["properties"]) == sorted(p["name"] for p in d["parameters"]) == sorted(hscb["parameters"]) and d["values_schema"]["properties"]["Brightness"]["type"] == "number", d["values_schema"]["properties"]["Brightness"])
ref = {}
for line in open(os.path.join(HERE, "reference", "kkrieger-854.tsv"), encoding="latin-1"):
    if not line.startswith("#"):
        f = line.rstrip("\n").split("\t")
        ref[f[3]] = f[0]
r = s.call("draw_texture", {"texture": TEXTURE})
before = r.get("structuredContent", {}).get("sha256")
check("draw_texture: the checksum is the reference table's line for this texture", before == ref.get(TEXTURE), before)
image = [c for c in r.get("content", []) if c.get("type") == "image"]
w, h, px = png_pixels(base64.b64decode(image[0]["data"])) if image else (0, 0, b"")
check("draw_texture: the PNG it sends decodes to the pixels the checksum names", bool(image) and image[0]["mimeType"] == "image/png" and hashlib.sha256(struct.pack("<ii", w, h) + px).hexdigest() == before, "%dx%d" % (w, h))
damaged = bytearray(px)
damaged[1000] ^= 1
check("control: one changed bit in the decoded picture is found", hashlib.sha256(struct.pack("<ii", w, h) + bytes(damaged)).hexdigest() != before)
check("draw_texture: by id and by name are the same picture", sha_of(s, tex) == before)
g = s.data("export_texture", {"texture": TEXTURE})
check("export_texture: the typed text is what `wz graph` prints", g.get("graph", "").encode("latin-1") == wz("graph", K, TEXTURE).stdout)
g = s.data("export_texture", {"texture": TEXTURE, "form": "packed"})
wz("graph", K, TEXTURE, os.path.join(T, "t.stg"))
check("export_texture: the packed graph is the bytes `wz graph` writes", base64.b64decode(g.get("base64", "")) == open(os.path.join(T, "t.stg"), "rb").read())
say = s.refusal("export_project_text")
check("export_project_text: a text longer than the limit is refused with its size", "more than max_bytes" in say, say)
g = s.data("export_project_text", {"max_bytes": 64 << 20})
check("export_project_text: the text is what `wz text --labels` prints", g.get("text", "").encode("latin-1") == wz("text", K, "--labels").stdout, "%s bytes" % g.get("bytes"))

# every class of the table: its parameters' names are each one line, and the schema has exactly those names
t = Server(settings(), extra=["--calls-per-10s", "512"])
t.init()
all_classes = t.data("list_classes")["classes"]
wrong = []
for cl in all_classes:
    dc = t.data("describe_class", {"class": cl["class"]})
    ns = [q["name"] for q in dc.get("parameters", [])]
    if len(set(ns)) != len(ns) or sorted(ns) != sorted(dc.get("values_schema", {}).get("properties", {})) or "" in ns:
        wrong.append(cl["class"])
check("describe_class: all 267 classes: every parameter name is one line of the panel, and the schema names the same", len(all_classes) == 267 and not wrong and not t.bad_lines, wrong or t.bad_lines)
blur = t.data("describe_class", {"class": "Blur"})
passes = [q for q in blur["parameters"] if q["name"] == "Passes"]
check("describe_class: a label the panel has twice for one word (Blur's Passes) is one parameter, and the second line is said", len(passes) == 1 and passes[0].get("further_panel_lines_for_the_same_words") == 1, passes)
t.close()

# what a tool refuses is a result with isError, and a sentence
for name, tool, args, fragment in (
    ("an argument the tool does not have", "read_operator", {"id": tex, "colour": 1}, 'has no argument "colour"'),
    ("an argument of the wrong kind", "read_operator", {"id": "seven"}, "must be a whole number"),
    ("a missing argument", "read_operator", {}, 'needs the argument "id"'),
    ("an operator that is not there", "read_operator", {"id": 4000000000}, "no operator has the id"),
    ("a texture that is not there", "draw_texture", {"texture": "no.such.texture"}, "no named texture is called"),
    ("a class that is not there", "describe_class", {"class": "Perlim"}, "no class named"),
    ("a page that is not there", "list_operators", {"page": 217}, "must be from 0 to 216"),
    ("a font that is not on this machine", "list_glyphs", {"font": "No Such Font/Regular"}, "is not on this machine"),
    ("a glyph placed from a font that is not on this machine", "place_glyph", {"font": "No Such Font/Regular", "character": "U+2744", "name": "x"}, "is not on this machine"),
):
    say = s.refusal(tool, args)
    check("refused with a sentence: %s" % name, fragment in say, say)

# Text is drawn with this machine's fonts (the font index of SWZ_FONTINDEX); the answer says which font drew it
r = s.data("draw_texture", {"texture": "0.wood.crate01", "picture": "none"})
check("a texture with a Text operator is drawn, and the answer says which font drew its text",
      r.get("text_operators_handed_on") == 0 and ("stands in for arial" in r.get("notes", "") or "Arial" in r.get("notes", "")), r)
fl = s.data("list_fonts", {"drawings_only": True, "limit": 5})
check("list_fonts: fonts of drawings, each with the licence class the font itself states",
      fl.get("returned", 0) >= 1 and all(f["font_of_drawings"] and f["licence_class"] for f in fl["fonts"]), fl)
fl2 = s.data("list_fonts", {"contains": "DejaVu Sans/Book"})
check("list_fonts: a font by its name, each font once", fl2.get("returned") == 1 and fl2["fonts"][0]["font"] == "DejaVu Sans/Book" and not fl2["fonts"][0]["font_of_drawings"], fl2)
gl = s.data("list_glyphs", {"font": "DejaVu Sans/Book", "contains": "2744", "limit": 10})
check("list_glyphs: a font's characters with the names the font gives their glyphs, drawings marked",
      any(g["character"] == "U+2744" and g["drawing"] for g in gl.get("glyphs", [])), gl)

# ---- 4. no way of working chosen: every change is refused ------------------------------------------------------------
value = hscb["parameters"]["Brightness"]
change = {"id": hscb["id"], "values": {"Brightness": value * 0.5}, "why": "the proof's one change"}
say = s.refusal("set_parameters", change)
check("no way chosen: the change is refused, and the sentence offers all three ways",
      "has not yet chosen" in say and all(x in say for x in ("apply and show", "suggest only", "ask each time")), say)
check("no way chosen: nothing changed (the project's bytes, the picture, the journal)",
      project_sha(s) == ORIGINAL and sha_of(s, tex) == before and s.data("journal")["steps"] == [])
say = s.refusal("undo")
check("no way chosen: undo is refused too", "has not yet chosen" in say, say)
check("no way chosen: the server did not write a settings file", not os.path.exists(s.p.args[4]))
check("2025-11-25: every line was one well-formed message", not s.bad_lines, s.bad_lines)
s.close()
bad = settings("Automatic")
s = Server(bad)
s.init()
say = s.refusal("set_parameters", change)
check("a settings file naming a way the server does not know: refused, nothing assumed", "does not know" in say and "Automatic" in say, say)
check("the settings file is as the person left it", "Mode=Automatic" in open(bad).read())
s.close()

# ---- 5. apply and show ---------------------------------------------------------------------------------------------
s = Server(settings("ApplyAndShow"))
s.init()
r = s.data("set_parameters", change)
after = sha_of(s, tex)
j = s.data("journal")
check("apply and show: the change is applied under the partner's name, with its reason",
      r.get("outcome") == "applied" and len(j["steps"]) == 1 and j["steps"][0]["by"] == "partner" and j["steps"][0]["author"] == "proof-partner" and j["steps"][0]["state"] == "applied" and "the proof's one change" in j["steps"][0]["label"], j["steps"])
check("apply and show: the picture and the project's bytes changed", after != before and project_sha(s) != ORIGINAL, after)
check("apply and show: the operator holds the new value", abs(s.data("read_operator", {"id": hscb["id"]})["parameters"]["Brightness"] - value * 0.5) < 1e-6)
r = s.data("set_parameters", change)
check("apply and show: setting the same value again records no step", r.get("outcome") == "nothing changed" and len(s.data("journal")["steps"]) == 1)
# a glyph as a seed: one step, a named procedure on a page of its own, undone like any other
seed_before = project_sha(s)
r = s.data("place_glyph", {"font": "DejaVu Sans/Book", "character": "U+2744", "name": "proof.seed", "why": "a seed"})
check("apply and show: a glyph is placed as a seed, and the answer says what its Text costs in bytes",
      r.get("outcome") == "applied" and r.get("text_bytes") == 67 and r.get("procedure") and r.get("character") == "U+2744", r)
d1 = s.data("draw_texture", {"texture": "proof.seed", "picture": "none"})
check("the seed is drawn with its font: 512 by 512, no Text handed on, the font named in the notes",
      d1.get("width") == 512 and d1.get("text_operators_handed_on") == 0 and "DejaVu Sans" in d1.get("notes", ""), d1)
check("the seed is taken back like any other step: the project's bytes are what they were", s.data("undo").get("outcome") == "undone" and project_sha(s) == seed_before)
r = s.data("undo")
check("apply and show: the partner undoes its own step: the picture and the bytes are the original's",
      r.get("outcome") == "undone" and sha_of(s, tex) == before and project_sha(s) == ORIGINAL)
say = s.refusal("undo")
check("apply and show: nothing more to undo is said", "nothing to undo" in say, say)
# every other change, each one step, each undone
steps = [
    ("rename_operator", {"id": hscb["id"], "name": "proof.hscb"}),
    ("place_operator", {"id": hscb["id"], "x": hscb["x"] + 40}),
    ("set_bypass", {"id": hscb["id"], "on": True}),
    ("set_hidden", {"id": hscb["id"], "on": True}),
    ("add_operator", {"class": "Flat", "page": 0, "x": 2, "y": 3, "name": "proof.flat"}),
    ("add_page", {"name": "proof page"}),
    ("rename_page", {"page": 0, "name": "renamed"}),
    ("remove_operator", {"id": hscb["id"]}),
    ("remove_page", {"page": 1}),
]
outcomes = [s.data(tool, args).get("outcome") for tool, args in steps]
new_flat = [t for t in s.data("list_textures", {"contains": "proof.flat"})["textures"]]
flat_sha = sha_of(s, "proof.flat") if new_flat else None
check("apply and show: nine other kinds of change are each one applied step", outcomes == ["applied"] * 9 and len(s.data("journal")["steps"]) == 9, outcomes)
check("apply and show: an added Flat operator with a name is a texture and draws", bool(new_flat) and isinstance(flat_sha, str), flat_sha)
undone = [s.data("undo").get("outcome") for _ in steps]
check("apply and show: all nine undone, the project's bytes are the original's", undone == ["undone"] * 9 and project_sha(s) == ORIGINAL)
# links and strings: found by walking, changed, read back, undone
def first_with(s, start, key):
    queue, seen = [start], set()
    while queue:
        x = queue.pop(0)
        if x in seen:
            continue
        seen.add(x)
        o = s.data("read_operator", {"id": x})
        if o[key]:
            return o
        queue += o["inputs"]
    return None

linked = first_with(s, tex, "links")
r = s.data("set_link", {"id": linked["id"], "index": 0, "name": "proof.link"})
check("apply and show: a link is set, read back and undone", r.get("outcome") == "applied" and s.data("read_operator", {"id": linked["id"]})["links"][0] == "proof.link" and s.data("undo").get("outcome") == "undone" and s.data("read_operator", {"id": linked["id"]})["links"] == linked["links"], linked["links"])
crate = [t for t in s.data("list_textures", {"contains": "0.wood.crate01"})["textures"] if t["name"] == "0.wood.crate01"][0]["id"]
worded = first_with(s, crate, "strings")
r = s.data("set_string", {"id": worded["id"], "index": 0, "text": "proof"})
check("apply and show: a string is set, read back and undone", r.get("outcome") == "applied" and s.data("read_operator", {"id": worded["id"]})["strings"][0] == "proof" and s.data("undo").get("outcome") == "undone" and s.data("read_operator", {"id": worded["id"]})["strings"] == worded["strings"] and project_sha(s) == ORIGINAL, worded["strings"])
for name, tool, args, fragment in (
    ("a parameter the class does not have", "set_parameters", {"id": hscb["id"], "values": {"Brightnes": 1}}, "has no parameter named"),
    ("a text where a number belongs", "set_parameters", {"id": hscb["id"], "values": {"Brightness": "bright"}}, "is a decimal number"),
    ("a number outside the panel's range", "set_parameters", {"id": hscb["id"], "values": {"Brightness": 65}}, "werkkzeug3's panel takes 0 to 64"),
    ("a word that is no number", "set_parameters", {"id": hscb["id"], "values": {"Brightness": "0x7fc00000"}}, "is not a number"),
    ("a name the project's text cannot hold", "rename_operator", {"id": hscb["id"], "name": "café €"}, "U+20AC"),
    ("a reason of two lines", "set_bypass", {"id": hscb["id"], "on": True, "why": "one\ntwo"}, "must be one line"),
):
    say = s.refusal(tool, args)
    check("refused with a sentence: %s" % name, fragment in say, say)
check("apply and show: the refused changes left no step and no open step", project_sha(s) == ORIGINAL and s.data("journal")["journal"]["applied"] == 0)

# stereo: the project's stereo values through the same tools, each change a journalled step under the partner's name
st = s.data("read_stereo")
check("stereo: the opened project is not stereo, and says what that means for its file", st.get("kind") == "none" and "werkkzeug3" in st.get("said", ""), st)
say = s.refusal("draw_stereo")
check("stereo: drawing two eyes of a project that is not stereo is refused with the core's sentence", "is not stereo" in say, say)
say = s.refusal("set_stereo", {"kind": "photograph"})
check("stereo: only the person names a photograph", "only the person names a stereo photograph" in say, say)
say = s.refusal("set_stereo", {"kind": "relief", "left": tex})
check("stereo: an argument of another kind is said", "belongs to the kinds" in say, say)
say = s.refusal("set_stereo", {"kind": "relief", "picture": tex, "relief_is_brightness": True, "behind": -1})
check("stereo: a depth that is no distance is refused when it is set, and leaves no step", "0 or more" in say and project_sha(s) == ORIGINAL, say)
say = s.refusal("fit_picture", {"picture": "chosen"})
check("fit_picture: without a window the fit is refused with where it works, and nothing is changed", "works in the person's editor" in say and project_sha(s) == ORIGINAL, say)
say = s.refusal("fit_picture", {"picture": "photograph"})
check("fit_picture: a project without a stereo photograph says that only the person names one", "only the person names one" in say, say)
say = s.refusal("fit_picture", {"picture": "/home/person/wall.jpg"})
check("fit_picture: a partner names no file", "is \"chosen\"" in say and "\"photograph\"" in say, say)
say = s.refusal("fit_picture", {"picture": "chosen", "kind": "bark"})
check("fit_picture: a partner cannot say what the picture shows (a kind is the person's, in How to Fit), and nothing is changed",
      "only the person says it" in say and "kind" in say and project_sha(s) == ORIGINAL, say)
say = s.refusal("fit_picture", {"script": "v0 Noise - 1"})
check("fit_picture: a partner writes no procedure (an argument the tool does not have is said)", "script" in say, say)
r = s.data("set_stereo", {"kind": "relief", "picture": tex, "relief_is_brightness": True, "behind": 60, "why": "the bricks' own brightness as their relief"})
st = s.data("read_stereo")
j = s.data("journal")["steps"]
check("stereo: a picture and its own brightness as the relief, one applied step under the partner's name with its reason",
      r.get("outcome") == "applied" and st.get("kind") == "relief" and st.get("picture") == tex and st.get("relief_is_brightness") is True and st.get("behind") == 60 and st.get("front") == 0
      and len(j) == 1 and j[0]["author"] == "proof-partner" and "the bricks' own brightness" in j[0]["label"], (r.get("outcome"), st, j[-1:]))
check("stereo: the project's bytes changed", project_sha(s) != ORIGINAL)
r = s.call("draw_stereo", {"eye_width": 1920})
d = r.get("structuredContent", {})
image = [c for c in r.get("content", []) if c.get("type") == "image"]
png = base64.b64decode(image[0]["data"]) if image else b""
check("stereo: the two eyes come back as one PNG with sTER right after its header, the left eye first, with the parallax in pixels",
      d.get("eye_width", 0) > 0 and d.get("parallax_behind_px") == 60 and png[:8] == b"\x89PNG\r\n\x1a\n" and png[37:41] == b"sTER" and png[41:42] == b"\x01"
      and "left eye first" in d.get("layout", ""), (d, png[33:42]))
d2 = s.data("draw_stereo", {"eye_width": 960, "picture": "none"})
check("stereo: in an eye half as wide the parallax is half, and without a picture only the checksum is sent", d2.get("parallax_behind_px") == d.get("parallax_behind_px") / 2 and d2.get("sha256") != d.get("sha256"), d2)
r = s.data("set_stereo", {"kind": "pair", "left": tex, "right": tex})
st = s.data("read_stereo")
check("stereo: two procedures, the left and the right eye named", r.get("outcome") == "applied" and st.get("kind") == "pair" and st.get("left") == tex and st.get("right") == tex, st)
d3 = s.data("draw_stereo", {"picture": "none"})
check("stereo: a pair is each operator's own picture side by side, no parallax worked out", d3.get("parallax_behind_px") == 0 and d3.get("eye_width") == d.get("eye_width"), d3)
undone = [s.data("undo").get("outcome") for _ in range(2)]
check("stereo: both steps undone, the project's bytes are the original's and it is not stereo", undone == ["undone"] * 2 and project_sha(s) == ORIGINAL and s.data("read_stereo").get("kind") == "none", undone)

# the material view: the texture on an object, a real 3D scene drawn with two cameras
time.sleep(10.5)  # the server takes 120 calls in ten seconds; this part starts with a fresh count
r = s.call("draw_material", {"texture": tex, "shape": "sphere", "eye_width": 256})
d = r.get("structuredContent", {})
image = [c for c in r.get("content", []) if c.get("type") == "image"]
png = base64.b64decode(image[0]["data"]) if image else b""
sc = d.get("scene", {})
want_front = sc.get("cameras_apart", 0) * (sc.get("camera_distance", 0) / (sc.get("camera_distance", 1) - sc.get("sphere_radius", 0)) - 1) * 256 / (2 * sc.get("window_half_height", 1))
check("material: the texture on a sphere comes back as the two eyes side by side in a PNG with sTER, with the scene's numbers; the sphere's nearest point lies where those numbers put it (%.3f px in front)" % want_front,
      d.get("cameras") == 2 and d.get("eye_width") == 256 and d.get("eye_height") == 256 and png[:8] == b"\x89PNG\r\n\x1a\n" and png[37:41] == b"sTER" and "parallel" in sc.get("axes", "")
      and abs(d.get("parallax_front_px", 0) - want_front) < 0.01 and d.get("parallax_behind_px", 0) > 0, (d, png[33:42]))
d1 = s.data("draw_material", {"texture": tex, "shape": "sphere", "eye_width": 256, "one_camera": True, "picture": "none"})
check("material: with one camera the two halves are one picture and nothing lies in front or behind", d1.get("cameras") == 1 and d1.get("parallax_front_px") == 0 and d1.get("parallax_behind_px") == 0 and d1.get("sha256") != d.get("sha256"), d1)
dc = s.data("draw_material", {"texture": tex, "shape": "cube", "eye_width": 256, "picture": "none"})
check("material: a cube is another picture, nearer than the sphere at its nearest corner", dc.get("shape") == "cube" and dc.get("sha256") != d.get("sha256") and dc.get("parallax_front_px", 0) > d.get("parallax_front_px", 0), dc)
say = s.refusal("draw_material", {"texture": tex, "shape": "torus"})
check("material: a shape it does not have is said with the shapes it has", "\"sphere\", \"plane\" or \"cube\"" in say, say)
say = s.refusal("draw_material", {"texture": tex, "relief_from": "depth"})
check("material: where the relief is read from is the rule, the brightness or the alpha", "\"brightness\" or \"alpha\"" in say, say)
da = s.data("draw_material", {"texture": tex, "eye_width": 64, "relief_from": "alpha", "picture": "none"})
db = s.data("draw_material", {"texture": tex, "eye_width": 64, "relief_from": "brightness", "picture": "none"})
dr = s.data("draw_material", {"texture": tex, "eye_width": 64, "picture": "none"})
check("material: a werkkzeug3 texture's relief is its brightness by the rule; read from its alpha (which holds no height) the picture is another", dr.get("sha256") == db.get("sha256") and da.get("sha256") != db.get("sha256"), (da.get("sha256"), db.get("sha256")))
say = s.refusal("draw_material", {"texture": tex, "relief": 0.9})
check("material: a relief deeper than half the radius is refused with the core's sentence", "outside 0..0.5" in say, say)
check("material: drawing changed nothing", project_sha(s) == ORIGINAL)

# the pictures' depth: 8 bits unless set, a journalled step, and the drawings then keep 16 bits
info = s.data("project_info")
r8 = s.data("draw_texture", {"texture": tex, "picture": "none"})
r = s.data("set_picture_depth", {"bits": 16, "why": "a height picture needs the fine steps"})
info16 = s.data("project_info")
r16 = s.call("draw_texture", {"texture": tex})
d16 = r16.get("structuredContent", {})
image = [c for c in r16.get("content", []) if c.get("type") == "image"]
png = base64.b64decode(image[0]["data"]) if image else b""
check("depth: the project starts at 8 bits a channel; set to 16 in one applied step, the drawing is a PNG of 16 bits whose sBIT says 15 are significant, and its checksum is another",
      info.get("bits_per_channel") == 8 and r8.get("bits_per_channel") == 8 and r.get("outcome") == "applied" and info16.get("bits_per_channel") == 16 and d16.get("bits_per_channel") == 16
      and png[24:25] == b"\x10" and png[37:41] == b"sBIT" and png[41:45] == b"\x0f\x0f\x0f\x0f" and d16.get("sha256") != r8.get("sha256"), (info.get("bits_per_channel"), r, d16, png[16:45]))
dm = s.call("draw_material", {"texture": tex, "eye_width": 64})
image = [c for c in dm.get("content", []) if c.get("type") == "image"]
png = base64.b64decode(image[0]["data"]) if image else b""
check("depth: the material view of a 16-bit project is a stereo PNG of 16 bits: sTER right after the header, then sBIT", dm.get("structuredContent", {}).get("bits_per_channel") == 16 and png[24:25] == b"\x10" and png[37:41] == b"sTER" and png[50:54] == b"sBIT", png[16:60])
say = s.refusal("set_picture_depth", {"bits": 12})
check("depth: a depth it does not have is said", "8 or 16" in say, say)
check("depth: the step undone, the project's bytes are the original's", s.data("undo").get("outcome") == "undone" and project_sha(s) == ORIGINAL and s.data("project_info").get("bits_per_channel") == 8)

# what a partner may ask of a fit is checked before anything runs
time.sleep(10.5)
say = s.refusal("fit_picture", {"picture": "chosen", "procedures": "5"})
check("fit_picture: a count of procedures it does not have is said with the counts it has", "\"4x2\"" in say and "\"16\"" in say and "\"32\"" in say, say)
say = s.refusal("fit_picture", {"picture": "chosen", "procedures": "4", "under": "4"})
check("fit_picture: a result is not laid over itself", "another count" in say, say)
say = s.refusal("fit_picture", {"picture": "chosen", "laid_by": "height"})
check("fit_picture: how a result is laid needs a result underneath", "need \"under\"" in say, say)
say = s.refusal("fit_picture", {"picture": "chosen", "ask_for": ["bevel", "rm -rf"]})
check("fit_picture: what is asked of the fitter is one of its own words, nothing else", "\"bevel\"" in say and "rm" not in say, say)
say = s.refusal("fit_picture", {"picture": "chosen", "procedures": "16", "under": "1", "laid_by": "height", "seam": "keep", "bands": "7", "ask_for": ["bevel"]})
check("fit_picture: a whole and valid request still needs the person's window", "works in the person's editor" in say, say)
# row 1022, continuation 4: the tone between tiles, the person's two choices, may be asked by a partner too
say = s.refusal("fit_picture", {"picture": "chosen", "procedures": "4", "tile_tone": "sideways"})
check("fit_picture: a tile tone it does not have is said with the two it has", "\"own\"" in say and "\"join\"" in say, say)
say = s.refusal("fit_picture", {"picture": "chosen", "join_tone": "photograph"})
check("fit_picture: the tone between tiles asked of one procedure is refused: it has no tiles", "has no tiles" in say, say)
say = s.refusal("fit_picture", {"picture": "chosen", "procedures": "32", "tile_tone": "join", "join_tone": "photograph"})
check("fit_picture: thirty-two procedures with both tone choices is a whole and valid request (it still needs the person's window)", "works in the person's editor" in say, say)
s.close()

# ---- 6. suggest only ------------------------------------------------------------------------------------------------
sock = os.path.join(T, "p1.sock")
s = Server(settings("SuggestOnly"), socket_path=sock)
s.init()
person = Person(sock)
check("the person's socket answers, and belongs to this user alone", person.greeting.startswith("ok: stereo-werkkzeug") and (os.stat(sock).st_mode & 0o077) == 0, person.greeting)
r = s.data("set_parameters", change)
j = s.data("journal")
check("suggest only: the change is kept as a suggestion", r.get("outcome") == "held" and j["journal"]["suggestion_waiting"] is True and j["steps"][0]["state"] == "a suggestion waiting for the person", r.get("said"))
check("suggest only: the project's bytes and the picture are unchanged", project_sha(s) == ORIGINAL and sha_of(s, tex) == before)
say = s.refusal("set_bypass", {"id": hscb["id"], "on": True})
check("suggest only: a second change waits for the person's answer", "waits for the person's answer" in say, say)
say = s.refusal("undo")
check("suggest only: a partner cannot answer or undo its own suggestion", "only the person" in say, say)
notice = person.line(5)
check("suggest only: the person's front end is told at once who suggests what", notice.startswith("event: a suggestion waits: proof-partner wants to: set Brightness"), notice)
st = person.cmd("status")
check("suggest only: the person sees who suggests what", "proof-partner" in st and "Brightness" in st, st)
took = person.cmd("take")
check("suggest only: the person takes it: the picture is the one \"apply and show\" drew", took.startswith("ok") and sha_of(s, tex) == after and project_sha(s) != ORIGINAL, took)
say = s.refusal("undo")
check("suggest only: the partner cannot undo what the person took", "only the person undoes" in say, say)
un = person.cmd("undo")
check("suggest only: the person undoes it: the bytes are the original's", un.startswith("ok") and project_sha(s) == ORIGINAL and sha_of(s, tex) == before, un)
r = s.data("set_parameters", change)
dropped = person.cmd("drop")
check("suggest only: a suggestion the person drops leaves the journal and the bytes as they were",
      r.get("outcome") == "held" and dropped.startswith("ok") and project_sha(s) == ORIGINAL and s.data("journal")["steps"] == [], dropped)
check("the person's side refuses what it does not know", person.cmd("explode").startswith("refused"))
# only the person saves
saved = os.path.join(T, "saved.k")
r = s.data("set_parameters", change)
person.cmd("take")
changed = project_sha(s)
sv = person.cmd("save " + saved)
check("only the person saves: the saved file is the changed project, and the opened file was not touched",
      sv.startswith("ok") and hashlib.sha256(open(saved, "rb").read()).hexdigest() == changed and changed != ORIGINAL and hashlib.sha256(open(K, "rb").read()).hexdigest() == ORIGINAL, sv)
check("the saved project reads back", wz("roundtrip", saved).returncode == 0)
check("suggest only: every line was one well-formed message", not s.bad_lines, s.bad_lines)
person.close()
s.close()

# ---- 7. ask each time ------------------------------------------------------------------------------------------------
sock = os.path.join(T, "p2.sock")
s = Server(settings("AskEachTime"), extra=["--ask-seconds", "3"], socket_path=sock)
s.init()
r = s.data("set_parameters", change)
check("ask each time, nobody to ask: the change waits as a suggestion and the project is unchanged",
      r.get("outcome") == "waiting" and "no editor" in r.get("said", "") and project_sha(s) == ORIGINAL, r.get("said"))
person = Person(sock)
person.cmd("drop")


def answer(with_what, box):
    box.append(person.line(20))  # the question
    box.append(person.cmd(with_what))


box = []
t = threading.Thread(target=answer, args=("take", box))
t.start()
r = s.data("set_parameters", change)
t.join()
check("ask each time: the person is asked with the partner's name and what it wants", len(box) == 2 and box[0].startswith("ask: proof-partner wants to: set Brightness"), box[:1])
check("ask each time: the person takes it, the call returns \"taken\", the picture is the changed one",
      r.get("outcome") == "taken" and sha_of(s, tex) == after and s.data("journal")["steps"][0]["author"] == "proof-partner", r.get("said"))
person.cmd("undo")
box = []
t = threading.Thread(target=answer, args=("drop", box))
t.start()
r = s.data("set_parameters", change)
t.join()
check("ask each time: the person drops it, the call returns \"dropped\", the bytes are the original's", r.get("outcome") == "dropped" and project_sha(s) == ORIGINAL, r.get("said"))
t0 = time.time()
r = s.data("set_parameters", change)
check("ask each time: a person who does not answer in the asking time leaves it waiting, and the call says so",
      r.get("outcome") == "waiting" and "has not answered" in r.get("said", "") and 2.5 < time.time() - t0 < 15 and project_sha(s) == ORIGINAL, "%.1f s" % (time.time() - t0))
check("ask each time: the answer still counts afterwards", person.line(1).startswith("ask:") and person.cmd("take").startswith("ok") and sha_of(s, tex) == after)
person.cmd("undo")
check("ask each time: undone by the person, the bytes are the original's", project_sha(s) == ORIGINAL)
person.close()
s.close()

# ---- 8. the choice is the person's, kept, and changeable ---------------------------------------------------------------
cfg = os.path.join(T, "config")
os.mkdir(cfg)
rc = os.path.join(cfg, "stereowerkkzeugrc")
env = dict(os.environ, XDG_CONFIG_HOME=cfg)
s = Server(rc)
s.init()
say = s.refusal("set_parameters", change)
asked = subprocess.run([os.path.join(B, "wz"), "partners"], env=env, stdout=subprocess.PIPE).stdout.decode()
check("the person is offered all three ways, and nothing is chosen by asking", all(x in asked for x in ("apply-and-show", "suggest-only", "ask-each-time", "not chosen yet")) and not os.path.exists(rc))
subprocess.run([os.path.join(B, "wz"), "partners", "apply-and-show"], env=env, stdout=subprocess.PIPE)
r = s.data("set_parameters", change)
check("the person chooses \"apply and show\": the same running server now applies", "has not yet chosen" in say and r.get("outcome") == "applied" and s.data("project_info")["partner_mode"] == "apply and show")
s.data("undo")
subprocess.run([os.path.join(B, "wz"), "partners", "suggest-only"], env=env, stdout=subprocess.PIPE)
r = s.data("set_parameters", change)
check("the person changes to \"suggest only\": the next change is held", r.get("outcome") == "held" and "Mode=SuggestOnly" in open(rc).read())
s.close()
s = Server(rc)
s.init()
r = s.data("set_parameters", change)
check("the choice is kept: a new server finds it", r.get("outcome") == "held")
s.close()
subprocess.run([os.path.join(B, "wz"), "partners", "forget"], env=env, stdout=subprocess.PIPE)
s = Server(rc)
s.init()
check("the person takes the choice back: changes are refused again", "has not yet chosen" in s.refusal("set_parameters", change))
s.close()

# ---- 9. limits ---------------------------------------------------------------------------------------------------------
s = Server(settings("ApplyAndShow"), extra=["--calls-per-10s", "3"])
s.init()
says = [s.refusal("journal") for _ in range(4)]
check("more calls than the server takes in ten seconds are refused with a sentence", says[:3] == ["", "", ""] and "Too many calls" in says[3], says[3])
s.close()
s = Server(settings("ApplyAndShow"), extra=["--memory-mb", "1"])
s.init()
say = s.refusal("draw_texture", {"texture": TEXTURE, "picture": "none"})
check("the memory limit of a drawing is said", "the limit is 1 MB" in say, say)
s.close()
r = subprocess.run([os.path.join(B, "swz-mcp"), "--project", os.path.join(T, "nothing.k"), "--settings", rc], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
check("a project that cannot be read: said on standard error, exit 1, nothing on standard output", r.returncode == 1 and b"cannot read" in r.stderr and r.stdout == b"")
open(os.path.join(T, "bad.k"), "w").write("not a project")
r = subprocess.run([os.path.join(B, "swz-mcp"), "--project", os.path.join(T, "bad.k"), "--settings", rc], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
check("a file that is no project: the core's sentence, exit 1", r.returncode == 1 and b"not a werkkzeug3 project" in r.stderr, r.stderr.decode()[:160].strip())

taken = os.path.join(T, "notes.txt")
open(taken, "w").write("the person's own file")
r = subprocess.run([os.path.join(B, "swz-mcp"), "--project", K, "--settings", rc, "--person-socket", taken], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
check("a socket path that is the person's own file: the server does not start and the file stays", r.returncode == 1 and b"Nothing was removed" in r.stderr and open(taken).read() == "the person's own file", r.stderr.decode()[:120].strip())

# ---- 10. after everything: the person's file -----------------------------------------------------------------------------
check("after every session the opened project file holds the bytes it had", hashlib.sha256(open(K, "rb").read()).hexdigest() == ORIGINAL)
shutil.rmtree(T, ignore_errors=True)
print("%d checks passed, %d failed" % (passed, failed))
sys.exit(1 if failed else 0)
