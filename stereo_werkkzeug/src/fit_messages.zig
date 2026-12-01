//! Fit adapter refusal templates. The core's catalogue reader lists these with the drawing messages.

pub const band = "--band {s}: a part of the picture, 0 to 0.25";
pub const overlap = "--overlap {s}: the margin of its neighbours' pixels each tile is fitted with, a part of a tile from 0 to 0.5";
pub const glyphs = "--glyphs {s}: glyph seeds are placed by none (no glyph is looked for) or by fitter (the fitter places them by itself)";
pub const jobs = "--jobs {s}: 1 to {d} tiles are fitted at a time";
pub const layer_step = "--layers names kept step {d} of the one-procedure fit, which kept steps 0 to {d}";
pub const layer_count = "--layers {s}: a Stack lays two to four results";
pub const layer_kind = "--layers {s}: each layer is 1, 1@STEP, 4, 4x2, 2x4 or 16";
pub const mask = "--mask {s}: a layer is laid by alpha, height, dark or light";
pub const two_counts = "--procedures and --layers are two ways to say the same thing; name the counts in --layers";
pub const procedures = "--procedures {s}: a picture gets 1, 4, 4x2, 2x4, 16, 8x4, 4x8 or 32 procedures";
pub const tile_tone = "--tile-tone {s}: own (each tile's procedure draws its whole tone) or join (the join lays the tone at a tile's size and above)";
pub const join_tone = "--join-tone {s}: tiles (the join lays the means the tiles' procedures draw) or photograph (the photograph's own tile means)";
pub const tone_one_procedure = "--tile-tone and --join-tone choose the tone between tiles: one procedure for the whole picture has no tiles (--procedures 4 or more)";
pub const seam = "--seam {s}: the tiles meet by cut, mix, keep or smooth";
pub const option_count = "more than {d} options";
pub const memory = "out of memory";
pub const no_procedure = "the fitter ended without a procedure";
pub const no_stack_procedure = "the fitter laid the results over each other and wrote no procedure";
pub const no_step_file = "the fitter named its step {d} and did not write {s}";
pub const fitter_path = "the path to the fitter is too long";
pub const too_many_layers = "too many layers for the fitter's command";
pub const number_expected = "{s} {s}: a number";

pub const tile_progress = "{d} procedures for this picture ({d} across, {d} down), each fitted to its own tile, {d} at a time";
pub const tile_progress_overlap = "{d} procedures for this picture ({d} across, {d} down), each fitted to its own tile and {d} pixels of its neighbours' own on every side, {d} at a time";
pub const glyph_index = "glyph seeds: the glyphs' shapes of {d} fonts are read once and kept in {s}; this takes a few minutes the first time";
pub const glyph_search = "glyph seeds: the fitter may place glyphs of the {d} fonts of {s} by itself, where one lies over the picture's ink";
pub const glyph_result = "glyph seeds: {d} of the picture's {d} procedures carry glyph seeds the fitter placed";

pub const usage = "swz-fit is started as: {s}";
pub const unnamed_fitter = "the fitter was not named (--fitter, or SWZ_FITTER), and this program cannot find its own place to look beside it";
pub const missing_fitter = "the fitter program {s} is not there or cannot be run. It is built by fitter/pixels/build.sh and installed as swz-p2p beside swz-fit; SWZ_FITTER names another place.";
pub const missing_font_index = "glyph seeds were asked for (--glyphs fitter) and no font index was named: --font-index names the file `wz fontindex` writes. Nothing was fitted.";
pub const missing_glyph_index = "glyph seeds were asked for (--glyphs fitter) and no place for the glyph index was named: --glyph-index names the file the glyphs' shapes are kept in (it is made when it is not there). Nothing was fitted.";
pub const unreadable_font_index = "glyph seeds were asked for, and the font index {s} cannot be read. Nothing was fitted; fit without glyph seeds, or make the index again (wz fontindex).";
pub const empty_font_index = "glyph seeds were asked for, and the font index {s} names no font, so the fitter has no glyph to lay over the picture. Nothing was fitted; fit without glyph seeds, or make the index again where fonts are installed (wz fontindex).";
pub const unwritable_glyph_index = "glyph seeds were asked for, and the glyph index could not be written as {s}. Nothing was fitted.";

pub const noise_lines = "noise: the picture's lines run {d:.3} clearly (ridged and billowed kinds are tried from 0.65)";
pub const noise_kind_detail = "  kind {f}: detail skew {d:.2} (the picture's {d:.2}), lines {d:.3} (the picture's {d:.3})";
pub const noise_kind_chosen = "noise kind: {f}";
pub const noise_bands = "noise: every band read, down to the picture's two by two means (bands=7 reads the seven finest, as before)";
pub const noise_octave_detail = "  {d} cells, gain {d:.1}: octaves differ {d:.3}";
pub const noise_frequency = "frequency: {d} cells across the picture for the first octave, each octave {d:.1} of the last";
pub const noise_stretch = "  stretch {d}: across against down {d:.2} (the picture's {d:.2})";
pub const noise_grain = "grain: {d} cells across, {d} down";
pub const noise_no_grain = "grain: none (across against down {d:.2})";
pub const noise_octaves = "octaves: {d} (to two pixels at {d})";
pub const noise_warp_trial = "  warp {d:.3}: the lines bend {d:.3} (the picture's {d:.3})";
pub const noise_warp = "warp: {d:.3} over {d} cells";
pub const structure_absent = "structure: none read (no repeat with a shape)";
pub const structure_repeat = "structure: the picture repeats {d} by {d} (a cell of {d} by {d} pixels at {d})";
pub const structure_diagonals = "structure: the cell's edges run on the diagonals {d:.3} (lozenges are tried from 0.12)";

pub const structure_layout = "  {f} {d} by {d} pieces a cell{f}: the cells agree {d:.3} at a shift of {d}, {d} pixels";
pub const structure_disagrees = "structure: refused, no layout's cell agrees with the picture's by 0.25 or more (best {d:.3})";
pub const framed_off = "framed tiles: not tried (framed=0)";
pub const framed_inserts = "framed tiles: the inserts layout laid as a map of its parts agrees {d:.3}";
pub const framed_trial = "  framed, a central square {d:.2} of the tile: the cells agree {d:.3} at a shift of {d}, {d} pixels";
pub const framed_chosen = "framed tiles: chosen, a central square {d:.2} of the tile with four trapezoids around it";
pub const framed_rejected = "framed tiles: not chosen (none agrees 0.01 better than the inserts layout)";
pub const pairs_off = "pairs: not tried (pairs=0)";
pub const pairs_trial = "  pairs over a cell of 1 by {d} of the picture: the checker of lozenges agrees {d:.3}";
pub const pairs_chosen = "pairs: chosen, {d} by {d} cells over the picture, the second lozenge moved {d:.2} across and {d:.2} down a cell, size {d:.2} (they agree {d:.3}, the checker {d:.3})";
pub const pairs_rejected = "pairs: not chosen (no pair agrees 0.005 better than the checker)";
pub const structure_chosen = "structure: {f}, {d} by {d} pieces over the picture, the joints moved {d:.3}, {d:.3} pieces";
pub const joints_inconclusive = "joints: no width agreed at the joints' place; the starting width {d:.2} and bevel {d:.2} are kept (said, not chosen)";
pub const joints_width = "joints: {d:.2} of a piece wide, bevel {d:.2}{f} (the cells agree {d:.3})";
pub const inserts_width = "inserts: {d:.2} of a piece across";
pub const seed_offset = "seeds: every seed word moved by {d} (seed={d})";
pub const picture_read = "the picture: {d} by {d}; milestone 1's readings above";
pub const no_seed_procedure = "glyph seeds: none for this picture; no procedure is written by this run";
pub const motif_multiple_seeds = "motif: the seed file holds {d} seeds, one per piece: the eye refused them in milestone 2, so the motif stays with the image";
pub const structure_disabled = "structure: not read (struct=none: the whole picture has none)";
pub const joints_whole = "joints at 1:1: the whole picture's, kept (their place, width and colour: the tiles must meet where the whole lays its joints)";
pub const joints_scan = "joints at 1:1: not read (joints=scan: the scan's width at 512 kept)";
pub const structure_motif = "structure: not read (a figure on a ground: its motif is the seed's)";

