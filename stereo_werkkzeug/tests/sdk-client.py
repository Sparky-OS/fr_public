#!/usr/bin/env python3
"""The partners' server under the official MCP SDK's client.

  sdk-client.py BUILD_DIR [FR_PUBLIC_DIR] [--json OUT.json]

Runs the SDK's Client (the package `mcp`, by the Model Context Protocol project) against BUILD_DIR/swz-mcp in
the SDK's three ways of connecting (the legacy handshake, "auto", and the 2026-07-28 revision adopted
directly), each under the person's three ways of working and with none chosen: twelve sessions. What a
hand-written client accepts, the SDK may still refuse, so every answer here went through the SDK's own
validation; the checks then compare with something outside the server (the file's checksum, the reference
table, the journal read back).

Needs Python 3 with the `mcp` package. Prints one line per check and ends with the count; exit 1 when one
failed.
"""
import asyncio
import hashlib
import json
import os
import socket
import sys
import tempfile
import time
import warnings

import mcp
from mcp import Client, StdioServerParameters

HERE = os.path.dirname(os.path.abspath(__file__))
args = [a for a in sys.argv[1:] if not a.startswith("--")]
B = os.path.abspath(args[0])
FR = os.path.abspath(args[1]) if len(args) > 1 else os.path.dirname(os.path.dirname(HERE))
K = os.path.join(FR, "werkkzeug3", "data", "kkrieger.k")
OUT = sys.argv[sys.argv.index("--json") + 1] if "--json" in sys.argv else None
TEXTURE = "f.wall.bricks.01"
MODERN = "2026-07-28"
LEGACY = "2025-11-25"

passed = failed = 0
record = {"sdk": "mcp " + getattr(mcp, "__version__", ""), "sessions": []}


def check(name, good, detail=""):
    global passed, failed
    if good:
        passed += 1
        print("ok    %s%s" % (name, (": " + str(detail)[:200]) if detail != "" else ""))
    else:
        failed += 1
        print("FAIL  %s: %s" % (name, str(detail)[:700]))
    sys.stdout.flush()


class Person:
    """The person's side, as the editor holds it: one line out, one line back."""

    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        for _ in range(200):
            try:
                self.s.connect(path)
                break
            except OSError:
                time.sleep(0.05)
        self.f = self.s.makefile("rwb", buffering=0)
        self.s.settimeout(30)
        self.greeting = self.f.readline().decode()

    def cmd(self, text):
        self.f.write(text.encode() + b"\n")
        for _ in range(20):
            line = self.f.readline().decode().rstrip("\n")
            if line.startswith(("ok", "refused")) or line == "":
                return line
        return ""

    def wait_notice(self, head):
        for _ in range(20):
            line = self.f.readline().decode().rstrip("\n")
            if line.startswith(head) or line == "":
                return line
        return ""


def data(result):
    return result.structured_content or {}


def text(result):
    return result.content[0].text if result.content else ""


def reference():
    ref = {}
    for line in open(os.path.join(HERE, "reference", "kkrieger-854.tsv"), encoding="latin-1"):
        if not line.startswith("#"):
            f = line.rstrip("\n").split("\t")
            ref[f[3]] = f[0]
    return ref


async def find_hscb(c):
    tex = [t for t in data(await c.call_tool("list_textures", {"contains": TEXTURE}))["textures"] if t["name"] == TEXTURE][0]["id"]
    queue, seen = [tex], set()
    while queue:
        x = queue.pop(0)
        if x in seen:
            continue
        seen.add(x)
        o = data(await c.call_tool("read_operator", {"id": x}))
        if o["class"] == "HSCB":
            return tex, o
        queue += o["inputs"]
    raise SystemExit("no HSCB operator above " + TEXTURE)


