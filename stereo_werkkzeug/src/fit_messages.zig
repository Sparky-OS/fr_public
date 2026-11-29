//! Fit adapter refusal templates. The core's catalogue reader lists these with the drawing messages.

pub const band = "--band {s}: a part of the picture, 0 to 0.25";
pub const glyphs = "--glyphs {s}: glyph seeds are placed by none (no glyph is looked for) or by fitter (the fitter places them by itself)";
pub const jobs = "--jobs {s}: 1 to {d} tiles are fitted at a time";
pub const layer_step = "--layers names kept step {d} of the one-procedure fit, which kept steps 0 to {d}";
pub const layer_count = "--layers {s}: a Stack lays two to four results";
pub const layer_kind = "--layers {s}: each layer is 1, 1@STEP, 4, 4x2, 2x4 or 16";
pub const mask = "--mask {s}: a layer is laid by alpha, height, dark or light";
pub const two_counts = "--procedures and --layers are two ways to say the same thing; name the counts in --layers";
pub const procedures = "--procedures {s}: a picture gets 1, 4, 4x2, 2x4 or 16 procedures";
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
pub const rung_readout = "step {d}: {d} operators, {d} bytes — {s}";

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

pub const templates = [_][]const u8{
    band,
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
};

pub fn contains(comptime text: []const u8) bool {
    @setEvalBranchQuota(16384);
    for (templates) |template| {
        if (@import("std").mem.eql(u8, template, text)) return true;
    }
    return false;
}
