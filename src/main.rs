//! Rust owns settings validation, event transformation, and the lifetime of the
//! session event tap. The Cocoa bridge runs on the main thread in both modes.
mod scroll;
mod tap;
use std::sync::atomic::{AtomicU32, Ordering};

const ENABLED: u32 = 1;
const MOUSE: u32 = 2;
const PAD: u32 = 4;
const VERTICAL: u32 = 8;
const HORIZONTAL: u32 = 16;
const FIXED: u32 = 32;
const HIDE: u32 = 64;
const STEP_MASK: u32 = 31 << 8;
const DEFAULT: u32 = ENABLED | MOUSE | VERTICAL | HORIZONTAL | FIXED | (2 << 8);
const RESET: u32 = 1 << 24;
const BLOCKED: u32 = (1 << 18) | (1 << 22);
static OPTIONS: AtomicU32 = AtomicU32::new(0);

#[no_mangle]
pub extern "C" fn prefs_update(current: u32, action: u32) -> u32 {
    if action == RESET {
        return DEFAULT;
    }
    let mut cfg = current & (127 | STEP_MASK);
    if action.is_power_of_two() && action <= HIDE {
        cfg ^= action;
    }
    if action & STEP_MASK != 0 {
        cfg = (cfg & !STEP_MASK) | (action & STEP_MASK);
    }
    let step = (cfg >> 8).clamp(1, 20);
    (cfg & 127) | (step << 8)
}

// The delegate and the tap callback share the main CFRunLoop. No locks,
// allocation, system preference queries or IPC in the scroll callback.
#[no_mangle]
pub extern "C" fn engine_apply(state: u32) -> u32 {
    OPTIONS.store(state, Ordering::Relaxed);
    if state & ENABLED == 0 || state & BLOCKED != 0 {
        tap::stop();
        return 0;
    }
    if tap::start() {
        1 << 20
    } else {
        1 << 19
    }
}
#[no_mangle]
pub extern "C" fn engine_stop() {
    tap::stop();
}

extern "C" {
    fn run_app(mode: i32);
}
fn main() {
    let mode = match std::env::args().nth(1).as_deref() {
        Some("--eco") => 4,
        Some("--eco-benchmark") => 5,
        Some("--panel") => 1,
        Some("--benchmark") => 2,
        Some("--demo-panel") => 3,
        _ => 0,
    };
    unsafe { run_app(mode) }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn initial() {
        assert_eq!(prefs_update(0, RESET), 0x23b);
    }
    #[test]
    fn flags_do_not_leak() {
        assert_eq!(prefs_update(DEFAULT | (1 << 20), PAD), DEFAULT | PAD);
    }
    #[test]
    fn bounds() {
        assert_eq!(prefs_update(0, 0) >> 8, 1);
        assert_eq!(prefs_update(DEFAULT, 31 << 8) >> 8, 20);
    }
    #[test]
    fn pause_resume() {
        assert_eq!(
            prefs_update(prefs_update(DEFAULT, ENABLED), ENABLED),
            DEFAULT
        );
    }
    #[test]
    fn blocked() {
        for flag in [1 << 18, 1 << 22] {
            assert_eq!(engine_apply(DEFAULT | flag), 0);
        }
    }
}
