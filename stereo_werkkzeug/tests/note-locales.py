#!/usr/bin/env python3
"""Read the stand-alone server's drawing notes in every supported language."""
import json
import subprocess
import sys

LANGUAGES = ("en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW")
KEY = "sparkylinux.org/noteLanguage"
REVISIONS = ("2025-11-25", "2026-07-28")
server, project, *textures = sys.argv[1:]


def exchange(process, ident, method, params):
    request = {"jsonrpc": "2.0", "id": ident, "method": method, "params": params}
    process.stdin.write(json.dumps(request) + "\n")
    process.stdin.flush()
    answer = json.loads(process.stdout.readline())
    assert answer["id"] == ident, answer
    return answer


def check_revision(revision):
    with subprocess.Popen([server, "--project", project], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          encoding="utf-8") as process:
        try:
            initial = {}
            if revision == REVISIONS[0]:
                reply = exchange(process, 0, "initialize", {
                    "protocolVersion": revision, "capabilities": {}, "clientInfo": {"name": "note-proof", "version": "1"}
                })
                assert reply["result"]["protocolVersion"] == revision, reply
            else:
                initial = {
                    "io.modelcontextprotocol/protocolVersion": revision,
                    "io.modelcontextprotocol/clientCapabilities": {},
                }
            ident = 0
            failures = []
            for texture in textures:
                english = None
                translated = set()
                params = {"name": "draw_texture", "arguments": {"texture": texture, "picture": "none"}}
                for locale in (None, *LANGUAGES, None):
                    ident += 1
                    meta = dict(initial)
                    if locale is not None:
                        meta[KEY] = locale
                    response = exchange(process, ident, "tools/call", {**params, "_meta": meta})
                    reply = response.get("result", {})
                    assert reply.get("isError") is False, response
                    result = reply["structuredContent"]
                    assert result["notes"] and result["notes_catalogue"], result
                    assert json.loads(reply["content"][0]["text"]) == result, reply
                    print(f"{revision} {texture} {locale or '(omitted)'}")
                    for line in result["notes"].splitlines():
                        print(f"said: {line}")
                    if english is None:
                        english = result
                    assert result["sha256"] == english["sha256"], result
                    assert result["notes_catalogue"] == english["notes_catalogue"], result
                    if locale is None or locale == "en":
                        assert result["notes"] == english["notes"], result
                    elif result["notes"] == english["notes"]:
                        failures.append(f"{texture}/{locale}: the note remains English")
                    elif result["notes"] in translated:
                        failures.append(f"{texture}/{locale}: repeats a different language")
                    else:
                        translated.add(result["notes"])
            for lang in ("xx", 4):
                ident += 1
                reply = exchange(process, ident, "tools/call", {
                    **params, "_meta": {**initial, KEY: lang},
                })
                if reply.get("error", {}).get("code") != -32602:
                    failures.append(f"invalid locale {lang!r} was accepted")
            for failure in failures:
                print(f"FAIL {revision}: {failure}", file=sys.stderr)
            return not failures
        finally:
            process.stdin.close()


assert textures, "supply at least one texture in the notes project"
passed = [check_revision(revision) for revision in REVISIONS]
sys.exit(0 if all(passed) else 1)
