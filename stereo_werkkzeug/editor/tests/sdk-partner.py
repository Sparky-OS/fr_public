#!/usr/bin/env python3
"""A partner for the window's proof, under the official MCP SDK's client.

  sdk-partner.py SWZ_MCP FR_PUBLIC_DIR SOCKET SCENARIO [PAGE,PAGE...]

Starts SWZ_MCP attached to the editor's socket (swz-mcp --attach SOCKET), as an assistant would, and works on
the project the person has open: reads it, draws one texture, and halves the Brightness of the HSCB operator above it.
Under "partner-first" the first tries are refused (the person has not chosen yet) and it tries again until the
person has. Prints one JSON object: what it saw and how many of its own checks failed.
"""
import asyncio
import hashlib
import json
import os
import sys

import mcp
from mcp import Client, StdioServerParameters

SERVER, FR, SOCKET, SCENARIO = sys.argv[1:5]
K = os.path.join(FR, "werkkzeug3", "data", "kkrieger.k")
TEXTURE = "f.wall.bricks.01"
record = {"scenario": SCENARIO, "failed": 0, "checks": []}


def check(name, good, detail=""):
    record["checks"].append({"name": name, "ok": bool(good), "detail": str(detail)[:300]})
    if not good:
        record["failed"] += 1


def data(result):
    return result.structured_content or {}


def text(result):
    return result.content[0].text if result.content else ""


async def draws(c):
    """Draw every texture of some pages (their numbers are the sixth word), then the project's heaviest ones, as
    pictures, and say what each took: the editor draws them while its person goes on working."""
    import time
    pages = [int(x) for x in sys.argv[5].split(",")]
    textures, offset = [], 0
    while True:
        r = data(await c.call_tool("list_textures", {"offset": offset, "limit": 1000}))
        textures += r["textures"]
        if "next_offset" not in r:
            break
        offset = r["next_offset"]
    on_page = [t for t in textures if t["page"] in pages]
    heavy = sorted(textures, key=lambda t: -t["operators"])[:20]
    record["textures_in_project"] = len(textures)
    record["drawn"] = []
    started = time.monotonic()
    for t in on_page + heavy:
        t0 = time.monotonic()
        r = await c.call_tool("draw_texture", {"texture": t["id"], "picture": "png", "text_hands_on": True})
        d = data(r)
        picture = [x for x in r.content if getattr(x, "type", "") == "image"]
        record["drawn"].append({"name": t["name"], "id": t["id"], "page": t["page"], "operators": t["operators"], "refused": bool(r.is_error), "sha256": d.get("sha256"),
                                "seconds": d.get("seconds"), "width": d.get("width"), "call_seconds": round(time.monotonic() - t0, 4), "png_bytes": len(picture[0].data) * 3 // 4 if picture else 0,
                                "said": text(r)[:200] if r.is_error else ""})
    record["wall_seconds"] = round(time.monotonic() - started, 3)
    record["on_page"] = len(on_page)
    check("every texture of the page and the twenty heaviest came back as a picture", all(not x["refused"] and x["sha256"] and x["png_bytes"] > 100 for x in record["drawn"]),
          [x["name"] for x in record["drawn"] if x["refused"]])


async def fits(c):
    """Start the fitter on the picture the person chose. Before the person has chosen one the call is refused; the
    partner asks again until it is taken. It names no file and writes no procedure."""
    refusals, r = 0, None
    for _ in range(120):
        r = await c.call_tool("fit_picture", {"picture": "chosen", "why": "the proof's partner starts the fitter"})
        if not r.is_error:
            break
        refusals += 1
        record["refusal"] = text(r)
        open(SOCKET + ".first-refusal", "w").write(text(r))   # the proof's person chooses a picture once this is there
        await asyncio.sleep(0.5)
    record["refusals"] = refusals
    d = data(r)
    record["fit"] = d
    check("before the person chose a picture the fit was refused, and the refusal says that only the person chooses it",
          refusals > 0 and "Only the person chooses the picture" in record.get("refusal", ""), record.get("refusal"))
    if SCENARIO == "fit-partner":
        check("apply and show: the fit is applied under the partner's name, and the answer names the procedure and its page",
              d.get("outcome") == "applied" and d.get("procedure", 0) > 0 and d.get("page") == 1 and d.get("author") == "sdk-partner", d)
        o = data(await c.call_tool("read_operator", {"id": d.get("procedure", 0)}))
        check("the procedure's picture is an operator the partner can read and change like any other: a Shade named wall", o.get("class") == "Shade" and o.get("name") == "wall", o)
        p = data(await c.call_tool("draw_texture", {"texture": "wall", "picture": "none"}))
        check("the partner draws the fitted texture: 512 by 512", p.get("width") == 512 and p.get("height") == 512 and p.get("sha256"), p)
        record["fitted_sha256"] = p.get("sha256")
        ch = await c.call_tool("set_parameters", {"id": d.get("procedure", 0), "values": {"strength": 1.0}, "why": "a stronger light on the fitted wall"})
        check("the partner changes a fitted operator's parameter by its panel name, as a journalled step", not ch.is_error and data(ch).get("outcome") == "applied", text(ch)[:200])
        u = await c.call_tool("undo", {})
        record["undo"] = text(u)[:200]
    else:
        check("suggest only: the fit is kept as a suggestion", d.get("outcome") == "held", d)
    r2 = await c.call_tool("fit_picture", {"picture": "photograph"})
    check("a project without a stereo photograph: fitting it is refused, and only the person names one", r2.is_error and "only the person names one" in text(r2), text(r2))
    r3 = await c.call_tool("fit_picture", {"picture": "/home/person/wall.png"})
    check("a partner names no file", r3.is_error and "chosen" in text(r3), text(r3))
    r4 = await c.call_tool("fit_picture", {"picture": "chosen", "name": "a name that is far too long"})
    check("a name longer than 16 letters is refused with the reason", r4.is_error and "16 letters" in text(r4), text(r4))


