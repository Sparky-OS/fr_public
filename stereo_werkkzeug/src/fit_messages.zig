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
};