pub const child_pipe = "the fitter could not be started (no pipe or no process)";
pub const child_signal = "the fitter ended on its own fault (signal {d}); nothing was placed";
pub const child_exec = "the fitter program {s} could not be started";
pub const child_failed = "the fitter could not fit this picture: {s}";
pub const child_options = "too many options for the fitter's command";
pub const source_ppm = "the picture {s} could not be read as a binary PPM (P6, 255)";
pub const tile_size = "{d} by {d} procedures need a square picture whose side is a power of two and at least {d} pixels; this one is {d} by {d}";
pub const tile_write = "the tiles could not be written into {s}";
pub const tile_missing = "the fitter ended without a procedure for tile {d} of {d}";
pub const tile_options = "too many tiles for the fitter's command";
pub const tile_join_missing = "the fitter joined the tiles' procedures and wrote no procedure";
pub const glyph_make_failed = "glyph seeds were asked for, and the glyph index could not be made from the font index {s}: {s}. Nothing was fitted.";
pub const tile_tag = "tile {d} of {d} (row {d}, column {d})";
pub const seeded_tile_tag = "tile {d} of {d} (row {d}, column {d}), with glyph seeds";
pub const seeded_tag = "with glyph seeds";
pub const glyph_index_tag = "glyph index";

pub const not_square = "the picture must be square ({d}x{d})";
pub const file_open = "cannot open {s}";
pub const file_write = "cannot write {s}";
pub const short_write = "short write to {s}";
pub const path_too_long = "path too long";
pub const not_ppm = "{s}: not a PPM";
pub const not_p6 = "{s}: not a binary PPM (P6)";
pub const bad_ppm = "{s}: bad PPM header";
pub const ppm_8bit = "{s}: only 8-bit PPM";
pub const ppm_truncated = "{s}: PPM is cut short";
pub const fit_large_graph = "graph too large";
pub const fit_stage_draw = "a step of the procedure does not draw";

pub const faces_grain = "  texture {d:.2} in the faces: {d:.2} of the faces' variation between pieces (the picture's {d:.2})";
pub const inserts_colour = "insert colour {x:0>6} (the picture's mean where the drawing has its inserts)";
pub const second_threshold = "second material: asked for by eye (on=second) below the reading's threshold: {d:.3} of the pixels off the axis, alike {d:.2} (laid from 0.010 and 0.80)";
pub const second_material = "second material {x:0>6}: {d:.3} of the pixels, patches about {d:.0} pixels across ({d} cells), edge {d:.3} per pixel inside";
pub const patches_warp = "  patches warped {d:.2}: edge {d:.3} per pixel inside";
pub const second_absent = "second material: none (milestone 1's reading: {d:.3} of the pixels off the axis, alike {d:.2})";
pub const drips_absent = "drips: none (the patches run {d:.0} pixels down, {d:.0} across)";
pub const marks_skip = "cracks, stones, pits and specks: not read on a figure on a ground (the motif's edges would count as them)";
pub const cracks_absent = "cracks: none ({d:.3} of the picture in long thin dark pieces)";
pub const marks_faces = "pits and specks: read on the structure's faces only";
pub const pits_mark = "pits: {d} dark blobs of about {d:.1} pixels: Scatter, sunk";
pub const pits_threshold = "pits: {d} dark blobs of about {d:.1} pixels (8 or more of 2.5 pixels or more are pits)";
pub const specks_mark = "specks: {d} light blobs of about {d:.1} pixels: Scatter";
pub const specks_threshold = "specks: {d} light blobs of about {d:.1} pixels (8 or more of 2.5 pixels or more are specks)";
pub const light_absent = "light: none read";
pub const light_sides = "light: none read (the sides differ by {d:.3})";
pub const close_disabled = "close up: left out (close=0: milestone 2b's procedure)";
pub const final_fit = "done: the whole picture's procedure {d} operators, {d} bytes; with the tiles' Tints {d} operators, {d} bytes; {d:.1} s";

pub const step_ground = "ground: Noise, Ramp";
pub const step_glyphs = "+ the glyph seeds (Text, Scatter)";
pub const step_motif = "+ the motif (Text, Scatter)";
pub const step_faces = "Tiles, Noise in the faces, Ramp";
pub const step_noise = "Noise, Ramp";
pub const step_second = "+ second material (Noise, Ramp, Layer)";
pub const step_drips = "+ drips (Wear)";
pub const step_cracks = "+ cracks (Cells, Ramp, Layer)";
pub const step_stones = "+ stones (Scatter)";
pub const step_pits = "+ pits (Scatter)";
pub const step_specks = "+ specks (Scatter)";
pub const step_light = "+ light (Shade)";
pub const step_tint = "+ the tiles' own Tints";
pub const step_warm = "+ the warmer hue's patches (Noise, Ramp, Layer)";
pub const step_cool = "+ the cooler hue's patches (Noise, Ramp, Layer)";
pub const step_shadow = "+ the bevel, its light and its cast shadow (Shade version 2)";
pub const step_bevel = "+ the bevel and its light (Shade)";
pub const step_surface_fine = "+ the surface's noise continued finer (Noise)";
pub const step_grain_field = "+ grain (Noise into the field, Ramp read again)";
pub const step_grain = "+ grain (Noise, Layer)";
pub const step_chip = "+ chipped edges, each piece's grain and stain (Tiles version 2, Ramp read again)";
pub const step_mortar_colour = "+ mortar's own colours (Noise, Ramp, Layer)";
pub const step_mortar_noise = "+ mortar's own variation (Noise, Layer)";
pub const step_mortar_specks = "+ mortar specks (Scatter, Layer)";
pub const step_colour_patches = "+ patches of a second colour (Noise, Ramp, Layer)";
pub const step_wet = "+ wet patches (Noise, Ramp, Layer)";
pub const step_spots = "+ spots that gather, their halo and runs (Ramp on the first material, Scatter, Wear)";
pub const step_furrows = "+ furrows (Cells, Ramp, Layer)";
pub const step_knots = "+ knots (Scatter)";
pub const step_stones_shaded = "+ stones (Scatter, Shade)";
pub const step_pits_shaded = "+ pits (Scatter, Shade)";