async def pairs(c):
    """Draw the project's two eyes several times, as pictures: the editor draws them outside its window's thread."""
    import time
    record["pairs"] = []
    for k in range(6):
        t0 = time.monotonic()
        r = await c.call_tool("draw_stereo", {"picture": "png" if k % 2 == 0 else "none"})
        d = data(r)
        picture = [x for x in r.content if getattr(x, "type", "") == "image"]
        record["pairs"].append({"refused": bool(r.is_error), "sha256": d.get("sha256"), "eye_width": d.get("eye_width"), "eye_height": d.get("eye_height"), "behind": d.get("parallax_behind_px"),
                                "call_seconds": round(time.monotonic() - t0, 4), "png_bytes": len(picture[0].data) * 3 // 4 if picture else 0, "said": text(r)[:200] if r.is_error else ""})
    check("every call came back with the two eyes' checksum, and every second one with the stereo PNG",
          all(not p["refused"] and p["sha256"] for p in record["pairs"]) and all(p["png_bytes"] > 1000 for p in record["pairs"][0::2]), record["pairs"])
    check("the answers agree with each other", len(set(p["sha256"] for p in record["pairs"])) == 1 and len(set(p["eye_width"] for p in record["pairs"])) == 1, record["pairs"])
    # the material view through the same window: a texture on a cube, drawn by the editor outside its window's thread
    import base64
    textures = data(await c.call_tool("list_textures", {})).get("textures", [])
    r = await c.call_tool("draw_material", {"texture": textures[0]["id"], "shape": "cube", "eye_width": 128})
    d = data(r)
    picture = [x for x in r.content if getattr(x, "type", "") == "image"]
    png = base64.b64decode(picture[0].data) if picture else b""
    record["material"] = {"refused": bool(r.is_error), "cameras": d.get("cameras"), "eye_width": d.get("eye_width"), "front": d.get("parallax_front_px"), "behind": d.get("parallax_behind_px"), "png_bytes": len(png), "said": text(r)[:200] if r.is_error else ""}
    check("draw_material through the person's window: the texture on a cube, two cameras, a stereo PNG with sTER, the cube's nearest corner in front of the screen and the wall behind",
          not r.is_error and d.get("cameras") == 2 and d.get("eye_width") == 128 and png[37:41] == b"sTER" and d.get("parallax_front_px", 0) > 0 and d.get("parallax_behind_px", 0) > 0, record["material"])
    r1 = await c.call_tool("draw_material", {"texture": textures[0]["id"], "shape": "cube", "eye_width": 128, "one_camera": True, "picture": "none"})
    check("with one camera nothing lies in front or behind", not r1.is_error and data(r1).get("cameras") == 1 and data(r1).get("parallax_front_px") == 0, data(r1))


async def seeds(c):
    """Ask the fitter for glyph seeds it places by itself, on the picture the person chose."""
    bad = await c.call_tool("fit_picture", {"picture": "chosen", "glyph_seeds": "somebody"})
    check("an unknown value of glyph_seeds is refused, and the refusal names the two there are", bad.is_error and "\"none\"" in text(bad) and "\"fitter\"" in text(bad), text(bad))
    tool = [t for t in (await c.list_tools()).tools if t.name == "fit_picture"][0]
    schema = getattr(tool, "input_schema", None) or getattr(tool, "inputSchema", None) or {}
    prop = schema.get("properties", {}).get("glyph_seeds", {})
    check("the tool's schema offers glyph_seeds: none or fitter", prop.get("enum") == ["none", "fitter"] and "pixels" in prop.get("description", ""), prop)
    r = await c.call_tool("fit_picture", {"picture": "chosen", "procedures": "4", "glyph_seeds": "fitter", "why": "the proof's partner asks the fitter to place glyph seeds by itself"})
    d = data(r)
    record["fit"] = d
    check("the fit with glyph seeds is applied under the partner's name", not r.is_error and d.get("outcome") == "applied" and d.get("author") == "sdk-partner", text(r)[:300])
    o = data(await c.call_tool("read_operator", {"id": d.get("procedure", 0)}))
    check("the answer's procedure is a Quad the partner can read", o.get("class") == "Quad", o)


async def notes(c):
    """Draw the textures the proof names and keep what each drawing said beside its picture."""
    record["notes"] = {}
    for name in os.environ.get("SWZ_NOTES_NAMES", "").split(","):
        if not name:
            continue
        r = await c.call_tool("draw_texture", {"texture": name, "picture": "none"})
        record["notes"][name] = data(r).get("notes", "")
        check("the texture %s is drawn for the partner, and its answer carries notes" % name, not r.is_error and data(r).get("notes"), text(r)[:200])


async def main():
    record["file_sha256"] = hashlib.sha256(open(K, "rb").read()).hexdigest()
    params = StdioServerParameters(command=SERVER, args=["--attach", SOCKET])
    async with Client(params, mode="auto", client_info=mcp.Implementation(name="sdk-partner", version="1"), read_timeout_seconds=120) as c:
        record["protocol_version"] = c.protocol_version
        tools = (await c.list_tools()).tools
        check("33 tools through the attached server", len(tools) == 33, len(tools))
        info = data(await c.call_tool("project_info", {}))
        if SCENARIO.startswith("fit-partner"):
            await fits(c)
            print(json.dumps(record))
            return
        if SCENARIO == "stereo-partner":
            await pairs(c)
            print(json.dumps(record))
            return
        if SCENARIO == "fit-seeds-partner":
            await seeds(c)
            print(json.dumps(record))
            return
        if SCENARIO == "notes":
            await notes(c)
            print(json.dumps(record))
            return
        check("the project is the one the person has open, unchanged so far", info.get("sha256_as_it_would_be_written") == record["file_sha256"], info)
        record["partner_mode_at_start"] = info.get("partner_mode")
        if SCENARIO == "partner-draws":
            await draws(c)
            print(json.dumps(record))
            return
        tex = [t for t in data(await c.call_tool("list_textures", {"contains": TEXTURE}))["textures"] if t["name"] == TEXTURE][0]["id"]
        queue, seen, hscb = [tex], set(), None
        while queue and hscb is None:
            x = queue.pop(0)
            if x in seen:
                continue
            seen.add(x)
            o = data(await c.call_tool("read_operator", {"id": x}))
            if o["class"] == "HSCB":
                hscb = o
            queue += o["inputs"]
        # the texture's picture before any change, through the partner's own tool
        record["before"] = data(await c.call_tool("draw_texture", {"texture": TEXTURE, "picture": "none"})).get("sha256")
        value = hscb["parameters"]["Brightness"]
        change = {"id": hscb["id"], "values": {"Brightness": value * 0.5}, "why": "the proof's partner halves the brightness"}
        refusals = 0
        outcome = None
        for _ in range(120):
            r = await c.call_tool("set_parameters", change)
            if r.is_error:
                refusals += 1
                record["refusal"] = text(r)
                await asyncio.sleep(0.5)
                continue
            outcome = data(r).get("outcome")
            break
        record["refusals"] = refusals
        record["outcome"] = outcome
        if SCENARIO == "partner-first":
            check("before the person chose, the change was refused with all three ways offered",
                  refusals > 0 and all(w in record.get("refusal", "") for w in ("apply and show", "suggest only", "ask each time")), record.get("refusal"))
            check("after the person chose, the change is held", outcome == "held", outcome)
        elif SCENARIO == "partner-apply":
            check("applied", outcome == "applied" and refusals == 0, outcome)
            record["after"] = data(await c.call_tool("draw_texture", {"texture": TEXTURE, "picture": "none"})).get("sha256")
            check("the picture is another", record["after"] not in (None, record["before"]), record["after"])
        elif SCENARIO == "partner-suggest":
            check("held", outcome == "held" and refusals == 0, outcome)
            r = await c.call_tool("set_parameters", change)
            check("a second change is refused while the first waits", r.is_error is True, text(r))
        elif SCENARIO == "partner-ask":
            check("the person was asked and took it", outcome == "taken" and refusals == 0, outcome)
    print(json.dumps(record))


asyncio.run(main())
