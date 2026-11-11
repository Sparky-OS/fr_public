# Stereo Werkkzeug

**For** people who build procedural textures, and the AI partners who build beside them: Farbrausch's werkkzeug3 projects opened, changed and drawn on Linux, with every change signed by its author and undoable.

The operators are Farbrausch's own code, as published in this repository and not changed.
"Stereo" marks the work of [Sparky Stereo OS](https://github.com/Sparky-OS/sparky-stereo-os) on a program whose origin is Farbrausch's werkkzeug, as in Stereo KWin: it is not a Farbrausch release.

**Status: in development.**
This folder holds the core, the part without a window, and the partners' server.
The editor for KDE Plasma and the stereo preview are not built yet; until the editor exists, the person's side of the partners' server is a command and a socket.

## What the core does today

- **Reads and writes werkkzeug3's project files** (`.k`, both outer forms, versions 1 to 14). A file that was only read is written back as the same bytes: all 23 project files of this repository (18 distinct, versions 11 to 14) come back identical.
- **Shows a project as text** a person can read and compare, and reads the text back to the same bytes.
- **Knows every operator** from Farbrausch's own tables: 218 classes with their parameters from werkkzeug3's `WerkClasses[]`, 36 operators from Werkkzeug4's `wz3_bitmap_ops.ops`.
- **Keeps a journal.** Every change belongs to a step with an author, a person or an AI partner, and a label. Undo gives back the bytes the file was read from. How a partner's steps are taken is the person's choice, asked once: applied and shown, kept as a suggestion, or asked about each time.
- **Draws textures with Farbrausch's operators**, inside a memory limit and a time limit.
- **Draws the same bytes everywhere.** The maths the operators call is carried inside (musl's `sinf`, `cosf`, `powf` and `atan2f`, see `maths/`), so the 854 named textures of `kkrieger.k` come out byte for byte the same from the glibc build, the musl build and the WebAssembly build. Six of them differ by 1 to 17 bytes from the first reference, which drew with glibc's own functions; `tests/reference/glibc-differences.tsv` lists them.
- **Lets an AI partner work on the open project** through the Model Context Protocol (`swz-mcp`, see below): read it, draw it, and change it by steps signed with the partner's name, taken the way the person chose.
- **Says what it cannot do.** The Text operator, image import and the operators that draw a 3D scene into a texture are refused by name.

## Try it

```sh
./build.sh /tmp/swz            # needs Zig 0.16
tests/run-all.sh /tmp/swz      # the whole proof, one line per step (needs Python 3 for the partners' part)
/tmp/swz/wz textures ../werkkzeug3/data/kkrieger.k | head
/tmp/swz/wz draw ../werkkzeug3/data/kkrieger.k t.wall.bricks.01 bricks.png --png
/tmp/swz/wz text ../werkkzeug3/data/kkrieger.k --labels | less
```

`include/stereo_werkkzeug.h` is the C interface every front end uses; `src/wz.zig` lists the command's other uses.

Other targets: `SWZ_TARGET=x86_64-linux-musl ./build.sh DIR` makes static programs, `SWZ_TARGET=wasm32-wasi ./build.sh DIR` makes `wz.wasm` (the command only).
`tests/same-bytes.sh GLIBC_DIR MUSL_DIR WASM_DIR` draws all 854 textures with each and compares them; it needs `wasmtime`.

## AI partners

`swz-mcp --project FILE.k` is a Model Context Protocol server on standard input and output, for any assistant that can start one.
It speaks the revisions 2025-11-25 (with `initialize`) and 2026-07-28 (every request carries its version), and offers tools only.

- **What a partner can do:** read the pages, the operators and their parameters under the names of werkkzeug3's own panels (`project_info`, `list_pages`, `list_operators`, `read_operator`, `list_textures`, `list_classes`, `describe_class`, `journal`); draw a texture and get the picture with its checksum (`draw_texture`); export a texture's operators or the project as text (`export_texture`, `export_project_text`); and change the project: parameters, names, links, strings, places, bypass and hide, operators and pages added and removed (`set_parameters`, `rename_operator`, ... 12 tools), each change one step in the journal under the partner's name.
- **What only the person can do:** choose how partners work, take or drop a suggestion, undo anything, and save. No tool of the server does any of these, and the server never writes the project file or the settings.
- **The person's choice, asked once and kept:** `wz partners` shows the three ways and what is chosen; `wz partners apply-and-show`, `suggest-only` or `ask-each-time` keeps the choice (in `~/.config/stereowerkkzeugrc`, group `[Partners]`), and `wz partners forget` takes it back. Nothing is preset: until the person has chosen, every change of a partner is refused, with a sentence that says so.
  - *apply and show*: the step is applied under the partner's name; the partner may take back its own last step.
  - *suggest only*: the step is kept as a suggestion and the project stays as it is until the person takes it.
  - *ask each time*: the person is asked at once, and the partner's call waits for the answer (`--ask-seconds`, 120 by default; after that the step stays a suggestion).
- **The person's side** is a socket (`--person-socket PATH`), which the editor will hold: one line each way, `take`, `drop`, `undo`, `redo`, `status`, `save PATH`.
- **Refusals are sentences.** What a tool cannot do comes back as a result marked as an error with the reason; a message that is not valid for the protocol gets the protocol's own error code.

```sh
/tmp/swz/wz partners suggest-only
/tmp/swz/swz-mcp --project ../werkkzeug3/data/kkrieger.k --person-socket "$XDG_RUNTIME_DIR/stereo-werkkzeug.sock"
```

`tests/mcp-proof.py BUILD_DIR` is a scripted partner and a scripted person: 123 checks against the file's own checksum, the reference table, the `wz` command and the specification's error codes.

## What is where

| File | What it holds |
|---|---|
| `src/kfile.zig` | the project file, read and written byte for byte |
| `src/ktext.zig` | the text form |
| `src/journal.zig` | steps, authors, undo, a partner's suggestions |
| `src/graph.zig` | which operator feeds which, by werkkzeug3's own rules |
| `src/stg.zig` | one texture as typed text and as a packed graph, the forms the edition's browser module draws |
| `src/render.zig`, `src/bridge.cpp`, `shim/` | drawing with Farbrausch's `wz3_bitmap_code.cpp`, compiled as it is |
| `tools/gen_optable.zig` | makes the operator table from Farbrausch's sources at build time |
| `src/capi.zig`, `include/` | the C interface |
| `src/mcp.zig` | the partners' server, over the C interface only |
| `maths/` | the maths the operators draw with: musl's, unchanged, under names of the core's own |
| `shim/portable/` | SSE2 written as plain vector arithmetic, for processors without it (WebAssembly) |
| `tests/` | the proof (`run-all.sh`, `same-bytes.sh`, `mcp-proof.py`), and the reference pictures' checksums |

## Credits

The operators, the project format and the tables are the work of Farbrausch and .theprodukkt: Fabian "ryg" Giesen, Sebastian "Wayfinder" Grillmaier, Tammo "kb" Hinrichs, Thomas "fiver2" Mahlke, Christoph "giZMo" Muetze, Dierk "Chaos" Ohlerich, Kai "cp" Poethkow, Ronny Pries, Dennis "Exoticorn" Ranke, Leonard "paniq" Ritter and Bastian "Tron" Zuehlke, as this repository's README names them.
The maths in `maths/musl` is musl's (Rich Felker and the musl contributors; Sun Microsystems and Arm Limited, as its files say), under the MIT licence.
The core and the partners' server were written by Daniel Campos Ramos with Claude (Anthropic), for Sparky Stereo OS, Daniel Ramos's edition of SparkyLinux (by Paweł "pavroo" Pijanowski).

**Licence:** BSD 2-clause, like the tree it sits in; `maths/musl` is under musl's MIT licence; see `LICENSE.txt`.