// row 1022: a fitted texture's relief by its kind (Daniel Campos Ramos, 30 November 2026: bark's fissures sunk and
// knots popped, the brick's rounded step), chosen by the person (swz-fit --kind), never guessed from the pixels
pub const kind = "--kind {s}: the picture shows none (the procedure's own relief), bark or brick";
pub const kind_brick_square = "--kind brick in tiles keeps the whole picture's bricks in every tile, which takes square tiles: ask 4 or 16 procedures, not {d} by {d}";
pub const kind_brick_margin = "--kind brick in tiles keeps the whole picture's bricks in every tile, and a margin of the neighbours' pixels cannot hold whole bricks: ask --overlap 0, not {d:.3}";
pub const kind_brick_tiles = "brick: every tile keeps the whole picture's layout of bricks and is fitted on its own pixels, without a margin (a margin cannot hold whole bricks)";
pub const kind_brick_no_layout = "brick: the whole picture's fit read no layout of bricks, so its tiles have none to keep";
pub const kind_brick_divide = "--kind brick in tiles keeps the whole picture's bricks in every tile, and its {d} by {d} bricks do not divide into {d} by {d} tiles: fit it as one procedure, or in tiles its bricks divide into";
pub const kind_tile_no_relief = "tile {d} of {d} drew no relief of its kind, so the procedure has no relief to give";
pub const relief_operator = "the procedure's relief is an operator of its own, placed beside it under the procedure's name followed by .relief (a grey picture: the surface at 128 of 255); the Stereo page names it with the procedure";
pub const relief_stack_mask = "layers laid by dark or light weigh the colour, so their relief cannot be drawn apart: the procedure has no relief operator to name";
pub const kind_bark_fissures = "bark: fissures are the parts darker than their neighbourhood ({d:.3} of the picture each way): {d:.3} of the picture by Otsu's threshold on that darkness; the drawing's fissures are cut from darkness {d:.3} (nothing) to {d:.3} (the whole depth)";
pub const kind_bark_surface = "bark: the relief's surface at height {d:.2}; a fissure sinks below it as far as it is dark, by {d:.2} at most, each of its walls with the slope of the shading on that side";
pub const kind_bark_knot = "bark: a knot at {d:.3}, {d:.3} of the picture, {d:.3} across and {d:.3} down, where the picture's lines turn {d:.2} from their own direction (the picture's middle {d:.2})";
pub const kind_bark_knot_turn = "  knot turned {d:.2} of a turn: the drawing's lines turn {d:.2} there (the picture's {d:.2})";
pub const kind_bark_knot_drawn = "bark: the knot drawn turned {d:.2} of a turn and raised {d:.2} at its centre (Swirl)";
pub const kind_bark_no_knot = "bark: no knot (no place where the picture's lines turn from their own direction more than at its 99th hundredth, {d:.2})";
pub const kind_brick_hollow = "brick: the joint's hollow asked for (Daniel: \"u-u-u\", the brick popped, the mortar's upper half at the screen level and only its deepest valley sunk)";
pub const kind_brick_relief = "brick: the relief drawn by a Tiles of its own: the fitted layout, the joint a u (hollow 1), the bricks' edges rounded over {d:.3} of a piece, the width of the earlier brick's smooth corner; the colour's Tiles unchanged";
pub const kind_brick_mortar = "brick: the mortar's own colours read where its joint is lit (the lighter half of its core, {d} pixels); the shadow under each brick is the hollow's light";
pub const kind_levels = "the relief's three levels: the deepest point at {d}, the surface at {d}, the highest point at {d} (brightness 0 to 255)";
pub const step_bark_relief = "+ the bark's relief: fissures sunk (Carve)";
pub const step_bark_knots = "+ knots popped (Swirl)";
pub const step_brick_relief = "+ the bricks' relief: a rounded step and a u (Tiles, Ramp, Layer)";
pub const rung_readout = "step {d}: {d} operators, {d} bytes — {f}";

pub const ridges_light = "ridged, ridges light";
pub const ridges_dark = "ridged, ridges dark";
pub const billowed_reverse = "billowed, turned round";
pub const noise_fbm = "fbm";
pub const noise_billowed = "billowed";
pub const layout_grid = "grid";
pub const layout_bond = "bond";
pub const layout_checker = "checker";
pub const layout_hexagons = "hexagons";
pub const layout_lozenges = "lozenges";
pub const layout_studs = "studs";
pub const layout_octagons = "octagons";
pub const layout_planks = "planks";
pub const layout_inserts = "inserts";
pub const layout_pairs = "pairs";
pub const layout_framed = "framed";
pub const layout_sized = " (sized)";
pub const joints_with_inserts = ", inserts read with them";
pub const joints_core_mean = "the picture's mean in the joints' core at 1:1";
pub const joints_drawn_mean = "the picture's mean where the drawing has its joints";
pub const joint_colour = "joint colour {x:0>6} ({f})";
pub const bond_yes = "yes";
pub const bond_no = "no";
pub const cell_predicts = "  cell {d} by {d}: predicts {d:.1} % of the contrast of the repeats it was not made from";
pub const picture_readings = "readings: flat patches {d:.2}, hard edges {d:.2}; off-axis colour {d:.3} of the pixels, alike {d:.2}, {x:0>6}; rings best {d:.2}, {d} kept; mirror {d:.2} at {d:.2}; rows {d}, bricks {d}, bond {d:.2} at {d:.2} of a brick";
pub const picture_joints = "  joints: {x:0>6} of the shapes' colour, {d:.3} and {d:.3} of the cell wide; laid in a bond: {f}";
pub const picture_summary = "read: grain {d:.2}; colours {x:0>6} to {x:0>6}; repeats {d} by {d} (cell explains {d:.0} % of the contrast, {d} shapes); noise octaves {d} to {d}, fall {d:.2}, strength {d:.2}";
pub const relief_light = "light on the relief: the picture brightens {d:.3} with the slope across, {d:.3} down (fit share {d:.3})";

pub const whole_tag = "the picture";
pub const short_tile_tag = "tile {d} of {d}";
pub const no_glyph_seed = "no glyph seed (no glyph of the fonts lies over its ink); its procedure is the one fitted without seeds";
pub const glyph_compare_failed = "the two procedures could not be compared with the picture; the one fitted without seeds is kept";
pub const glyph_compare_kept = "glyph seeds placed: the procedure with them draws closer to the pixels (a colour value differs by {d:.2} on average, against {d:.2} without them)";
pub const glyph_compare_rejected = "a glyph lies over its ink, but the procedure with it does not draw closer to the pixels by a quarter ({d:.2} on average, against {d:.2} without it); the one fitted without seeds is kept";

pub const rings_level = "  rings {d} and {d} do not lie level: no mirror pair";
pub const rings_pair = "  rings {d} and {d}: one against the other turned left to right {d:.2}, as it lies {d:.2}";
pub const ring_position = "  ring at {d:.2}, {d:.2}, radius {d:.2}: {d:.2}";

pub const material_soft_trial = "  second material softened {d:.0} times, laid {d:.1}: edges {d:.3}, contrast {d:.2} (the picture's {d:.3}, {d:.2})";
pub const material_soft_chosen = "second material: its edges softened {d:.0} times and laid {d:.1} (read: the dark marks' edges and contrast)";
pub const material_noise_mask = "second material laid where its noise is above {d:.3} to {d:.3}";
pub const drips_wear = "drips: the patches run {d:.0} pixels down against {d:.0} across: Wear drips {d:.3} of the picture long";
pub const cracks_cells = "cracks: {d:.3} of the picture in long thin dark pieces, {d:.1} pixels apart, {d:.1} wide: Cells cracks {d} across";
pub const raised_stones = "stones: {d} light blobs of about {d:.1} pixels: Scatter, raised";
pub const bevel_requested = "bevel: asked for by eye; laid after the close-up layers, with its light";
pub const light_hollow = "light: none read on the relief; the hollow's light (0, {d:.1}) laid, so its u shows";
pub const light_disabled = "light: read, and left off by eye (light=0: the sheet of the rungs shows it with and without)";
pub const light_depth_trial = "  depth {d:.3}: the drawing brightens {d:.3} with the slope (the picture {d:.3})";
pub const light_direction = "light: from {d:.2}, {d:.2} (across, down; up 0.8), depth {d:.3}";

pub const step_bottom_alone = "the bottom result alone";
pub const step_second_alone = "the second result alone";
pub const step_third_alone = "the third result alone";
pub const step_fourth_alone = "the fourth result alone";
pub const step_stack_results = "{d} results laid over each other by {f}";
pub const step_tile_results = "{d} procedures, {d} across and {d} down";
pub const mask_alpha = "alpha";
pub const mask_height = "height";
pub const mask_dark = "dark";
pub const mask_light = "light";

pub const motif_pixel_glyph = "motif: U+{X} of {s} (chosen from the pixels: it lies over the ink by {d:.3}), {d} by {d} over the picture, {d:.3} by {d:.3} of the picture at {d:.3}, {d:.3}: Scatter of its glyph";
pub const motif_manual_glyph = "motif: U+{X} of {s} (milestone 2's seed, chosen by eye), {d} by {d} over the picture, {d:.3} by {d:.3} of the picture: Scatter of its glyph";
pub const motif_turned_glyph = "motif: U+{X} of {s} (chosen from the pixels: it lies over the ink by {d:.3}), turned by {d:.1} degrees, {d} by {d} over the picture, {d:.3} by {d:.3} of the picture at {d:.3}, {d:.3}: Text, Transform, Scatter";
pub const tile_count_full = "tiles: {d} by {d} of {d} pixels at full size ({d})";
pub const tile_tint = "  tile {d},{d}: brightness {d:.3}, saturation {d:.3}: Tint";
pub const tile_whole = "  tile {d},{d}: brightness {d:.3}, saturation {d:.3}: the whole's procedure as it is";
pub const tile_tint_count = "tiles: {d} of {d} take a Tint of their own";

