# Stereo Werkkzeug

**For** people who build procedural textures, and the AI partners who build beside them: Farbrausch's werkkzeug3 projects opened, changed and drawn on Linux, with every change signed by its author and undoable.

The operators are Farbrausch's own code, as published in this repository and not changed.
"Stereo" marks the work of [Sparky Stereo OS](https://github.com/Sparky-OS/sparky-stereo-os) on a program whose origin is Farbrausch's werkkzeug, as in Stereo KWin: it is not a Farbrausch release.

**Status: in development.**
This folder holds the core, the part without a window.
The editor for KDE Plasma, the partners' server and the stereo preview are not built yet.

## What the core does today

- **Reads and writes werkkzeug3's project files** (`.k`, both outer forms, versions 1 to 14). A file that was only read is written back as the same bytes: all 23 project files of this repository (18 distinct, versions 11 to 14) come back identical.
- **Shows a project as text** a person can read and compare, and reads the text back to the same bytes.
- **Knows every operator** from Farbrausch's own tables: 218 classes with their parameters from werkkzeug3's `WerkClasses[]`, 36 operators from Werkkzeug4's `wz3_bitmap_ops.ops`.
- **Keeps a journal.** Every change belongs to a step with an author, a person or an AI partner, and a label. Undo gives back the bytes the file was read from. How a partner's steps are taken is the person's choice, asked once: applied and shown, kept as a suggestion, or asked about each time.
- **Draws textures with Farbrausch's operators**, inside a memory limit and a time limit. The 854 named textures of `kkrieger.k` come out as the same pictures, byte for byte, as the reference build.
- **Says what it cannot do.** The Text operator, image import and the operators that draw a 3D scene into a texture are refused by name.

## Try it

```sh
./build.sh /tmp/swz            # needs Zig 0.16
tests/run-all.sh /tmp/swz      # the whole proof, one line per step
/tmp/swz/wz textures ../werkkzeug3/data/kkrieger.k | head
/tmp/swz/wz draw ../werkkzeug3/data/kkrieger.k t.wall.bricks.01 bricks.png --png
/tmp/swz/wz text ../werkkzeug3/data/kkrieger.k --labels | less
```

`include/stereo_werkkzeug.h` is the C interface every front end uses; `src/wz.zig` lists the command's other uses.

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
| `tests/` | the proof, and the reference pictures' checksums |

## Credits

The operators, the project format and the tables are the work of Farbrausch and .theprodukkt: Fabian "ryg" Giesen, Sebastian "Wayfinder" Grillmaier, Tammo "kb" Hinrichs, Thomas "fiver2" Mahlke, Christoph "giZMo" Muetze, Dierk "Chaos" Ohlerich, Kai "cp" Poethkow, Ronny Pries, Dennis "Exoticorn" Ranke, Leonard "paniq" Ritter and Bastian "Tron" Zuehlke, as this repository's README names them.
The core was written by Daniel Campos Ramos with Claude (Anthropic), for Sparky Stereo OS, Daniel Ramos's edition of SparkyLinux (by Paweł "pavroo" Pijanowski).

**Licence:** BSD 2-clause, like the tree it sits in; see `LICENSE.txt`.
