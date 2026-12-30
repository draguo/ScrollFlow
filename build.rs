use std::{env, process::Command};
fn main() {
    let dir = env::var("OUT_DIR").unwrap();
    for src in ["App", "Panel", "Eco"] {
        let file = format!("native/{src}.m");
        println!("cargo:rerun-if-changed={file}");
        let obj = format!("{dir}/{src}.o");
        assert!(Command::new("xcrun")
            .args([
                "clang",
                "-Os",
                "-fobjc-arc",
                "-fblocks",
                "-Wall",
                "-Wextra",
                "-Wno-unused-parameter",
                "-mmacosx-version-min=13.0",
                "-c",
                &file,
                "-o",
                &obj
            ])
            .status()
            .unwrap()
            .success());
        println!("cargo:rustc-link-arg={obj}");
    }
    println!("cargo:rerun-if-changed=native/Bridge.h");
    for name in [
        "AppKit",
        "Foundation",
        "CoreGraphics",
        "CoreFoundation",
        "ApplicationServices",
        "ServiceManagement",
    ] {
        println!("cargo:rustc-link-lib=framework={name}");
    }
    println!("cargo:rustc-link-lib=objc");
}