pub const joints_layout_skip = "joints at 1:1: not read for this layout (its joints are not straight lines between pieces)";
pub const joints_depth_absent = "joints at 1:1: no joint stands out of the faces across the drawn joint lines (depth {d:.3} and {d:.3}); the scan's width kept";
pub const joints_width_full = "joints at 1:1: {d:.1} pixels wide at half depth, {d:.1} at a quarter (horizontal {d:.1}, upright {d:.1}; centres moved {d:.1} and {d:.1} pixels); the joint {d:.4} of a piece, the bevel {d:.4} (the scan at 512 read {d:.4} and {d:.4})";
pub const joints_dark_colour = "joints at 1:1: their colour {x:0>6}, the darkest line of the profile ({d} and {d} pixels from the drawn lines; asked for by eye, on=darkjoint)";
pub const hollow_trial = "  hollow {d:.2}, light at 0, {d:.1}: the joint's profile agrees {d:.3} with the picture's";
pub const hollow_flat = "joints at 1:1: flat (no hollow agrees 0.05 better than the flat joint: {d:.3} against {d:.3})";
pub const hollow_unread = "joints at 1:1: the hollow not read (joints under 6 pixels at full size, or no horizontal joint)";
pub const frame_insert_match = "framed tiles at 1:1: the inserts layout as a map of its parts agrees {d:.4} with the picture";
pub const frame_trial_full = "  framed, a central square {d:.2} of the tile: {d:.4}";
pub const frame_chosen_full = "framed tiles at 1:1: chosen, a central square {d:.2} of the tile and four trapezoids around it (they agree {d:.4}, the inserts layout {d:.4})";
pub const frame_rejected_full = "framed tiles at 1:1: not chosen (none agrees 0.005 better than the inserts layout)";

pub const hollow_requested = "joints at 1:1: a hollow asked for by eye (on=hollow; Daniel: \"mortar usually has a \"u\" shape to it in a depression\"): {d:.2}, the one whose profile agrees best ({d:.3}, flat {d:.3}), with a light at 0, {d:.1} unless one is read on the relief";
pub const hollow_measured = "joints at 1:1: a hollow {d:.2} (a u in a depression; with a light at 0, {d:.1} it agrees {d:.3}, flat {d:.3}; the light itself is read later on the whole relief)";
pub const frame_requested = "framed tiles at 1:1: asked for by eye (Daniel: \"one tiny centralized square with surrounding trapezoids\"); the central square's size read";
pub const joint_insert_size = "joints at 1:1: the inserts {d:.3} of a piece across (their visible side kept as the scan read it)";
pub const joint_round = "joints at 1:1: the corners rounded {d:.4} of a piece (no more than twice the joint)";
pub const joint_warp_limit = "joints at 1:1: the layout's warp {d:.4} of the picture is wider than a quarter of the joint; {d:.5} now";
pub const joint_jitter_limit = "joints at 1:1: the pieces' jitter {d:.4} of a piece is wider than a quarter of the joint; {d:.5} now";
pub const joint_filter = "joints at 1:1: under 3 pixels: their edges filtered over the pixel they fall in (Tiles version 4)";
pub const hue_main = "hue: the coloured pixels' main hue {d:.0} degrees (HSV: red 0, yellow 60, green 120)";

pub const joint_core_colour = "joints at 1:1: their colour {x:0>6} (the picture's mean in their core, {d:.0} pixels, {f})";
pub const frame_contrast = "framed tiles at 1:1: the joints {f} than the faces in the map ({f})";
pub const hue_small = "hue: {f} pixels {d:.3} of the picture (laid from 0.005): none";
pub const hue_patches = "hue: {f} pixels {d:.3} of the picture, mean {x:0>6}, patches about {d:.0} pixels across ({d} cells, warp {d:.2}): laid where its noise is above {d:.3} to {d:.3}";
pub const bevel_trial = "  bevel {d:.3} of a piece: the picture brightens {d:.3} across, {d:.3} down with its slopes (fit share {d:.3})";
pub const bevel_chosen = "bevel: asked for by eye ({s}); {d:.3} of a piece, where the picture's light agrees best with the slopes (fit share {d:.3}; it was {d:.3})";
pub const bevel_light_threshold = "light: under the reading's threshold (fit share {d:.3}, laid from 0.010), laid because the eye asked for the bevel";
pub const bevel_light_corner = "light: no direction read on the bevel; from the top left (-0.42, -0.42), said";
pub const bevel_light_final = "light: from {d:.2}, {d:.2} (across, down; up 0.8), depth {d:.3} (Shade version 2 reading the structure's own relief, on the widened bevel; no shadow)";
pub const shadow_trial = "  shadow {d:.3} of the picture long, strength {d:.1}: detail differs {d:.5}";
pub const shadow_final = "light: from {d:.2}, {d:.2} (across, down; up 0.8), depth {d:.3}, its cast shadow {d:.3} of the picture long, strength {d:.1} (Shade version 2, asked for by eye: on=shadow)";
pub const structure_inherited = "structure: the whole picture's ({s}), {d} by {d} pieces here (the tile at column {d}, row {d} of {d} by {d}), phase {d:.3}, {d:.3}";
pub const structure_inherited_colour = "structure: the joints' colour {x:0>6}, the whole's";

pub const joints_both = "both directions";
pub const joints_horizontal = "the horizontal joints, whose place was read";
pub const joints_vertical = "the upright joints, whose place was read";
pub const joints_brighter = "lighter";
pub const joints_darker = "darker";
pub const frame_user = "framed asked for by eye: on=framed";
pub const frame_if_better = "framed chosen only where it agrees better";
pub const hue_warmer = "warmer";
pub const hue_cooler = "cooler";
pub const operator_value_count = "{s} version {d}: {d} values given, {d} needed";
pub const ramp_few_pixels = "a Ramp has too few pixels to read its colours from ({d} drawn, {d} in the picture)";
pub const structure_no_tiles = "struct={s}: the procedure holds no Tiles";
pub const structure_scale = "struct={s}: {d} by {d} pieces do not divide by the tile's scale {d}";

pub const close_too_small = "close up: the picture is {d} pixels; the close-up readings need 1024 or more, so none is read";
pub const close_views = "close up: C, the central half at {d} pixels ({f}), and H, the whole at {d} pixels";
pub const close_motif = "close up: a figure on a ground; the marks are not read (the motif's edges would count)";
pub const close_seconds = "close up: {d:.1} s";
pub const grain_off = "grain: left off by eye (off=grain)";
pub const grain_motif = "grain: a figure on a ground; the ground's detail at 1:1 is {d:.4}, drawn {d:.4} (grain from 1.4 times)";
pub const grain_ground_none = "grain: none on the ground";
pub const grain_bands = "grain: at 1:1 the picture's 2, 4 and 8 pixel bands are {d:.2}, {d:.2}, {d:.2} stronger (log variance) than the drawing's (grain is laid from 0.70)";
pub const grain_none = "grain: none";
pub const surface_fine_trial = "  the surface's noise {d} octave(s) finer: bands {d:.2} {d:.2} {d:.2} (the picture's {d:.2} {d:.2} {d:.2}), across against down {d:.2} (the picture's {d:.2})";
pub const grain_fall_trial = "  grain {d:.2}, fall {d:.2}: bands {d:.2} {d:.2} {d:.2} (the picture's {d:.2} {d:.2} {d:.2})";
pub const grain_surface_chosen = "grain: the surface's own noise continued {d} octave(s) finer (it matches the picture's bands and grain better than a grain of its own: {d:.3} against {d:.3})";
pub const grain_into_field = "grain: a Noise of 128 cells, 4 octaves, each {d:.2} of the last, laid at a strength of {d:.2} into the field before its Ramp (grainat=field; the Ramp read again on the whole)";
pub const grain_over_colour = "grain: a Noise of 128 cells, 4 octaves, each {d:.2} of the last, laid at a strength of {d:.2} over the surface's colours (Layer, detail)";

pub const close_one_to_one = "1:1";
pub const close_reduced = "reduced";

