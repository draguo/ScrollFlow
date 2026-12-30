use std::{
    ffi::c_void,
    ptr::null_mut,
    sync::atomic::{AtomicPtr, Ordering::Relaxed},
};
type Ptr = *mut c_void;
const SCROLL: u32 = 22;
static PORT: AtomicPtr<c_void> = AtomicPtr::new(null_mut());
static SOURCE: AtomicPtr<c_void> = AtomicPtr::new(null_mut());
type Callback = unsafe extern "C" fn(Ptr, u32, Ptr, Ptr) -> Ptr;
extern "C" {
    fn CGEventTapCreate(
        location: u32,
        placement: u32,
        options: u32,
        mask: u64,
        cb: Callback,
        ctx: Ptr,
    ) -> Ptr;
    fn CGEventTapEnable(tap: Ptr, on: bool);
    fn CGEventTapIsEnabled(tap: Ptr) -> bool;
    fn CFMachPortIsValid(port: Ptr) -> u8;
    fn CFMachPortCreateRunLoopSource(alloc: Ptr, port: Ptr, order: isize) -> Ptr;
    fn CFMachPortInvalidate(port: Ptr);
    fn CFRunLoopGetMain() -> Ptr;
    fn CFRunLoopAddSource(rl: Ptr, src: Ptr, mode: Ptr);
    fn CFRunLoopRemoveSource(rl: Ptr, src: Ptr, mode: Ptr);
    static kCFRunLoopCommonModes: Ptr;
    fn CFRelease(obj: Ptr);
}

unsafe extern "C" fn receive(_: Ptr, kind: u32, event: Ptr, _: Ptr) -> Ptr {
    match kind {
        0xffff_fffe | 0xffff_ffff => {
            let tap = PORT.load(Relaxed);
            if !tap.is_null() && CFMachPortIsValid(tap) != 0 {
                CGEventTapEnable(tap, true);
            }
        }
        SCROLL if !event.is_null() => super::scroll::rewrite(event, super::OPTIONS.load(Relaxed)),
        _ => {}
    }
    event
}

// Called on the main thread after checking accessibility permission.
pub fn start() -> bool {
    unsafe {
        let old = PORT.load(Relaxed);
        if !old.is_null() && CFMachPortIsValid(old) != 0 {
            if !CGEventTapIsEnabled(old) {
                CGEventTapEnable(old, true);
            }
            if CGEventTapIsEnabled(old) {
                return true;
            }
        }
        stop();
        let port = CGEventTapCreate(1, 0, 0, 1u64 << SCROLL, receive, null_mut());
        if port.is_null() {
            return false;
        }
        PORT.store(port, Relaxed);
        let source = CFMachPortCreateRunLoopSource(null_mut(), port, 0);
        if source.is_null() {
            stop();
            return false;
        }
        SOURCE.store(source, Relaxed);
        CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        CGEventTapEnable(port, true);
        if !CGEventTapIsEnabled(port) {
            stop();
            return false;
        }
        true
    }
}
pub fn stop() {
    unsafe {
        let source = SOURCE.swap(null_mut(), Relaxed);
        let port = PORT.swap(null_mut(), Relaxed);
        if !source.is_null() {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
            CFRelease(source);
        }
        if !port.is_null() {
            CFMachPortInvalidate(port);
            CFRelease(port);
        }
    }
}
