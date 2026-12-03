// OS/2 port: the original only checks for rustc >= 1.61 via `rustc --version`,
// which mrustc cannot answer. mrustc targets Rust 1.90, so skip the check.
fn main() {
    println!("cargo:rerun-if-changed=build.rs");
}