pub const close_omitted = "{f}: left off by eye (off={s})";
pub const close_chips = "chips";
pub const close_mortar = "mortar";
pub const close_patches = "patches";
pub const close_spots = "spots";
pub const close_furrows = "furrows";
pub const close_knots = "knots";
pub const close_stones = "stones";
pub const close_pits = "pits";

pub const chip_trial = "  chip {d:.2} of {d} cells: the joints' outline {d:.4} per pixel inside (the picture's {d:.4})";
pub const chips_none = "chips: none (the picture's joints are not more ragged than drawn: {d:.4} against {d:.4}; chips from 1.2 times)";
pub const chips_chosen = "chips: {d:.2} of a piece's side, {d} noise cells across";
pub const fine_grain_asked = "grain: the finest grains only, asked for by eye (on=finegrain): 1024 and 2048 cells";
pub const face_grain_trial = "  grain {d:.2} of {d} cells, stain {d:.2}: the faces' detail {d:.4} {d:.4} {d:.4} (the picture's {d:.4} {d:.4} {d:.4}){f}";
pub const face_grain_none = "grain: none in the faces (the picture's faces {d:.4}, drawn {d:.4})";
pub const face_grain_chosen = "grain: each piece's own grain {d:.2} of {d} cells and stain {d:.2} (Tiles version 2)";
pub const mortar_spread = "mortar: the joints hold {d:.3} of the picture at 1:1, their colour {d:.3} from the faces' (the faces spread {d:.3}; a mortar of its own from 0.03 of the picture and half a spread apart)";
pub const mortar_noise_threshold = "mortar: the joints' colours spread {d:.4} in the picture, {d:.4} drawn (noise in the mortar from twice the drawn and 0.01 more)";
pub const mortar_colours_trial = "  mortar colours {d:.2}: the joints spread {d:.4} along their own colour axis, the middle half's spread (the picture's {d:.4})";
pub const mortar_ramp_applied = "mortar: its own colours (a Ramp along the joints' colour axis {d:.2} {d:.2} {d:.2}) laid {d:.2} into the joints";
pub const mortar_noise_trial = "  mortar noise {d:.2}: the joints spread {d:.4} (the picture's {d:.4})";
pub const mortar_noise_applied = "mortar: a Noise of 96 cells laid {d:.2} into the joints (Layer version 2, the joints as a falling mask)";
pub const mortar_colours_kept = "mortar: its colours as drawn";

pub const face_grain_above = ": raises a band above the picture's, not taken";

pub const mortar_specks_read = "mortar specks: {d} light marks of about {d:.1} pixels in the joints at 1:1 (specks: 6 or more, 10 pixels or more each)";
pub const mortar_specks_drawn = "mortar specks: Scatter version 2, {d} cells across, light, laid in the joints only";
pub const patches_already = "patches: milestone 2b's second material is laid already";
pub const patches_leaning = "patches: colours leaning one way ({d}): {d:.3} of the whole, in patches about {d:.0} pixels across at {d}";
pub const patches_close_warp = "  patches warped {d:.2}: edge {d:.3} per pixel inside (the picture's {d:.3})";
pub const patches_close_chosen = "patches: a second colour {x:0>6} ({d:.3} of the whole) in ragged patches of {d} cells (warp {d:.2}), laid where the noise is above {d:.3} to {d:.3}";
pub const wet_match = "wet: over blocks of {d} pixels the brightness and the detail agree {d:.2} (dark and smooth patches from 0.50)";
pub const wet_applied = "wet: {d:.2} of the whole in dark smooth patches of {d} cells, the surface multiplied there by {d:.2} {d:.2} {d:.2}";
pub const spots_already = "spots: the second colour is laid as patches already";
pub const spots_measured = "spots: the darkest fifth of the whole at {d}, its granules joined, lies {d:.2} in {d} compact marks of about {d:.1} pixels, gathered {d:.1}, {d:.2} spreads darker than the rest (spots: 0.45 in 30 or more, 5 pixels, 2.2 spreads)";
pub const spots_asked = "spots: asked for by eye (on=spots) below the reading's thresholds; every value below is still read from the pixels";
pub const spots_replaced_material = "spots: milestone 2b's second material (a Layer through a noise) is taken out; the spots carry it";
pub const spots_ramp_read = "spots: the surface's Ramp read again on the first material alone ({d:.2} of the whole)";
pub const spots_applied = "spots: {d} cells across, size {d:.2} of a cell, {d:.1} times as long down, gathered {d:.1}; the spot {x:0>6}, the stain {x:0>6}";

pub const halo_read = "halo: beside the spots {d:.3} of the pixels are stained, far from them {d:.3} (a halo from 1.5 times)";
pub const halo_wear = "halo: Wear grow over {d:.4} of the picture in the stain's colour";
pub const drips_darkest = "drips: at 1:1 the darkest fifth stays alike {d:.0} pixels down, {d:.0} across (runs from 1.3 times)";
pub const drips_spots = "drips: Wear drips {d:.3} of the picture long from the spots";
pub const spots_soft_trial = "  spots softness {d:.2}, laid {d:.2}: edges {d:.3}, contrast {d:.2} (the picture's {d:.3}, {d:.2})";
pub const spots_soft_chosen = "spots: softness {d:.2}, laid {d:.2} (read: the darkest fifth's edges and contrast)";
pub const furrows_measured = "furrows: at 1:1 the dark lines run {d:.1} pixels down and {d:.1} across ({d:.2} times longer one way; drawn {d:.2}), {d:.2} of them across a row (furrows from 1.5 times, and 1.2 times the drawn)";
pub const furrows_none = "furrows: none";
pub const furrows_trial = "  furrow width {d:.3}: {d:.3} of the picture in dark lines, runs {d:.1} pixels long (the picture's {d:.3}, {d:.1})";
pub const furrows_drawn = "furrows: Cells version 2 cracks, {d} across by {d} down, width {d:.3} wandering 0.8, darkened to the picture's darkest";

pub const knots_already = "knots: the dark marks are the spots already";
pub const knots_measured = "knots: {d} large dark compact marks of about {d:.1} pixels in the whole at {d} (knots: 3 to 40, of 300 pixels or more each)";
pub const knots_drawn = "knots: Scatter version 2, {d} cells across at a density of 0.3, rough dark ellipses {d:.1} times as long down";
pub const marks_light_none = "  light on them: none read (the sides differ by {d:.3})";
pub const marks_light_trial = "  light depth {d:.3}: the drawn marks' sides differ by {d:.3} (the picture's {d:.3})";
pub const marks_light_used = "  light on them: from {d:.2}, {d:.2}, depth {d:.3} (Shade)";
pub const stones_measured = "stones: the lightest fifth of the whole at {d}, joined, lies {d:.2} in {d} compact marks of about {d:.1} pixels, {d:.2} spreads lighter than the rest (stones: 0.45 in 8 or more, 5 pixels, 2.2 spreads)";
pub const stones_drawn_close = "stones: Scatter version 2, {d} cells across, rough light raised discs in {x:0>6}";
pub const pits_measured = "pits: in the whole at {d} {d} dark compact marks of about {d:.1} pixels, drawn {d} (pits: 3 or more, of 40 pixels or more each, twice the drawn)";
pub const pits_drawn_close = "pits: Scatter version 2, {d} cells across, rough sunk discs";
pub const pits_light_skipped = "  light on them: not laid on a structure whose joints were read at 1:1 (the pieces' narrow edges went black)";

pub const close_ramp_order = "close up: the faces' Ramp does not follow the structure";