async def session(connect, way, tmp, ref, file_sha):
    tag = "%s, %s" % (connect, way or "no way chosen")
    rc = os.path.join(tmp, "rc-%s-%s" % (connect, way))
    with open(rc, "w") as f:
        f.write("[Partners]\nMode=%s\n" % way if way else "[General]\n")
    sock = os.path.join(tmp, "p-%s-%s.sock" % (connect.replace(".", ""), way))
    params = StdioServerParameters(command=os.path.join(B, "swz-mcp"), args=["--project", K, "--settings", rc, "--person-socket", sock, "--ask-seconds", "20"])
    rec = {"connect": connect, "way": way}
    with warnings.catch_warnings(record=True) as caught:
        warnings.simplefilter("always")
        async with Client(params, mode=connect, client_info=mcp.Implementation(name="sdk-proof-partner", version="1"), read_timeout_seconds=120) as c:
            rec["protocol_version"] = c.protocol_version
            rec["server"] = c.server_info.model_dump(exclude_none=True) if c.server_info else None
            rec["capabilities"] = c.server_capabilities.model_dump(exclude_none=True)
            want = LEGACY if connect == "legacy" else MODERN
            check("%s: the SDK negotiated %s" % (tag, want), c.protocol_version == want, c.protocol_version)
            if connect != MODERN:  # a client that adopts a version never asks the server who it is
                check("%s: the server names itself" % tag, c.server_info is not None and c.server_info.name == "stereo-werkkzeug", rec["server"])
                check("%s: tools are the only capability it declares" % tag, set(rec["capabilities"]) == {"tools"}, rec["capabilities"])
            tools = (await c.list_tools()).tools
            rec["tools"] = len(tools)
            check("%s: tools/list passes the SDK's validation, 28 tools, each with a schema" % tag,
                  len(tools) == 28 and all(t.input_schema.get("type") == "object" for t in tools), len(tools))
            info = data(await c.call_tool("project_info", {}))
            check("%s: project_info gives the file's own SHA-256" % tag, info.get("sha256_as_it_would_be_written") == file_sha, info.get("sha256"))
            tex, hscb = await find_hscb(c)
            before = data(await c.call_tool("draw_texture", {"texture": TEXTURE, "picture": "none"})).get("sha256")
            check("%s: the texture draws to the reference table's checksum" % tag, before == ref.get(TEXTURE), before)
            r = await c.call_tool("read_operator", {"id": 4000000000})
            check("%s: a tool's refusal is a result with isError and a sentence" % tag, r.is_error is True and "no operator has the id" in text(r), text(r))
            try:
                await c.call_tool("no_such_tool", {})
                check("%s: an unknown tool is a protocol error" % tag, False, "no error raised")
            except mcp.MCPError as e:
                check("%s: an unknown tool is the protocol's error -32602" % tag, e.error.code == -32602, e.error)
            value = hscb["parameters"]["Brightness"]
            change = {"id": hscb["id"], "values": {"Brightness": value * 0.5}, "why": "the SDK proof's one change"}
            if way is None:
                r = await c.call_tool("set_parameters", change)
                check("%s: a change is refused, with all three ways offered" % tag,
                      r.is_error is True and all(w in text(r) for w in ("apply and show", "suggest only", "ask each time")), text(r))
                check("%s: nothing changed" % tag, data(await c.call_tool("project_info", {})).get("sha256_as_it_would_be_written") == file_sha)
            elif way == "ApplyAndShow":
                r = data(await c.call_tool("set_parameters", change))
                after = data(await c.call_tool("draw_texture", {"texture": TEXTURE, "picture": "none"})).get("sha256")
                check("%s: the change is applied and the picture is another" % tag, r.get("outcome") == "applied" and after not in (None, before), r.get("outcome"))
                j = data(await c.call_tool("journal", {}))
                check("%s: the journal's step carries the SDK client's own name" % tag, j["steps"][-1]["author"] == "sdk-proof-partner" and j["steps"][-1]["by"] == "partner", j["steps"][-1])
                r = data(await c.call_tool("undo", {}))
                back = data(await c.call_tool("draw_texture", {"texture": TEXTURE, "picture": "none"})).get("sha256")
                check("%s: undone, the picture and the file's bytes are the first ones" % tag,
                      r.get("outcome") == "undone" and back == before and data(await c.call_tool("project_info", {})).get("sha256_as_it_would_be_written") == file_sha, back)
            elif way == "SuggestOnly":
                person = Person(sock)
                r = data(await c.call_tool("set_parameters", change))
                held = data(await c.call_tool("draw_texture", {"texture": TEXTURE, "picture": "none"})).get("sha256")
                check("%s: the change is held and the picture is unchanged" % tag, r.get("outcome") == "held" and held == before, r.get("outcome"))
                answer = person.cmd("take")
                after = data(await c.call_tool("draw_texture", {"texture": TEXTURE, "picture": "none"})).get("sha256")
                check("%s: the person takes it and the picture is another" % tag, answer.startswith("ok") and after not in (None, before), answer)
                answer = person.cmd("undo")
                check("%s: the person undoes it, back to the first bytes" % tag,
                      answer.startswith("ok") and data(await c.call_tool("project_info", {})).get("sha256_as_it_would_be_written") == file_sha, answer)
                person.s.close()
            else:
                person = Person(sock)
                call = asyncio.ensure_future(c.call_tool("set_parameters", change))
                notice = await asyncio.get_event_loop().run_in_executor(None, person.wait_notice, "ask")
                check("%s: the person is asked, by the partner's name" % tag, "sdk-proof-partner wants to" in notice, notice)
                answer = await asyncio.get_event_loop().run_in_executor(None, person.cmd, "drop")
                r = data(await call)
                check("%s: the person drops it; the partner is told and nothing changed" % tag,
                      answer.startswith("ok") and r.get("outcome") == "dropped" and data(await c.call_tool("project_info", {})).get("sha256_as_it_would_be_written") == file_sha, r.get("outcome"))
                person.s.close()
    rec["warnings"] = sorted(set(str(w.message)[:160] for w in caught))
    record["sessions"].append(rec)


async def main():
    ref = reference()
    file_sha = hashlib.sha256(open(K, "rb").read()).hexdigest()
    with tempfile.TemporaryDirectory() as tmp:
        for connect in ("legacy", "auto", MODERN):
            for way in (None, "ApplyAndShow", "SuggestOnly", "AskEachTime"):
                try:
                    await session(connect, way, tmp, ref, file_sha)
                except Exception as e:  # the SDK refused something: that is what this proof is for
                    check("%s, %s: the session ran to its end" % (connect, way or "no way chosen"), False, "%s: %s" % (type(e).__name__, e))
    check("the project file was never written", hashlib.sha256(open(K, "rb").read()).hexdigest() == file_sha)
    if OUT:
        json.dump(record, open(OUT, "w"), indent=1)
    print("%d checks passed, %d failed" % (passed, failed))
    sys.exit(1 if failed else 0)


asyncio.run(main())
