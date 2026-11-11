#!/usr/bin/env python3
"""A partner for the window's proof, under the official MCP SDK's client.

  sdk-partner.py SWZ_MCP FR_PUBLIC_DIR SOCKET SCENARIO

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


async def main():
    record["file_sha256"] = hashlib.sha256(open(K, "rb").read()).hexdigest()
    params = StdioServerParameters(command=SERVER, args=["--attach", SOCKET])
    async with Client(params, mode="auto", client_info=mcp.Implementation(name="sdk-partner", version="1"), read_timeout_seconds=120) as c:
        record["protocol_version"] = c.protocol_version
        tools = (await c.list_tools()).tools
        check("24 tools through the attached server", len(tools) == 24, len(tools))
        info = data(await c.call_tool("project_info", {}))
        check("the project is the one the person has open, unchanged so far", info.get("sha256_as_it_would_be_written") == record["file_sha256"], info)
        record["partner_mode_at_start"] = info.get("partner_mode")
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
