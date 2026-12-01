//! Keylux VN application icon and logo drawn procedurally as RGBA.
//!
//! Shared across the window/taskbar, system tray, About dialog, Windows
//! executable resource, and installer icon so branding stays consistent and
//! never depends on external runtime files.

/// Default RGBA icon (64x64) for the application window and About preview.
#[allow(dead_code)]
pub fn icon_rgba() -> (Vec<u8>, u32, u32) {
    icon_rgba_sized(64)
}

/// Render the Keylux VN icon at `size x size` pixels.
pub fn icon_rgba_sized(size: u32) -> (Vec<u8>, u32, u32) {
    let n = size.max(16) as usize;
    let mut rgba = vec![0u8; n * n * 4];
    let s = n as f32;

    let blend = |rgba: &mut [u8], x: usize, y: usize, c: [u8; 4]| {
        if x >= n || y >= n || c[3] == 0 {
            return;
        }
        let i = (y * n + x) * 4;
        let a = c[3] as f32 / 255.0;
        let inv = 1.0 - a;
        rgba[i] = (c[0] as f32 * a + rgba[i] as f32 * inv).round() as u8;
        rgba[i + 1] = (c[1] as f32 * a + rgba[i + 1] as f32 * inv).round() as u8;
        rgba[i + 2] = (c[2] as f32 * a + rgba[i + 2] as f32 * inv).round() as u8;
        rgba[i + 3] = (c[3] as f32 + rgba[i + 3] as f32 * inv).round().min(255.0) as u8;
    };

    // Rounded keyboard chassis with subtle RGB-cyan border glow.
    let x0 = s * 0.06;
    let y0 = s * 0.16;
    let x1 = s * 0.94;
    let y1 = s * 0.84;
    let radius = s * 0.14;
    let border = (s * 0.045).max(1.2);

    for y in 0..n {
        for x in 0..n {
            let px = x as f32 + 0.5;
            let py = y as f32 + 0.5;
            let dist = rounded_box_sdf(px, py, x0, y0, x1, y1, radius);
            if dist <= 0.6 {
                let aa = (0.6 - dist).clamp(0.0, 1.0);
                let t = ((px - x0) / (x1 - x0)).clamp(0.0, 1.0);
                let base = if dist > -border {
                    // Glowing cyan-to-violet edge ring
                    let r = (36.0 + 115.0 * t).round() as u8;
                    let g = (198.0 - 80.0 * t).round() as u8;
                    let b = (255.0 - 15.0 * t).round() as u8;
                    [r, g, b, (255.0 * aa) as u8]
                } else {
                    // Deep slate chassis fill with subtle vertical shading
                    let vy = ((py - y0) / (y1 - y0)).clamp(0.0, 1.0);
                    let r = (22.0 + 8.0 * (1.0 - vy)).round() as u8;
                    let g = (26.0 + 9.0 * (1.0 - vy)).round() as u8;
                    let b = (38.0 + 12.0 * (1.0 - vy)).round() as u8;
                    [r, g, b, (255.0 * aa) as u8]
                };
                blend(&mut rgba, x, y, base);
            }
        }
    }

    // Three rows of lit RGB keycaps; bottom row features a wide spacebar.
    let key_rows = [0.27_f32, 0.45_f32, 0.63_f32];
    let key_h = s * 0.125;
    let key_r = (s * 0.025).max(0.8);

    for (row_idx, row_y_frac) in key_rows.iter().enumerate() {
        let ky0 = s * row_y_frac;
        let ky1 = ky0 + key_h;
        let cols: &[(f32, f32)] = if row_idx < 2 {
            &[
                (0.14, 0.27),
                (0.30, 0.43),
                (0.46, 0.59),
                (0.62, 0.75),
                (0.78, 0.88),
            ]
        } else {
            &[(0.14, 0.27), (0.30, 0.68), (0.71, 0.88)]
        };

        for (col_idx, (fx0, fx1)) in cols.iter().enumerate() {
            let kx0 = s * fx0;
            let kx1 = s * fx1;
            let hue = ((fx0 + fx1) * 0.45 + row_idx as f32 * 0.08 + col_idx as f32 * 0.03) % 1.0;
            let rgb = hsv_bytes(hue);
            draw_rounded_rect(
                &mut rgba,
                n,
                RoundedRect {
                    x0: kx0,
                    y0: ky0,
                    x1: kx1,
                    y1: ky1,
                    radius: key_r,
                },
                [rgb[0], rgb[1], rgb[2], 255],
                &blend,
            );
        }
    }

    // VN emblem badge at top-right corner (crimson circle + gold star).
    let cx = s * 0.83;
    let cy = s * 0.20;
    let br = (s * 0.145).max(3.5);
    let star_r = br * 0.58;
    for y in 0..n {
        for x in 0..n {
            let px = x as f32 + 0.5;
            let py = y as f32 + 0.5;
            let d = ((px - cx).powi(2) + (py - cy).powi(2)).sqrt();
            if d <= br + 0.6 {
                let aa = (br + 0.6 - d).clamp(0.0, 1.0);
                if d > br - (s * 0.022).max(0.8) {
                    // Subtle dark-white outline to separate badge from keys
                    blend(&mut rgba, x, y, [245, 248, 255, (230.0 * aa) as u8]);
                } else if in_five_point_star(px - cx, py - cy, star_r) {
                    blend(&mut rgba, x, y, [255, 212, 0, (255.0 * aa) as u8]);
                } else {
                    blend(&mut rgba, x, y, [218, 37, 29, (255.0 * aa) as u8]);
                }
            }
        }
    }

    (rgba, n as u32, n as u32)
}

