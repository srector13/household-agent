//! The cards both Lists and People are made of (drawn by ui/blocks.slint).

use slint::{ModelRc, VecModel};

use crate::{Block, Line};

pub fn card(lines: Vec<Line>) -> Block {
    Block { lines: ModelRc::new(VecModel::from(lines)), ..Default::default() }
}

/// "Completed 2 ⌄": opens and closes what's under it.
pub fn fold(id: &str, title: &str, count: usize, open: bool) -> Line {
    Line { kind: "fold".into(), id: id.into(), title: title.into(), detail: count.to_string().into(), done: open, ..Default::default() }
}

/// "+ Add idea", "Show all 9".
pub fn link(id: &str, title: impl Into<String>, glyph: &str) -> Line {
    Line { kind: "link".into(), id: id.into(), title: title.into().into(), glyph: glyph.into(), ..Default::default() }
}
