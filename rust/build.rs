//! Finds `libmerit.a`, or builds it with the Ada tools.

use std::env;
use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::process::Command;

/// The directory of a `libmerit.a` that exists. The CMake build sets it.
const LIBRARY_DIR_VARIABLE: &str = "MERIT_LIB_DIR";

fn main() {
    println!("cargo::rerun-if-env-changed={LIBRARY_DIR_VARIABLE}");
    let library_dir = match env::var_os(LIBRARY_DIR_VARIABLE) {
        Some(dir) => existing_library(PathBuf::from(dir)),
        None => build_library(),
    };
    println!("cargo::rustc-link-search=native={}", library_dir.display());
    println!("cargo::rustc-link-lib=static=merit");
}

fn existing_library(dir: PathBuf) -> PathBuf {
    let library = dir.join("libmerit.a");
    assert!(library.is_file(), "{LIBRARY_DIR_VARIABLE} is set, but {} does not exist", library.display());
    println!("cargo::rerun-if-changed={}", library.display());
    dir
}

fn build_library() -> PathBuf {
    let crate_dir = PathBuf::from(env::var_os("CARGO_MANIFEST_DIR").expect("Cargo sets this variable"));
    let build_dir = PathBuf::from(env::var_os("OUT_DIR").expect("Cargo sets this variable"));
    let repository = crate_dir.parent().expect("the crate is in the merit repository");
    for source in ["src", "c_api", "gpr", "merit.gpr", "merit.adc"] {
        println!("cargo::rerun-if-changed={}", repository.join(source).display());
    }
    println!("cargo::rerun-if-env-changed=PATH");

    let status = Command::new("gprbuild")
        .env("PATH", path_with_ada_tools())
        .args(["-q", "-p", "-P"])
        .arg(repository.join("merit.gpr"))
        .arg("-aP")
        .arg(repository.join("gpr"))
        .arg(format!("-XMERIT_BUILD_DIR={}", build_dir.display()))
        .status();
    match status {
        Ok(status) => assert!(status.success(), "gprbuild failed: {status}"),
        Err(error) => panic!(
            "cannot start gprbuild: {error}. Install the Ada tools (docs/development.md), or set {LIBRARY_DIR_VARIABLE}"
        ),
    }
    build_dir.join("lib")
}

/// Alire installs the tools in `~/.alire/bin`. Only gprbuild gets this path, because the directory also contains a `gcc`.
fn path_with_ada_tools() -> OsString {
    let alire = env::var_os("HOME").map(|home| Path::new(&home).join(".alire/bin"));
    let path = env::var_os("PATH").unwrap_or_default();
    env::join_paths(alire.into_iter().chain(env::split_paths(&path))).expect("the parts come from a valid PATH")
}