pub const bad_shard = "bad shard";
pub const bad_shard_count = "bad shard count";
pub const bad_fitter_value = "bad {s}";
pub const region_syntax = "region=RX,RY";
pub const region_bounds = "region=RX,RY: two shares of the side, above 0 and at most 1";
pub const seedlike_bounds = "seedlike=L: how well a glyph must lie over the ink for the fitter to take it, 0.5 to 1";
pub const structure_syntax = "struct=WHOLE.script,COLS,ROWS,COL,ROW";
pub const fitter_unknown_option = "{s}: {s} is not known ({s})";
pub const grid_integer = "grid: {s} is a whole number";
pub const grid_size_bounds = "grid: 1 to 8 columns and rows, at most {d} tiles";
pub const grid_too_many = "grid: more than {d} procedures";
/// row 1022, continuation 4: the tone between tiles
pub const photo_means_count = "{s}: photo= gives {d} colours; the procedures are {d}";
pub const join_photo_mean = "tile {d}: the join lays the photograph's mean #{x:0>6} (its procedure draws #{x:0>6})";
pub const noise_tile_tone_join = "noise: the tone at the tile's size and above is left to the join; the first octave has 4 cells or more and the two coarsest bands are not read";
pub const stack_unknown_mask = "stack: mask={s} is not known (alpha, height, dark, light)";
pub const stack_too_many = "stack: more than four procedures";
pub const stack_bottom_mask = "stack: the bottom procedure is laid on nothing; give a layer's mask and amount before the layer's own script";

pub const glyph_index_count = "glyph index: {d} glyphs of {d} fonts";
pub const glyph_index_no_font = "WZ_GLYPHINDEX is set and WZ_FONTINDEX is not: the glyph index's fonts are named by the font index";
pub const glyph_index_cut = "the glyph index {s} is not a whole number of entries";
pub const glyph_index_font_count = "the glyph index names font {d} and the font index has {d}";
pub const glyph_index_sort = "the glyph index is not sorted by font";
pub const glyph_index_missing = "glyph seeds were asked for and there is no glyph index: WZ_GLYPHINDEX and WZ_FONTINDEX name it and the font index it was made from (p2p glyphindex)";
pub const seed_line_long = "seed record line too long";
pub const glyph_shades = "glyph seeds: the two shades cover {d:.2} and {d:.2} of the picture; the larger one is read as the ink too";
pub const glyph_piece_keep = "glyph seeds: read piece by piece, the picture's ink lies over its glyphs by {d:.3}; as the mean cell of a repeat by {d:.3}: the pieces are kept";
pub const glyph_repeat_keep = "glyph seeds: the repeat's one glyph is kept ({d:.3}; read piece by piece: {d:.3})";
pub const glyph_cell_mean = "glyph seeds: over the picture's {d} cells themselves the glyph lies by {d:.3} on average (over their mean cell by {d:.3})";
pub const glyph_whole_keep = "glyph seeds: one glyph over all the ink is kept ({d:.3}); the pieces read on their own lie over their glyphs by {d:.3} of the ink";
pub const glyph_not_enough = "no glyph seed: no glyph of the index lies over the ink by {d:.2} and better than a box or a disc by 0.05";
pub const glyph_figure_absent = "no glyph seed: the picture is no figure on a ground (separation {d:.2}; the fitter looks for glyphs by itself from {d:.2}; or no ink)";

pub const glyph_otsu_repeat = "glyph seeds: the picture repeats {d} by {d}{f}; its mean cell is {d} by {d} pixels; two shades by Otsu: separation {d:.2}; the ink is the {f}, {d:.3} of the cell";
pub const glyph_otsu_whole = "glyph seeds: the picture does not repeat; its own {d} by {d} pixels are read; two shades by Otsu: separation {d:.2}; the ink is the {f}, {d:.3} of them";
pub const glyph_piece_count = "glyph seeds: {d} piece(s) have a glyph; they hold {d:.2} of the ink{f}";
pub const glyph_ink_edge = "  all the ink: it reaches the tile's edge, so it is no whole glyph; its pieces are read on their own";
pub const glyph_ink_small = "  all the ink: {d} by {d} pixels, too small to tell glyphs apart (the fitter reads pieces from {d} pixels on their longer side)";
pub const glyph_proportions_none = "  {f}: no outline glyph of the index has its proportions";
pub const glyph_match_found = "  {f}: U+{X:0>4} of {s} lies over it by {d:.3} (a box or a disc {d:.3}; cell for cell {d:.3} and {d:.3}), turned by {d:.1} degrees{f}; {d} bytes";
pub const glyph_match_none = "  {f}: no glyph (the best lies over it by {d:.3}, a box or a disc by {d:.3}; cell for cell {d:.3} and {d:.3}; the fitter takes a glyph by itself from {d:.2}, turned from {d:.2}, and only one that draws the piece better than a box or a disc)";

pub const glyph_ink_tag = "all the ink";
pub const glyph_piece_tag = "piece {d} ({d} by {d} pixels)";
pub const glyph_pattern_bond = " in a bond";
pub const glyph_lighter_shade = "lighter shade";
pub const glyph_darker_shade = "darker shade";
pub const glyph_whole_worse = " (one glyph over all the ink lay less well)";
pub const glyph_drawing_tag = ", a drawing";

pub const repeat_refused = "  a repeat seen in the means is refused: its cell predicts {d:.0} % of the other repeats";
pub const perlin_draw = "Perlin does not draw";
pub const character_utf8 = "character U+{X} cannot be written as UTF-8";
pub const strings_overflow = "more than {d} different strings";
pub const operators_overflow = "more than {d} operators";
pub const script_no_out = "no out line";
pub const script_no_out_name = "out line without a name";
pub const script_too_long = "script too long";
pub const picture_minimum = "the picture must be square, a power of two, at least {d} pixels";
pub const seed_bad_number = "the seed file holds a number that is none";
pub const seed_too_many = "the seed file holds more than {d} seeds";
pub const seed_truncated = "the seed file is cut short";
pub const seed_no_font = "the seed file says seed 1 and names no font";
pub const seed_char_number = "the seed's character is not a number";
pub const seed_colour_number = "the seed's colour is not a number";
pub const script_draw_failed = "{s} does not draw";
pub const script_long_string = "{s}: a string longer than {d} bytes";
pub const script_bad_string = "{s}: bad string {s}";
pub const script_bad_word = "{s}: bad word {s}";
pub const script_unknown_input = "{s}: input {s} is not defined above it";
pub const script_inputs_overflow = "{s}: more than {d} inputs";
pub const script_no_inputs = "{s}: no inputs";
pub const script_no_operator = "{s}: no operator";
pub const script_unknown_operator = "{s}: operator {s} is not known";

pub const grid_tile_count = "grid: {d} by {d} tiles take {d} procedures, {d} given";
pub const grid_joined = "grid: {d} by {d}, {d} operators, {d} bytes (seam {f}, band {d:.3})";
pub const grid_already = "grid: {s} is already a {s}";
pub const stack_bottom_layer = "layer 1 (bottom): {s}, {d} operators, {d} bytes";
pub const stack_layer = "layer {d}: {s}, {d} operators, {d} bytes; laid by {f}, amount {d:.2}, from {d:.3} to {d:.3}";
pub const quad_ops_limit = "quad: the four procedures hold more than {d} operators";
pub const quad_part_draw = "quad: the {f} procedure ({s}) does not draw";
pub const quad_joined = "quad: {d} operators, {d} bytes (seam {f}, band {d:.3})";
pub const quad_already = "quad: {s} is already a Quad";
pub const stack_layer_count = "stack: two to four procedures, {d} given";
pub const stack_joined = "stack: {d} layers, {d} operators, {d} bytes";
pub const stack_already = "stack: {s} is already a Stack";
pub const grid_tile_result = "tile {d} (row {d}, column {d}): {d} operators, {d} bytes, mean colour {x:0>6}";
pub const join_ops_limit = "{s}: the procedures hold more than {d} operators";
pub const quad_part_result = "{f}: {d} operators, {d} bytes, mean colour {x:0>6}";

pub const seam_cut = "cut";
pub const seam_mix = "mix";
pub const seam_keep = "keep";
pub const seam_smooth = "smooth";
pub const quad_top_left = "top left";
pub const quad_top_right = "top right";
pub const quad_bottom_left = "bottom left";
pub const quad_bottom_right = "bottom right";

