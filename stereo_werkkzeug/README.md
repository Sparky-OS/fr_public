# Stereo Werkkzeug

**For** people who build procedural textures, and the AI partners who build beside them: Farbrausch's werkkzeug3 projects opened, changed and drawn on Linux, with every change signed by its author and undoable.

The operators are Farbrausch's own code, as published in this repository and not changed.
"Stereo" marks the work of [Sparky Stereo OS](https://github.com/Sparky-OS/sparky-stereo-os) on a program whose origin is Farbrausch's werkkzeug, as in Stereo KWin: it is not a Farbrausch release.

**Status: in development.**
This folder holds the core (the part without a window), the partners' server, and the editor for KDE Plasma: a person makes a texture from an empty page by dragging operators onto it, with a live picture beside, or lets the fitter find a procedure for a picture they chose; AI partners work in the same open project.
The Text operator draws with any font of the machine, and a glyph is a seed a procedure calls in a few bytes; the operators that draw a 3D scene into a texture are not built yet.

## What the core does today

- **Reads and writes werkkzeug3's project files** (`.k`, both outer forms, versions 1 to 14). A file that was only read is written back as the same bytes: all 23 project files of this repository (18 distinct, versions 11 to 14) come back identical.
- **Shows a project as text** a person can read and compare, and reads the text back to the same bytes.
- **Knows every operator** from Farbrausch's own tables: 218 classes with their parameters from werkkzeug3's `WerkClasses[]`, 36 operators from Werkkzeug4's `wz3_bitmap_ops.ops`.
- **Carries the fitter's fourteen modern operators beside them** (Noise, Cells, Tiles, Ramp, Layer, Shade, Scatter, Wear, Tint, and Quad, Grid and Stack, and Carve and Swirl: the edition's own, in `fitter/pixels/ops/`), each a class of its own with its parameter table, drawn by its own code on werkkzeug's pictures. They have no size of their own: a drawing is asked for at a size (512 pixels when nothing is said, `--canvas N`). In a `.k` file such an operator stands on its page like any other, with a class id above werkkzeug3's (0x5300 to 0x5308, and 0x5311 and 0x5312 for Carve and Swirl, which came after this tree's own); a project without one is written as the bytes it always was. werkkzeug3 itself knows no such class: by its source it shows such an operator as an error operator and loses its values when it saves the file again (read from `werkkzeug.cpp`, not run).
- **Gives one picture four, eight, sixteen or thirty-two procedures, or results laid over each other.** A Quad lays four procedures, each fitted to one quarter of the picture; a Grid eight (four across and two down, or two across and four down), sixteen or thirty-two (eight across and four down, or four across and eight down); a Stack two to four whole results, the bottom one first, in the picture and in the relief alike. Each procedure is drawn on a canvas of its own, as the fitter's own program draws it: 57 of the fitter's own procedures come out of the core byte for byte the same, and so do a Quad and a Grid of version 3 (the tone the join lays from the photograph; thirty-two tiles).
- **Carries 30 more operators from another person's work, credited:** the bitmap operators of `fr_public` pull request #108 by wangxin (Checker, Sine, Julia, WhiteNoise, Spiral, Rays, Hexagon, Truchet, Weave, Wood, Marble, ShapeGradient, Colorize, Morphology, Median, Sobel, Threshold, Curve, Swizzle, Dither, Equalize, DistanceField, NormalCombine, AmbientOcclusion, Kaleidoscope, ScatterSample, MotionBlur, RadialBlur, ChromaticAberration, Seamless), unchanged, under the tree's BSD licence; `extra/pr108/README.md` is the record.
- **And five of its own** (`src/ops/`): Blend (the blend modes of today's picture tools, with an opacity and a mask), Levels, Warp, SlopeBlur, and ColorMatrix, which is OpenKTG's colour matrix by Fabian "ryg" Giesen (`extra/openktg/README.md` says why the rest of OpenKTG is not carried).
- **Keeps 16 bits a channel where the project asks for them.** The operators hold fifteen bits a channel while a texture is made. A project of 16 bits (`swz_set_bits`, a journalled value in a part of the file that werkkzeug3 never reads) gets its drawings, its two eyes and its PNG files without narrowing: PNG of 16 bits whose `sBIT` chunk says that 15 are significant, with `sTER` for a pair. `wz pnscheck` reads a file's own samples back and says how many values they take.
- **Draws the texture on an object** (`wz material`, `swz_material_job`): a lit sphere, plane or cube with the texture and its relief, a real 3D scene seen by two cameras side by side with parallel axes, both looking through one window that stands at the object's centre. The relief is the project's own where it names one; otherwise a modern procedure's own height, which it holds in its alpha, and a werkkzeug3 texture's brightness. The scene's numbers are published (`swz_material_scene`), and `tests/material-proof.py` predicts each eye's outline from them in closed form and compares within one pixel.
- **Lays a procedure the fitter found on a page** (`swz_place_procedure`, `wz place`): the fitter's answer becomes operators stacked by werkkzeug3's own rule, an operator that feeds several others named and reached through Load operators. The core draws the placed procedure to the same bytes the fitter itself draws.
- **Reads a packed graph of an earlier build by its generation.** The edition's operators in the packed graph (STG2) are numbered and packed by a table that has changed: Carve and Swirl came in, and versions of Tiles, Quad and Grid added values. A packed graph that holds such an operator now says its table's generation in its header; one written before (generations 1 to 5, from row 514's accepted tree to 1 December 2026) is read by every generation that reads its bytes, and taken only when they all read the same graph (a reading with a decimal that is not a number is set aside, as no typed text can say one). One that two generations read as different graphs, or that no generation reads, or that names a generation after this build's, is refused with a sentence that says what to do. A graph of the module's own operators packs to the bytes it always did. Typed text written by an earlier build is read too. `tests/stg-generations` holds graphs packed by the builds of 18d2502, d7b01b3 and 0ceb0ca, and the check that reads them back to their makers' graphs and pictures.
- **Keeps a journal.** Every change belongs to a step with an author, a person or an AI partner, and a label. Undo gives back the bytes the file was read from. How a partner's steps are taken is the person's choice, asked once: applied and shown, kept as a suggestion, or asked about each time.
- **Draws textures with Farbrausch's operators**, inside a memory limit and a time limit.
- **Draws the same bytes everywhere.** The maths the operators call is carried inside (musl's `sinf`, `cosf`, `powf`, `atan2f` and `logf`, see `maths/`), and so are the font libraries, so the 854 named textures of `kkrieger.k`, their texts among them, and the 25 text drawings of `tests/text` come out byte for byte the same from the glibc build, the musl build and both WebAssembly builds. Six of them differ by 1 to 17 bytes from the first reference, which drew with glibc's own functions; `tests/reference/glibc-differences.tsv` lists them.
- **Leaves no picture to chance.** One of `kkrieger.k`'s textures, `filigran_messing_font`, lights the normals of a drawn text; Farbrausch's `Bump` wraps its strongest highlight to samples above an operator's range, and `HSCB` then looked them up behind its table of 1025 entries, so the picture differed from run to run once the Text was drawn. The bridge makes that read a defined one (such a sample reads the table's top) and the drawing says how many samples it was; `tests/same-bytes.sh` draws the 854 with every Text drawn by every build, and the glibc build twice.
- **Lets an AI partner work on the open project** through the Model Context Protocol (`swz-mcp`, see below): read it, draw it, and change it by steps signed with the partner's name, taken the way the person chose.
- **Draws a stereo project's two eyes** (`wz stereo`, `swz_draw_stereo`): full side by side, the left eye first, each eye at the picture's own size, and writes them as a stereo PNG with `sTER` (`swz_pns`, checked by `wz pnscheck`). The relief's mapping is the stereo texture module's own: its 27 stereo drawings come out of the core the same, pixel for pixel.
- **Draws text with any font, and a glyph as a seed.** The Text operator draws through FreeType and HarfBuzz, compiled into the core (the edition's renderer, `fitter/pixels/wzfont.c` and `wztext2.c`, unchanged; `text/` holds them for the core). werkkzeug3's own Text (nine values, a font named as Windows named it) is drawn as werkkzeug3 drew it; where Arial, Times New Roman or Verdana is not installed, the free font that stands in for it draws, and the drawing says so. Version 2 (twelve values; its tenth says 2) draws any character of any font file FreeType opens: outlines of every kind, variable axes, colour glyphs, bitmap strikes, shaped by HarfBuzz in the runs of the Unicode Bidirectional Algorithm. A glyph is a small exact drawing: `wz seed FONT U+2744` gives a Text that draws one glyph centred, 67 to 85 bytes with its font's name.
- **Knows this machine's fonts through one font index** (`wz fontindex`, the fitter's own indexer): one line for every face of every font file, with the font's own words (designer, copyright, licence) and the Unicode blocks it covers. `wz fonts` lists them, the fonts of drawings (ornaments, dingbats, icons, patterns) first, each with the licence class the font itself states. Nothing is fetched.
- **Keeps, beside a font's name, what finds the font again.** A project whose Text names a font keeps the font's PostScript name, the SHA-256 of its file, its licence class and whose work it is, in a part of the file that werkkzeug3 never reads (`wz font NAME` shows the record). On another machine the same file under another name draws the same bytes; another version of the font draws and is said; a font that is not there is refused by name, with that record, and no other font is ever drawn in its place unless the person chooses one.
- **Says what it cannot do.** Image import and the operators that draw a 3D scene into a texture are refused by name.

## The editor

`editor/` is a KDE program (Qt 6 and KDE Frameworks 6) over the core's C interface.

- **Pages of stacked operators**, as werkkzeug3 stacks them: an operator takes the ones in the row right above it. Click one to select it; the arrow keys walk the stack.
- **Build on the page.** New starts an empty project; New from an Example opens a noise surface, a brick wall or a metal plate, three small projects kept as text in `editor/examples/`. The operator list holds all 218 classes, grouped as werkkzeug3's own menus group them, with a search line. Drag a class onto the page, or press `a`, type its name and press Enter: it goes under the selected operator, or where you clicked. Drag an operator to move it, drag its right edge to widen it across the operators it should take. `b` bypasses, `h` hides, F2 names, Delete removes; a link is chosen from the project's named operators. Pages are added, named and removed from the Page menu.
- **The rules are shown while you drag.** The page says what werkkzeug3's connection rules would make of the place under the pointer: which operators the dragged one would take, which would take it, and whether the rules would draw it there. A place the rules refuse (outside the page's 192 by 96 grid, or on another operator) is said with the core's sentence, and nothing is put somewhere else instead.
- **The parameter panel is made from Farbrausch's operator table**: werkkzeug3's own names, ranges, steps and choices, for all 218 classes. Nothing about an operator is written by hand in the editor.
- **A live picture of the selected operator**, drawn by the core in a process of its own (`swz-draw`) inside a memory limit and a time limit, with the picture's SHA-256 under it: the same procedure gives the same checksum on every system. The preview follows the selection or stays pinned to one operator while you work on others; it fits the picture, shows it pixel for pixel, larger or smaller, or three by three to judge a seam, and says the drawing's size and time.
- **Stereo projects, three ways and no more.** The Stereo panel says what makes a project stereo: a picture and its relief (the relief the procedure draws lies at the picture's surface or behind it, a few pixels in front allowed; the mapping is the edition's stereo texture module's own), two procedures, one for each eye, or a stereo photograph as the source of two procedures. These are the project's values: each change is a step you can undo, and they are saved when you save. In the file they stand after the last byte werkkzeug3 reads, so a project that is not stereo is the file it always was, and werkkzeug3 opens a stereo one as if it were not (a file werkkzeug3 saves again has lost them).
- **The preview in 3D, inside the window.** The 3D menu holds three things: Show in 3D, Render Resolution per Eye (the picture's own size first), and Display Settings. Show in 3D is marked from the start: on a desktop that shows each eye its own picture, a stereo project opens in 3D; a project that is not stereo is shown as it always was. Unmarking it is your choice and is kept. With 3D on, the project's stereo picture is shown with a picture for each eye in one surface below the window, declared to the desktop as full side by side, the left eye first, each eye at the resolution it has; the desktop resizes it once and makes every screen's format. The window around it stays an ordinary window. Three by three and the pinned preview work in 3D too. The program draws its own pictures, so it has no eye swap and no output formats: those are the desktop's, per screen. On a desktop that takes no stereo declaration the preview says so and stays 2D.
- **A stereo photograph** is opened through the edition's shared readers (JPS, MPO, PNG with `sTER`, plain side by side or top and bottom, and the other packings they know). It is your file: its input packing and "Swap left and right eyes" are kept for that one file in the program's state (`~/.local/state/stereowerkkzeugstaterc`), and written into the file only when you press "Save the Correction to the File": as PNG's `sTER` chunk, as a JPEG's JPS block, or as an MPO's two picture numbers. Not one byte of a picture is touched, nothing is compressed again, and the file is read back. The preview shows its two eyes beside the two procedures.
- **A picture with its depth map** is a packing too: side by side, one over the other, with a layer in front or the background, or with the depth in a file beside it. The edition's shared library makes the two eyes from it, by its own best way; its own controls for the other ways stand in the Stereo panel for such a picture, and what you choose there is kept for that one file.
- **The relief's depth has no upper limit.** It is your value: this is a tool.
- **The Fit tool: a procedure from a picture's pixels.** Choose a picture (Edit, Fit a Picture) and press Fit the Picture: the fitter reads the pixels and finds operators that draw a picture like it. It runs in a process of its own, so the window goes on; the tool shows what the fitter reads, each step it keeps, and Stop ends it with nothing placed. What it found is laid on a new page, one step in the journal for each step the fitter kept, so Undo walks back to a simpler procedure, and every operator is yours to change. The picture stands beside the procedure, whole or pixel for pixel. Nobody types a description: the procedure comes from the pixels.
- **A stereo photograph is fitted once for each eye**, each the regular way; the two procedures become the project's left and right procedures.
- **How to Fit: four, eight, sixteen or thirty-two procedures, and results laid over each other.** The Fit tool's button How to Fit opens the choices: how many procedures the picture gets, a result of the same picture laid underneath and how the upper one shows (everywhere by an amount, where it stands high, its dark marks, its light ink), where tiles meet and how much of its neighbours' own pixels each tile is fitted with, the tone between tiles (whether a tile's tone at its own size and above is drawn by its procedure or laid by the join as one field across the borders, and whether each tile's mean colour comes from its procedure or from the photograph), what the picture shows, and the fitter's own choices (the sizes of noise it reads, how thin joints are drawn, and the layers your eye may ask for: a bevel, a cast shadow, colours by hue, the joint's darkest line, the finest grain, a second material, hollow joints, framed tiles). Every choice starts as the fitter itself starts. A partner's `fit_picture` takes the same choices, except what the picture shows, which only you say.
- **What the picture shows: its relief by its kind.** Say that the picture shows bark or a brick wall, and the procedure's height, the depth of its stereo picture, is that kind's (Daniel Campos Ramos, 30 November 2026). Bark: the fissures sink as deep as they are dark, each wall with the slope of its own shading (`Carve`), the knots stand out where the picture's lines turn round a cut branch (`Swirl`), the rest of the bark stays at the surface. A brick wall: each brick stands out, its edge rounds over into the mortar, the mortar lies in a u whose bottom alone sinks, and its colours are read where the joint is lit, so it is light grey, not the shadow's dark and the lime's white strewn as grain. The colour the fit found is kept; the surface is at height 0.5, so the stereo picture's three levels are 0, 128 and 255 (`swz-fit` says them on its `relief` line). The fitter never guesses the kind from the pixels. In tiles and in layers every procedure draws its kind's relief from its own pixels, and the join mixes the heights across a seam as it mixes the colour; a brick wall's tiles keep the whole picture's bricks (square tiles, no margin, bricks that divide into the tiles). Carve and Swirl have their WGSL twins (`fitter/pixels/ops`), so a WebGPU page draws a kind's relief too. The relief is an operator of its own, laid beside the procedure as NAME.relief (the fitter's script names it on a `relief` line; in tiles a second join of the tiles' heights), so a fit's stereo picture comes from the fit alone: on the Stereo page, naming the procedure names its relief and levels with it, and `wz place --relief NAME` makes the project a picture and its relief for `wz stereo`, or for `wz stereograph` of `wz graph`'s text. A brick wall's tiles draw every brick as the whole wall draws it (Tiles version 5: each piece by its place in the whole layout), so no tile repeats another's.
- **The picture on an object.** View, Show the Picture On: the texture itself, a sphere, a plane or a cube. On an object the preview is a real 3D scene with the texture's relief: with Show in 3D marked, which is the start, and a desktop that takes the declaration, each eye has its own camera and the object stands at the screen; with 3D off one camera draws the one picture. Alt and the arrow keys turn the object. Export the Stereo Picture writes the two eyes as they are shown.
- **16 bits a channel.** View, Bits per Channel of the Project's Pictures: 8 or 16, a step in the journal like any other. At 16 the two eyes go to the desktop in a buffer of 16 bits a channel where it offers one, and the preview says which the desktop took; the window's own widgets show 8 bits, and the preview says that too; exported stereo pictures are PNG files of 16 bits.
- **Procedures without a size** (the modern operators) are drawn at the size you choose in the View menu, 512 pixels at the start.
- **Export the Stereo Picture** writes what the preview shows to a new file you name: a stereo PNG (`.pns`, the registered chunk `sTER`), read back after writing.
- **Before and After** is a second preview for the two sides of one step: the picture as it was and as it is, or for a partner's waiting suggestion as it is and as it would be.
- **Every change is a step in the journal** with its author. Undo and redo walk it. A project is written only when you save, and the file you opened is written over only with your word.
- **AI partners work in the window.** The editor holds a socket of yours (`$XDG_RUNTIME_DIR/stereo-werkkzeug.sock`); an assistant starts `swz-mcp --attach` on it and gets the same tools as below, on the project you have open. The first time a partner connects you are asked once how partners work, with all three ways offered and none marked; the answer is kept (`~/.config/stereowerkkzeugrc`) and offered again in the settings. Only you take or drop a suggestion, undo, and save. What a partner did or suggests is marked on the operators themselves and shown in Before and After, with Take, Drop or Undo beside the pictures. A partner's pictures are drawn in a process of their own, so the window goes on while they are drawn.
- **An icon and a file type of its own**: `stereowerkkzeug.svg`, and `application/x-werkkzeug3-project` for werkkzeug3's `.k` files, recognised by their first bytes.
- **Ten languages**: English, Polish, Brazilian Portuguese, French, German, Spanish, Japanese, Korean, Chinese (simplified and traditional). The core's own sentences are translated too: each travels as a number with its values (`wz messages` prints the catalogue, read out of the built program).

```sh
./build.sh /tmp/swz                                         # the core, needs Zig 0.16
cmake -S editor -B /tmp/swz-editor -DSWZ_CORE_DIR=/tmp/swz  # needs Qt 6, KDE Frameworks 6, extra-cmake-modules, gettext
cmake --build /tmp/swz-editor && ctest --test-dir /tmp/swz-editor
/tmp/swz-editor/bin/stereowerkkzeug ../werkkzeug3/data/kkrieger.k
claude mcp add stereo-werkkzeug -- /tmp/swz/swz-mcp --attach "$XDG_RUNTIME_DIR/stereo-werkkzeug.sock"   # for one assistant; others have their own way
```

The editor needs the edition's declaration library (`libstereo-declare`, MIT, 1.8.0 or later) and its shared picture readers (`stereo-layer`, GPL-2.0-or-later, 1.17 or later) to build. The editor's own code stays BSD 2-clause; a program linked with stereo-layer is passed on under the GPL's terms.

`editor/tests/editor-proof.cpp` drives the same window inside a private compositor and takes pictures of the screen; `editor/tests/sdk-partner.py` is its partner, under the official MCP SDK's client.
Its building scenarios send real input: `editor/tests/realinput.cpp` moves the compositor's pointer and presses its keys through KWin's fake input protocol, so a drag, a menu and KDE's file dialog are driven the way a person drives them.

The stereo scenarios (`editor/tests/stereo-scenarios.inc`) read the compositor's own picture of both eyes: with stereo content on the screen, Stereo KWin's ScreenShot2 holds the left eye and the right eye side by side.

## Try the core

```sh
SWZ_FONT_LIBS=/path/libs ./build.sh /tmp/swz   # needs Zig 0.16, Python 3, and the font libraries' sources (see text/README.md)
tests/run-all.sh /tmp/swz      # the whole proof, one line per step (needs Python 3 for the partners' part)
/tmp/swz/wz fontindex > fonts.tsv && export SWZ_FONTINDEX=$PWD/fonts.tsv   # this machine's fonts, for every Text
/tmp/swz/wz fonts --drawings | head
/tmp/swz/wz seed "DejaVu Sans/Book" U+2744 > seed.txt && /tmp/swz/wz drawgraph seed.txt seed.png --png
/tmp/swz/wz textures ../werkkzeug3/data/kkrieger.k | head
/tmp/swz/wz draw ../werkkzeug3/data/kkrieger.k t.wall.bricks.01 bricks.png --png
/tmp/swz/wz text ../werkkzeug3/data/kkrieger.k --labels | less
```

`include/stereo_werkkzeug.h` is the C interface every front end uses; `src/wz.zig` lists the command's other uses.

Other targets: `SWZ_TARGET=x86_64-linux-musl ./build.sh DIR` makes static programs, `SWZ_TARGET=wasm32-wasi ./build.sh DIR` makes `wz.wasm` (the command only).
`tests/same-bytes.sh GLIBC_DIR MUSL_DIR WASM_DIR` draws all 854 textures with each and compares them; it needs `wasmtime`.

## AI partners

`swz-mcp` is a Model Context Protocol server on standard input and output, for any assistant that can start one.
`swz-mcp --attach SOCKET` works on the project open in the editor (the usual way); `swz-mcp --project FILE.k` holds a project itself, without a window.
For a stand-alone `draw_texture` call, set `params._meta["sparkylinux.org/noteLanguage"]` to one of `en`, `pl`, `pt_BR`, `fr`, `de`, `es`, `ja`, `ko`, `zh_CN` or `zh_TW`.
The choice applies to that call's drawing notes in either protocol revision.
Omit it for English.
`notes_catalogue` carries the same note numbers and values for every language.
The attached editor says its notes in the language of its window.
It speaks the revisions 2025-11-25 (with `initialize`) and 2026-07-28 (every request carries its version), and offers tools only.

- **A partner starts the fitter through the same tool** (`fit_picture`): on the picture the person chose in the Fit panel, or on the project's stereo photograph, never on a file it names. The fit runs in the person's editor, where the person sees it and can stop it, and its procedure is one step under the partner's name, taken the way the person chose. Without a window the tool is refused and says so.
  The attached Fit tool returns the window’s localized `notes` and their `notes_catalogue` records. A numbered fitter refusal returns its localized sentence and a `refusal_catalogue` record.
- **What a partner can do:** read the pages, the operators and their parameters under the names of werkkzeug3's own panels (`project_info`, `list_pages`, `list_operators`, `read_operator`, `list_textures`, `list_classes`, `describe_class`, `journal`); draw a texture and get the picture with its checksum (`draw_texture`); export a texture's operators or the project as text (`export_texture`, `export_project_text`); and change the project: parameters, names, links, strings, places, bypass and hide, operators and pages added and removed (`set_parameters`, `rename_operator`, ... 12 tools), each change one step in the journal under the partner's name.
- **What only the person can do:** choose how partners work, take or drop a suggestion, undo anything, and save. No tool of the server does any of these, and the server never writes the project file or the settings.
- **The person's choice, asked once and kept:** `wz partners` shows the three ways and what is chosen; `wz partners apply-and-show`, `suggest-only` or `ask-each-time` keeps the choice (in `~/.config/stereowerkkzeugrc`, group `[Partners]`), and `wz partners forget` takes it back. Nothing is preset: until the person has chosen, every change of a partner is refused, with a sentence that says so.
  - *apply and show*: the step is applied under the partner's name; the partner may take back its own last step.
  - *suggest only*: the step is kept as a suggestion and the project stays as it is until the person takes it.
  - *ask each time*: the person is asked at once, and the partner's call waits for the answer (`--ask-seconds`, 120 by default; after that the step stays a suggestion).
- **The person's side** is the editor's window. Without a window (`--project`) it is a socket (`--person-socket PATH`): one line each way, `take`, `drop`, `undo`, `redo`, `status`, `save PATH`.
- **Refusals are sentences.** What a tool cannot do comes back as a result marked as an error with the reason; a message that is not valid for the protocol gets the protocol's own error code.

```sh
/tmp/swz/wz partners suggest-only
/tmp/swz/swz-mcp --project ../werkkzeug3/data/kkrieger.k --person-socket "$XDG_RUNTIME_DIR/stereo-werkkzeug.sock"
```

`tests/mcp-proof.py BUILD_DIR` is a scripted partner and a scripted person: its checks run against the file's own checksum, the reference table, the `wz` command and the specification's error codes.
`tests/sdk-client.py BUILD_DIR` runs the official MCP SDK's client (the Python package `mcp`) against the server in the SDK's three ways of connecting, each under the three ways of working and with none chosen: 119 checks.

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
| `src/msg.zig` | every refusal as a sentence, and as a number with its values for a front end to translate |
| `src/partners.zig` | the partners' tools, over the C interface only: the same for the server and for a window |
| `src/mcp.zig` | the partners' server: the protocol, and the two ways of holding a project (`--project`, `--attach`) |
| `src/front.zig`, `include/stereo_werkkzeug_front.h` | the front library: an operator's panel as fields to draw, and a partner's call on a held document |
| `src/draw.zig` | `swz-draw`, one drawing in a process of its own, for a live preview |
| `src/modern.zig` | the modern operators as classes of the table, drawn at the canvas |
| `src/fit.zig` | a procedure the fitter found, laid on a page as operators |
| `src/material.zig` | the texture on a lit sphere, plane or cube with its relief, seen by two cameras |
| `src/ops/` | this tree's own modern operators: Blend, Levels, Warp, SlopeBlur, ColorMatrix |
| `src/fonts.zig`, `src/capi_fonts.zig` | this machine's fonts as the Text operator knows them, what a project keeps about a font, and what happens when a font is not there |
| `text/` | the font libraries in the core: the headers they are compiled with, and the edition's Text renderer held for the core (see its README) |
| `src/extra.zig`, `src/extra_gen.*`, `tools/gen_extra.py`, `extra/pr108/` | the 30 bitmap operators of `fr_public` pull request #108, carried unchanged, and what is made from its operator file |
| `src/ktg_bridge.cpp`, `extra/openktg/` | OpenKTG's colour matrix, called as published, and why the rest is not carried |
| `src/fitrun.zig` | `swz-fit`, the one program that knows how the fitter is started and what it writes: one procedure, or tiles cut, fitted and joined, or results laid over each other |
| `fitter/` | the fitter and the modern operators, carried as they are (see its README) |
| `editor/` | the KDE editor: `src/` the window, `po/` the ten languages and the core's catalogue, `tests/` its proofs |
| `maths/` | the maths the operators draw with: musl's, unchanged, under names of the core's own |
| `shim/portable/` | SSE2 written as plain vector arithmetic, for processors without it (WebAssembly) |
| `tests/` | the proof (`run-all.sh`, `same-bytes.sh`, `mcp-proof.py`, `sdk-client.py`, `front_test.c`), and the reference pictures' checksums |

## Credits

The operators, the project format and the tables are the work of Farbrausch and .theprodukkt: Fabian "ryg" Giesen, Sebastian "Wayfinder" Grillmaier, Tammo "kb" Hinrichs, Thomas "fiver2" Mahlke, Christoph "giZMo" Muetze, Dierk "Chaos" Ohlerich, Kai "cp" Poethkow, Ronny Pries, Dennis "Exoticorn" Ranke, Leonard "paniq" Ritter and Bastian "Tron" Zuehlke, as this repository's README names them.
The 30 operators in `extra/pr108` are the work of wangxin (wxthss82 on GitHub), from pull request #108 to `fr_public`, under the tree's BSD licence.
ColorMatrix is OpenKTG's colour matrix, written by Fabian "ryg" Giesen in 2007 and placed in the public domain.
Quad's and Grid's seam that keeps the detail's contrast follows Eric Heitz and Fabrice Neyret (2018); the relief in the material view follows Fábio Policarpo, Manuel M. Oliveira and João L. D. Comba (2005) and Natalya Tatarchuk (2006); Blend's modes are those of W3C Compositing and Blending Level 1.
The Text operator draws through FreeType (David Turner, Robert Wilhelm and Werner Lemberg; portions of this software are copyright © 2026 The FreeType Project, www.freetype.org, all rights reserved), HarfBuzz (Behdad Esfahbod and the HarfBuzz contributors), SheenBidi (Muhammad Tayyab Akram), plutovg and plutosvg (Samuel Ugochukwu), libpng (Glenn Randers-Pehrson, Cosmin Truta and the libpng authors), zlib (Jean-loup Gailly and Mark Adler) and Brotli (the Brotli authors, Google); `text/README.md` names each one's licence. The renderer on them is the edition's own (ORDER 508, "procedures from pixels").
The maths in `maths/musl` is musl's (Rich Felker and the musl contributors; Sun Microsystems and Arm Limited, as its files say), under the MIT licence.
The partners' server follows the Model Context Protocol and is proved under its official Python SDK.
The editor is built on Qt and KDE Frameworks (KXmlGui, KConfig, KI18n, KIO, KWidgetsAddons, KCoreAddons).
The core, the partners' server and the editor were written by Daniel Campos Ramos with Claude (Anthropic), for Sparky Stereo OS, Daniel Ramos's edition of SparkyLinux (by Paweł "pavroo" Pijanowski).

**Licence:** BSD 2-clause, like the tree it sits in; `maths/musl` is under musl's MIT licence; see `LICENSE.txt`. The built programs also hold the font libraries, each under its own licence (`text/README.md`).