struct RoundedRect {
    x0: f32,
    y0: f32,
    x1: f32,
    y1: f32,
    radius: f32,
}

fn draw_rounded_rect(
    rgba: &mut [u8],
    n: usize,
    rect: RoundedRect,
    color: [u8; 4],
    blend: &impl Fn(&mut [u8], usize, usize, [u8; 4]),
) {
    let min_x = (rect.x0.floor() as isize - 1).max(0) as usize;
    let max_x = ((rect.x1.ceil() as isize + 1).min(n as isize)) as usize;
    let min_y = (rect.y0.floor() as isize - 1).max(0) as usize;
    let max_y = ((rect.y1.ceil() as isize + 1).min(n as isize)) as usize;
    for y in min_y..max_y {
        for x in min_x..max_x {
            let d = rounded_box_sdf(
                x as f32 + 0.5,
                y as f32 + 0.5,
                rect.x0,
                rect.y0,
                rect.x1,
                rect.y1,
                rect.radius,
            );
            if d <= 0.5 {
                let aa = (0.5 - d).clamp(0.0, 1.0);
                blend(
                    rgba,
                    x,
                    y,
                    [
                        color[0],
                        color[1],
                        color[2],
                        (color[3] as f32 * aa).round() as u8,
                    ],
                );
            }
        }
    }
}

fn rounded_box_sdf(px: f32, py: f32, x0: f32, y0: f32, x1: f32, y1: f32, r: f32) -> f32 {
    let cx = (x0 + x1) * 0.5;
    let cy = (y0 + y1) * 0.5;
    let hx = ((x1 - x0) * 0.5 - r).max(0.0);
    let hy = ((y1 - y0) * 0.5 - r).max(0.0);
    let dx = (px - cx).abs() - hx;
    let dy = (py - cy).abs() - hy;
    dx.max(0.0).hypot(dy.max(0.0)) + dx.max(dy).min(0.0) - r
}

fn in_five_point_star(dx: f32, dy: f32, outer_r: f32) -> bool {
    let inner_r = outer_r * 0.382;
    let mut verts = [(0.0_f32, 0.0_f32); 10];
    for (i, vert) in verts.iter_mut().enumerate() {
        let angle = -std::f32::consts::FRAC_PI_2 + i as f32 * std::f32::consts::PI / 5.0;
        let r = if i % 2 == 0 { outer_r } else { inner_r };
        *vert = (r * angle.cos(), r * angle.sin());
    }
    let mut inside = false;
    let mut j = verts.len() - 1;
    for i in 0..verts.len() {
        let (xi, yi) = verts[i];
        let (xj, yj) = verts[j];
        let intersects =
            ((yi > dy) != (yj > dy)) && (dx < (xj - xi) * (dy - yi) / ((yj - yi) + 1e-6) + xi);
        if intersects {
            inside = !inside;
        }
        j = i;
    }
    inside
}

fn hsv_bytes(h: f32) -> [u8; 3] {
    let i = (h * 6.0).floor();
    let f = h * 6.0 - i;
    let (q, t) = (1.0 - f, f);
    let (r, g, b) = match i as i32 % 6 {
        0 => (1.0, t, 0.0),
        1 => (q, 1.0, 0.0),
        2 => (0.0, 1.0, t),
        3 => (0.0, q, 1.0),
        4 => (t, 0.0, 1.0),
        _ => (1.0, 0.0, q),
    };
    [(r * 255.0) as u8, (g * 255.0) as u8, (b * 255.0) as u8]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hues_span_the_wheel() {
        assert_eq!(hsv_bytes(0.0), [255, 0, 0]);
        assert_eq!(hsv_bytes(1.0 / 3.0)[1], 255, "a third of the way is green");
    }

    #[test]
    fn icon_buffers_match_expected_dimensions() {
        for size in [32, 64, 128] {
            let (rgba, w, h) = icon_rgba_sized(size);
            assert_eq!((w, h), (size, size));
            assert_eq!(rgba.len(), (size * size * 4) as usize);
        }
    }
}