pub const draw_grid_count = "refused: a Grid of {d} by {d} tiles takes {d} procedures, the graph gives {d}";
pub const draw_grid_nested = "refused: a Grid's inputs hold a {s} (one Grid per procedure, its last operator; a Stack may lay Grids)";
pub const draw_quad_count = "refused: a Quad takes four procedures, the graph gives {d}";
pub const draw_quad_nested = "refused: a Quad's inputs hold a {s} (one Quad per procedure, its last operator; a Stack may lay Quads)";
pub const draw_stack_count = "refused: a Stack lays two to four procedures, the graph gives {d}";
pub const draw_stack_inner = "refused: a Stack's procedure {d} holds another Stack (one Stack per procedure, its last operator)";
pub const draw_stack_another = "refused: a Stack's procedure {d} is another Stack";
pub const draw_final_operator = "refused: a {s} is the procedure's last operator (it draws whole procedures, each on its own canvas)";
pub const draw_layer_failed = "refused: the {s}'s procedure {d} does not draw";

pub const glyph_freetype_start = "FreeType did not start";
pub const glyph_index_written = "glyphindex: {d} glyphs with ink ({d} from colour fonts), {d} fonts not opened";

pub const render_vertex = "refused: v{d} {s}: {f}";
pub const render_quad = "refused: Quad: {f}";
pub const render_grid = "refused: Grid: {f}";
pub const render_stack = "refused: Stack: {f}";
pub const render_diagnosis_missing = "the renderer refused without a diagnostic record; inspect swz-p2p's error output";
pub const stack_unknown_option = "stack: {s} is not known (mask=alpha|height|dark|light, amount=A, lo=L, hi=H before a layer's script)";

