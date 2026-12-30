use super::{DEFAULT, ENABLED, FIXED, HORIZONTAL, MOUSE, PAD, STEP_MASK, VERTICAL};
use std::{ffi::c_void, ptr::null_mut};
type Event = *mut c_void;
extern "C" {
    fn CGEventGetIntegerValueField(event: Event, field: u32) -> i64;
    fn CGEventSetIntegerValueField(event: Event, field: u32, value: i64);
    fn CGEventCreateScrollWheelEvent2(
        source: Event,
        units: u32,
        count: u32,
        y: i32,
        x: i32,
        z: i32,
    ) -> Event;
    fn CFRelease(obj: Event);
}
// Field numbers are from CGEventTypes.h. Some wheel drivers produce
// continuous events, so use the conservative trackpad policy for those.
const CONTINUOUS: u32 = 88;
const PHASE: u32 = 99;
const MOMENTUM: u32 = 123;
const Y: [u32; 3] = [11, 93, 96];
const X: [u32; 3] = [12, 94, 97];
#[inline]
unsafe fn read(event: Event, keys: [u32; 3]) -> [i64; 3] {
    keys.map(|key| CGEventGetIntegerValueField(event, key))
}
fn adjusted(d: [i64; 3], step: i64) -> [i64; 3] {
    if step == 0 {
        return d.map(i64::saturating_neg);
    }
    let sign = d.into_iter().find(|&v| v != 0).unwrap_or(0).signum();
    let lines = -sign * step;
    [lines, lines << 16, lines * 10]
}
#[inline]
unsafe fn axis(event: Event, keys: [u32; 3], step: i64) {
    // Writing the integer delta may regenerate the other two fields.
    // Snapshot the entire axis before writing line -> fixed -> pixel.
    let d = read(event, keys);
    if d == [0; 3] {
        return;
    }
    let output = adjusted(d, step);
    for (key, value) in keys.into_iter().zip(output) {
        CGEventSetIntegerValueField(event, key, value);
    }
}
pub unsafe fn rewrite(event: Event, flags: u32) {
    if flags & ENABLED == 0 {
        return;
    }
    let smooth = [CONTINUOUS, PHASE, MOMENTUM]
        .iter()
        .any(|&f| CGEventGetIntegerValueField(event, f) != 0);
    if flags & (if smooth { PAD } else { MOUSE }) == 0 {
        return;
    }
    let step = if !smooth && flags & FIXED != 0 {
        ((flags & STEP_MASK) >> 8) as i64
    } else {
        0
    };
    if flags & VERTICAL != 0 {
        axis(event, Y, step);
    }
    if flags & HORIZONTAL != 0 {
        axis(event, X, step);
    }
}

// Offline workload: real CoreGraphics objects, never posted to the desktop.
#[no_mangle]
pub extern "C" fn stress_events() -> u64 {
    unsafe {
        let wheel = CGEventCreateScrollWheelEvent2(null_mut(), 1, 2, 1, -1, 0);
        let smooth = CGEventCreateScrollWheelEvent2(null_mut(), 0, 2, 30, 8, 0);
        if wheel.is_null() || smooth.is_null() {
            if !wheel.is_null() {
                CFRelease(wheel);
            }
            if !smooth.is_null() {
                CFRelease(smooth);
            }
            return 0;
        }
        let before = read(smooth, Y);
        let mut good = 0;
        for i in 0..50000 {
            rewrite(wheel, DEFAULT);
            rewrite(smooth, DEFAULT);
            let y = if i % 2 == 0 { -2 } else { 2 };
            if read(wheel, Y) == [y, y << 16, y * 10]
                && read(wheel, X) == [-y, (-y) << 16, -y * 10]
                && read(smooth, Y) == before
            {
                good += 2;
            }
        }
        CFRelease(wheel);
        CFRelease(smooth);
        good
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    fn with_event(f: impl FnOnce(Event)) {
        unsafe {
            let e = CGEventCreateScrollWheelEvent2(null_mut(), 1, 2, 3, -4, 0);
            assert!(!e.is_null());
            f(e);
            CFRelease(e)
        }
    }
    #[test]
    fn fixed_sign() {
        assert_eq!(adjusted([4, 0, 0], 2), [-2, -131072, -20]);
        assert_eq!(adjusted([0, -400, 0], 2), [2, 131072, 20]);
    }
    #[test]
    fn idle_axis() {
        assert_eq!(adjusted([0; 3], 2), [0; 3]);
    }
    #[test]
    fn preserves_acceleration() {
        with_event(|e| unsafe {
            CGEventSetIntegerValueField(e, 93, 123456);
            CGEventSetIntegerValueField(e, 96, 71);
            let orig = read(e, Y);
            rewrite(e, DEFAULT & !FIXED);
            assert_eq!(read(e, Y), orig.map(|d| -d));
        });
    }
    #[test]
    fn only_horizontal() {
        with_event(|e| unsafe {
            let y = read(e, Y);
            rewrite(e, DEFAULT & !VERTICAL);
            assert_eq!(read(e, Y), y);
            assert_eq!(read(e, X), [2, 131072, 20]);
        });
    }
    #[test]
    fn only_vertical() {
        with_event(|e| unsafe {
            let x = read(e, X);
            rewrite(e, DEFAULT & !HORIZONTAL);
            assert_eq!(read(e, X), x);
            assert_eq!(read(e, Y), [-2, -131072, -20]);
        });
    }
    #[test]
    fn trackpad_no_step() {
        with_event(|e| unsafe {
            CGEventSetIntegerValueField(e, CONTINUOUS, 1);
            let y = read(e, Y);
            rewrite(e, DEFAULT);
            assert_eq!(read(e, Y), y);
            rewrite(e, DEFAULT | PAD);
            assert_eq!(read(e, Y), y.map(|d| -d));
        });
    }
    #[test]
    fn momentum_protected() {
        with_event(|e| unsafe {
            CGEventSetIntegerValueField(e, MOMENTUM, 1);
            let y = read(e, Y);
            rewrite(e, DEFAULT);
            assert_eq!(read(e, Y), y);
        });
    }
    #[test]
    fn disabled_mouse() {
        with_event(|e| unsafe {
            let x = read(e, X);
            rewrite(e, DEFAULT & !MOUSE);
            assert_eq!(read(e, X), x);
        });
    }
    #[test]
    fn offline_stress() {
        assert_eq!(stress_events(), 100000);
    }
}
