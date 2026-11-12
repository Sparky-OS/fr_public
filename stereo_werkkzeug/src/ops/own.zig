//! This tree's own modern operators, beside the fitter's (fitter/pixels/ops): what a person expects in a material
//! tool today and neither werkkzeug3 nor the fitter's set has. Each in its own file, in the fitter's shape (a
//! version word first, a parameter table, a margin, a pure function of the place), so one table holds them all.
//! A new operator is added at the end: an operator's class id is its place in the list.
//! Licence: BSD 2-clause, see LICENSE.txt.
pub const blend = @import("blend.zig");
pub const levels = @import("levels.zig");
pub const warp = @import("warp.zig");
pub const slopeblur = @import("slopeblur.zig");
pub const colormatrix = @import("colormatrix.zig");

pub const list = .{ blend, levels, warp, slopeblur, colormatrix };