pub const templates = [_][]const u8{
    render_vertex,
    render_quad,
    render_grid,
    render_stack,
    render_diagnosis_missing,
    stack_unknown_option,
    "{s}: input {d} is {d}x{d}, the canvas {d}x{d}",
    "{s} takes {d} input(s), the graph gives {d}",
    "{s} has no version word (the first word must say the version)",
    "{s}: no memory for a {d}x{d} picture",
    "{s} {d} is outside {d}..{d}",
    "{s} version {d} is not known (this module draws version {d})",
    "{s} version {d} is not known (this module draws versions 1 to {d})",
    "Grid: {d} by {d} tiles take {d} procedures, the graph gives {d}",
    "{s} version {d} holds {d} words, the graph gives {d}",
    "Ramp: place {d} is {d}, outside 0..1",
    "Ramp: place {d} ({d}) lies before place {d} ({d}); places must rise",
    "Scatter: an instance reaches {d} cells; at most 3 (size times aspect too large for the grid)",
    "Stack lays two to four procedures, the graph gives {d}",
    "Tiles: layout {d} needs version 3",
    "Wear: out of memory",
    "Wear: drips {d} pixels long; at most 4096",
    "Wear: a radius of {d} pixels; at most 2048",
    "the operator code stopped on a check (%.100s, line %d)",
    "font height %g of the picture is outside what this module draws",
    "character width %g of the picture is outside what this module draws",
    "takes %d input(s), the graph gives %d",
    "takes no input, the graph gives %d",
    "size exponents %d and %d are outside 0..12 (a side of 1 to 4096 pixels)",
    "new size %d, %d is outside 0..13",
    "a %lldx%lld picture needs about %lld MB and the graph already holds %lld MB; the limit is %lld MB",
    "merge of pictures of different sizes",
    "Text version %d is not known (1: werkkzeug3's, 2: any font, any character)",
    "is not an operator of this module",
    "the font map %.200s cannot be read",
    "the font map has a line that is not  name = file | sentence: %.150s",
    "the font map has more than %d names",
    "the font map needs a name, a file and a sentence on every line: %.120s",
    "more than %d font names in one drawing",
    "no font map is given and the font index %.200s cannot be read",
    "no font map is given and no font index is given: set WZ_FONTINDEX to the index file (p2p fontindex)",
    "the text asks for the font \"%s\": it is not installed on this machine, no font of that family is in the font index, and no free font stands in for it",
    "the text asks for the font \"%s\" and the font map has no line for it",
    "the font file for \"%s\" cannot be read as a font: %.200s",
    "the font file for \"%s\" has no outlines (a bitmap font is not drawn): %.200s",
    "the text's height is less than one pixel",
    "a text page of %d by %d is outside what this module draws",
    "the text sets a character width and the font \"%s\" states no average width (OS/2 xAvgCharWidth)",
    "no memory for a text page of %d by %d",
    "no font index is given: set WZ_FONTINDEX to the index file (p2p fontindex)",
    "the font index %.200s cannot be read",
    "the text asks for the font \"%.120s\" and the font index has no entry of that name",
    "the font file of \"%.120s\" cannot be read as a font: %.200s",
    "the axis value \"%s\" is not tag=number",
    "the text sets axes and %s is not a variable font",
    "%s has no axis %s",
    "axis %s asks %g and %s has the range %g to %g",
    "FreeType refused the axis values for %s",
    "the text sets a character width and %s states no average width (OS/2 xAvgCharWidth)",
    "the bidirectional algorithm did not start",
    "form %d is none of auto, outline, COLR, SVG, colour bitmap, bitmap strike (0 to 5)",
    "flags 0x%x: version 2 draws plain text only (1 centre across, 2 centre down)",
    "the text of a version 2 Text is not valid UTF-8",
    "palette %d is asked and %s has %u palette(s)",
    "%s has no bitmap strike to draw from",
    "U+%04X has no %s form in %s",
    "U+%04X: its %s form could not be drawn",
    "bold, italics and symbols are werkkzeug4's; werkkzeug3's Text has none and this module does not draw them",
    band,
    overlap,
    kind,
    kind_brick_square,
    kind_brick_margin,
    kind_brick_tiles,
    kind_brick_no_layout,
    kind_brick_divide,
    kind_tile_no_relief,
    relief_operator,
    relief_stack_mask,
    kind_bark_fissures,
    kind_bark_surface,
    kind_bark_knot,
    kind_bark_knot_turn,
    kind_bark_knot_drawn,
    kind_bark_no_knot,
    kind_brick_hollow,
    kind_brick_relief,
    kind_brick_mortar,
    kind_levels,
    glyphs,
    jobs,
    layer_step,
    layer_count,
    layer_kind,
    mask,
    two_counts,
    procedures,
    seam,
    option_count,
    memory,
    no_procedure,
    no_stack_procedure,
    no_step_file,
    fitter_path,
    too_many_layers,
    number_expected,
    tile_progress,
    tile_progress_overlap,
    glyph_index,
    glyph_search,
    glyph_result,
    usage,
    unnamed_fitter,
    missing_fitter,
    missing_font_index,
    missing_glyph_index,
    unreadable_font_index,
    empty_font_index,
    unwritable_glyph_index,
    noise_lines,
    noise_kind_detail,
    noise_kind_chosen,
    noise_bands,
    noise_octave_detail,
    noise_frequency,
    noise_stretch,
    noise_grain,
    noise_no_grain,
    noise_octaves,
    noise_warp_trial,
    noise_warp,
    structure_absent,
    structure_repeat,
    structure_diagonals,
    structure_layout,
    structure_disagrees,
    framed_off,
    framed_inserts,
    framed_trial,
    framed_chosen,
    framed_rejected,
    pairs_off,
    pairs_trial,
    pairs_chosen,
    pairs_rejected,
    structure_chosen,
    joints_inconclusive,
    joints_width,
    inserts_width,
    seed_offset,
    picture_read,
    no_seed_procedure,
    motif_multiple_seeds,
    structure_disabled,
    joints_whole,
    joints_scan,
    structure_motif,
    child_pipe,
    child_signal,
    child_exec,
    child_failed,
    child_options,
    source_ppm,
    tile_size,
    tile_write,
    tile_missing,
    tile_options,
    tile_join_missing,
    glyph_make_failed,
    tile_tag,
    seeded_tile_tag,
    seeded_tag,
    glyph_index_tag,
    not_square,
    file_open,
    file_write,
    short_write,
    path_too_long,
    not_ppm,
    not_p6,
    bad_ppm,
    ppm_8bit,
    ppm_truncated,
    fit_large_graph,
    fit_stage_draw,
    faces_grain,
    inserts_colour,
    second_threshold,
    second_material,
    patches_warp,
    second_absent,
    drips_absent,
    marks_skip,
    cracks_absent,
    marks_faces,
    pits_mark,
    pits_threshold,
    specks_mark,
    specks_threshold,
    light_absent,
    light_sides,
    close_disabled,
    final_fit,
    ridges_light,
    ridges_dark,
    billowed_reverse,
    noise_fbm,
    noise_billowed,
    layout_grid,
    layout_bond,
    layout_checker,
    layout_hexagons,
    layout_lozenges,
    layout_studs,
    layout_octagons,
    layout_planks,
    layout_inserts,
    layout_pairs,
    layout_framed,
    layout_sized,
    joints_with_inserts,
    joints_core_mean,
    joints_drawn_mean,
    joint_colour,
    bond_yes,
    bond_no,
    cell_predicts,
    picture_readings,
    picture_joints,
    picture_summary,
    relief_light,
    whole_tag,
    short_tile_tag,
    no_glyph_seed,
    glyph_compare_failed,
    glyph_compare_kept,
    glyph_compare_rejected,
    rings_level,
    rings_pair,
    ring_position,
    material_soft_trial,
    material_soft_chosen,
    material_noise_mask,
    drips_wear,
    cracks_cells,
    raised_stones,
    bevel_requested,
    light_hollow,
    light_disabled,
    light_depth_trial,
    light_direction,
    step_bottom_alone,
    step_second_alone,
    step_third_alone,
    step_fourth_alone,
    step_stack_results,
    step_tile_results,
    mask_alpha,
    mask_height,
    mask_dark,
    mask_light,
    motif_pixel_glyph,
    motif_manual_glyph,
    motif_turned_glyph,
    tile_count_full,
    tile_tint,
    tile_whole,
    tile_tint_count,
    joints_layout_skip,
    joints_depth_absent,
    joints_width_full,
    joints_dark_colour,
    hollow_trial,
    hollow_flat,
    hollow_unread,
    frame_insert_match,
    frame_trial_full,
    frame_chosen_full,
    frame_rejected_full,
    hollow_requested,
    hollow_measured,
    frame_requested,
    joint_insert_size,
    joint_round,
    joint_warp_limit,
    joint_jitter_limit,
    joint_filter,
    hue_main,
    joint_core_colour,
    frame_contrast,
    hue_small,
    hue_patches,
    bevel_trial,
    bevel_chosen,
    bevel_light_threshold,
    bevel_light_corner,
    bevel_light_final,
    shadow_trial,
    shadow_final,
    structure_inherited,
    structure_inherited_colour,
    joints_both,
    joints_horizontal,
    joints_vertical,
    joints_brighter,
    joints_darker,
    frame_user,
    frame_if_better,
    hue_warmer,
    hue_cooler,
    operator_value_count,
    ramp_few_pixels,
    structure_no_tiles,
    structure_scale,
    close_too_small,
    close_views,
    close_motif,
    close_seconds,
    grain_off,
    grain_motif,
    grain_ground_none,
    grain_bands,
    grain_none,
    surface_fine_trial,
    grain_fall_trial,
    grain_surface_chosen,
    grain_into_field,
    grain_over_colour,
    close_one_to_one,
    close_reduced,
    close_omitted,
    close_chips,
    close_mortar,
    close_patches,
    close_spots,
    close_furrows,
    close_knots,
    close_stones,
    close_pits,
    chip_trial,
    chips_none,
    chips_chosen,
    fine_grain_asked,
    face_grain_trial,
    face_grain_none,
    face_grain_chosen,
    mortar_spread,
    mortar_noise_threshold,
    mortar_colours_trial,
    mortar_ramp_applied,
    mortar_noise_trial,
    mortar_noise_applied,
    mortar_colours_kept,
    face_grain_above,
    mortar_specks_read,
    mortar_specks_drawn,
    patches_already,
    patches_leaning,
    patches_close_warp,
    patches_close_chosen,
    wet_match,
    wet_applied,
    spots_already,
    spots_measured,
    spots_asked,
    spots_replaced_material,
    spots_ramp_read,
    spots_applied,
    halo_read,
    halo_wear,
    drips_darkest,
    drips_spots,
    spots_soft_trial,
    spots_soft_chosen,
    furrows_measured,
    furrows_none,
    furrows_trial,
    furrows_drawn,
    knots_already,
    knots_measured,
    knots_drawn,
    marks_light_none,
    marks_light_trial,
    marks_light_used,
    stones_measured,
    stones_drawn_close,
    pits_measured,
    pits_drawn_close,
    pits_light_skipped,
    close_ramp_order,
    bad_shard,
    bad_shard_count,
    bad_fitter_value,
    region_syntax,
    region_bounds,
    seedlike_bounds,
    structure_syntax,
    fitter_unknown_option,
    grid_integer,
    grid_size_bounds,
    grid_too_many,
    photo_means_count,
    tile_tone,
    join_tone,
    tone_one_procedure,
    join_photo_mean,
    noise_tile_tone_join,
    stack_unknown_mask,
    stack_too_many,
    stack_bottom_mask,
    glyph_index_count,
    glyph_index_no_font,
    glyph_index_cut,
    glyph_index_font_count,
    glyph_index_sort,
    glyph_index_missing,
    seed_line_long,
    glyph_shades,
    glyph_piece_keep,
    glyph_repeat_keep,
    glyph_cell_mean,
    glyph_whole_keep,
    glyph_not_enough,
    glyph_figure_absent,
    glyph_otsu_repeat,
    glyph_otsu_whole,
    glyph_piece_count,
    glyph_ink_edge,
    glyph_ink_small,
    glyph_proportions_none,
    glyph_match_found,
    glyph_match_none,
    glyph_ink_tag,
    glyph_piece_tag,
    glyph_pattern_bond,
    glyph_lighter_shade,
    glyph_darker_shade,
    glyph_whole_worse,
    glyph_drawing_tag,
    repeat_refused,
    perlin_draw,
    character_utf8,
    strings_overflow,
    operators_overflow,
    script_no_out,
    script_no_out_name,
    script_too_long,
    picture_minimum,
    seed_bad_number,
    seed_too_many,
    seed_truncated,
    seed_no_font,
    seed_char_number,
    seed_colour_number,
    script_draw_failed,
    script_long_string,
    script_bad_string,
    script_bad_word,
    script_unknown_input,
    script_inputs_overflow,
    script_no_inputs,
    script_no_operator,
    script_unknown_operator,
    grid_tile_count,
    grid_joined,
    grid_already,
    stack_bottom_layer,
    stack_layer,
    quad_ops_limit,
    quad_part_draw,
    quad_joined,
    quad_already,
    stack_layer_count,
    stack_joined,
    stack_already,
    grid_tile_result,
    join_ops_limit,
    quad_part_result,
    seam_cut,
    seam_mix,
    seam_keep,
    seam_smooth,
    quad_top_left,
    quad_top_right,
    quad_bottom_left,
    quad_bottom_right,
    draw_grid_count,
    draw_grid_nested,
    draw_quad_count,
    draw_quad_nested,
    draw_stack_count,
    draw_stack_inner,
    draw_stack_another,
    draw_final_operator,
    draw_layer_failed,
    glyph_freetype_start,
    glyph_index_written,
} ++ step_labels ++ [_][]const u8{rung_readout};

pub const step_labels = [_][]const u8{
    step_ground,
    step_glyphs,
    step_motif,
    step_faces,
    step_noise,
    step_second,
    step_drips,
    step_cracks,
    step_stones,
    step_pits,
    step_specks,
    step_light,
    step_tint,
    step_warm,
    step_cool,
    step_shadow,
    step_bevel,
    step_surface_fine,
    step_grain_field,
    step_grain,
    step_chip,
    step_mortar_colour,
    step_mortar_noise,
    step_mortar_specks,
    step_colour_patches,
    step_wet,
    step_spots,
    step_furrows,
    step_knots,
    step_stones_shaded,
    step_pits_shaded,
    step_bark_relief,
    step_bark_knots,
    step_brick_relief,
};

pub fn contains(comptime text: []const u8) bool {
    @setEvalBranchQuota(16384);
    for (templates) |template| {
        if (@import("std").mem.eql(u8, template, text)) return true;
    }
    return false;
}
