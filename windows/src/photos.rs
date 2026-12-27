//! People's pictures. The brain serves them ("/avatars/…"); they're kept in the cache folder and drawn as
//! circles. `face` never waits: a picture that isn't here yet is noted, `wanted` hands the list to the
//! app, and the page is drawn again once they've come.

use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;

use slint::{Image, Rgba8Pixel, SharedPixelBuffer};

use crate::{Face, present, store};

#[derive(Default)]
struct Shelf {
    /// (picture, size in pixels) → the circle.
    ready: HashMap<(String, u32), Image>,
    wanted: HashSet<String>,
    /// Asked for once already (downloaded, or failed): not asked again until the app restarts.
    asked: HashSet<String>,
    scale: f32,
}

thread_local! {
    static SHELF: RefCell<Shelf> = RefCell::new(Shelf { scale: 1.0, ..Default::default() });
}

/// Where a picture is kept.
pub fn file(path: &str) -> Option<PathBuf> {
    store::cache_dir().map(|d| d.join("faces").join(present::picture_file(path)))
}

/// The screen's scale, so circles are drawn at real pixels (125 %, 150 % …).
pub fn set_scale(scale: f32) {
    SHELF.with(|s| {
        let mut s = s.borrow_mut();
        if (s.scale - scale).abs() > 0.01 && scale > 0.0 {
            s.scale = scale;
            s.ready.clear();
        }
    });
}

/// The pictures that were asked for and aren't on this PC yet (each is handed out once).
pub fn wanted() -> Vec<String> {
    SHELF.with(|s| {
        let mut s = s.borrow_mut();
        let list: Vec<String> = s.wanted.drain().collect();
        s.asked.extend(list.iter().cloned());
        list
    })
}

/// Someone's face at `size` logical pixels.
pub fn face(label: &str, photo: Option<&str>, group: bool, size: u32) -> Face {
    let circle = photo.filter(|p| p.starts_with('/')).and_then(|p| picture(p, size));
    Face {
        initials: present::initials(label).into(),
        group,
        has_photo: circle.is_some(),
        photo: circle.unwrap_or_default(),
    }
}

fn picture(path: &str, size: u32) -> Option<Image> {
    SHELF.with(|shelf| {
        let px = (size as f32 * shelf.borrow().scale).round().max(1.0) as u32;
        let key = (path.to_string(), px);
        if let Some(i) = shelf.borrow().ready.get(&key) {
            return Some(i.clone());
        }
        let on_disk = file(path).filter(|f| f.exists());
        let Some(f) = on_disk else {
            let mut s = shelf.borrow_mut();
            if !s.asked.contains(path) {
                s.wanted.insert(path.to_string());
            }
            return None;
        };
        let whole = Image::load_from_path(&f).ok()?.to_rgba8()?;
        let done = Image::from_rgba8_premultiplied(circle(&whole, px)?);
        shelf.borrow_mut().ready.insert(key, done.clone());
        Some(done)
    })
}

/// The middle square of `src`, averaged down to `px` and cut to a smooth-edged circle. (The software
/// renderer can't clip to round corners.)
fn circle(src: &SharedPixelBuffer<Rgba8Pixel>, px: u32) -> Option<SharedPixelBuffer<Rgba8Pixel>> {
    let (w, h) = (src.width(), src.height());
    let side = w.min(h);
    if side == 0 || px == 0 {
        return None;
    }
    let (left, top) = ((w - side) / 2, (h - side) / 2);
    let from = src.as_slice();
    let mut out = SharedPixelBuffer::<Rgba8Pixel>::new(px, px);
    let r = px as f32 / 2.0;
    let edge = |i: u32| (i as u64 * side as u64 / px as u64) as u32;
    for (i, p) in out.make_mut_slice().iter_mut().enumerate() {
        let (x, y) = (i as u32 % px, i as u32 / px);
        let (x0, x1) = (edge(x), edge(x + 1).max(edge(x) + 1).min(side));
        let (y0, y1) = (edge(y), edge(y + 1).max(edge(y) + 1).min(side));
        let mut sum = [0u32; 3];
        for sy in y0..y1 {
            for sx in x0..x1 {
                let c = from[((top + sy) * w + left + sx) as usize];
                sum[0] += c.r as u32;
                sum[1] += c.g as u32;
                sum[2] += c.b as u32;
            }
        }
        let n = ((x1 - x0) * (y1 - y0)).max(1);
        let away = ((x as f32 + 0.5 - r).powi(2) + (y as f32 + 0.5 - r).powi(2)).sqrt();
        let a = (r - away + 0.5).clamp(0.0, 1.0);
        let ch = |v: u32| ((v / n) as f32 * a).round() as u8;
        *p = Rgba8Pixel { r: ch(sum[0]), g: ch(sum[1]), b: ch(sum[2]), a: (a * 255.0).round() as u8 };
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_circle_from_the_middle_of_a_wide_picture() {
        // left third red, middle blue, right red: only the middle square is kept
        let mut src = SharedPixelBuffer::<Rgba8Pixel>::new(90, 30);
        for (i, p) in src.make_mut_slice().iter_mut().enumerate() {
            let x = i % 90;
            *p = if (30..60).contains(&x) { Rgba8Pixel { r: 0, g: 0, b: 200, a: 255 } } else { Rgba8Pixel { r: 200, g: 0, b: 0, a: 255 } };
        }
        let c = circle(&src, 20).unwrap();
        let at = |x: usize, y: usize| c.as_slice()[y * 20 + x];
        assert_eq!((at(10, 10).r, at(10, 10).b, at(10, 10).a), (0, 200, 255));
        assert_eq!(at(0, 0).a, 0, "corners are clear");
        assert!(c.as_slice().iter().all(|p| p.r == 0), "nothing from the sides");
        assert!(circle(&SharedPixelBuffer::new(0, 0), 20).is_none());
    }

    #[test]
    fn a_missing_picture_is_asked_for_once() {
        let f = face("Dr. Lee's office", Some("/avatars/never-there.jpg?v=1"), false, 32);
        assert!(!f.has_photo);
        assert_eq!(f.initials, "DL");
        assert!(wanted().contains(&"/avatars/never-there.jpg?v=1".to_string()));
        face("Dr. Lee's office", Some("/avatars/never-there.jpg?v=1"), false, 32);
        assert!(wanted().is_empty());
        // not something the brain serves: never fetched
        face("Sarah", Some("https://example.com/x.jpg"), false, 32);
        assert!(wanted().is_empty());
    }
}
