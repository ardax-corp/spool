//! The builtin modules, primitive types and keywords, as the installed coil
//! describes them (`coil builtin-docs`), so the documentation is that of the
//! coil a project compiles with.

use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::OnceLock;

use serde::Deserialize;

#[derive(Deserialize, Debug)]
pub struct Builtins {
    pub modules: Vec<Module>,
    pub types: File,
    /// Markdown, one `## word` section per keyword.
    pub keywords: String,
}

#[derive(Deserialize, Debug)]
pub struct Module {
    pub path: String,
    /// Relative to the coil-lang repository.
    pub file: String,
    pub source: String,
    /// Declarations with empty bodies, written for their docs.
    pub stub: bool,
}

#[derive(Deserialize, Debug)]
pub struct File {
    pub file: String,
    pub source: String,
}

/// Asked once per run.
pub fn of_coil() -> Result<&'static Builtins, String> {
    static ASKED: OnceLock<Result<Builtins, String>> = OnceLock::new();
    ASKED.get_or_init(|| ask(&find_coil())).as_ref().map_err(Clone::clone)
}

fn ask(coil: &Path) -> Result<Builtins, String> {
    let shown = coil.display();
    let out = Command::new(coil)
        .arg("builtin-docs")
        .output()
        .map_err(|e| format!("the builtins' documentation comes from coil, and `{shown}` does not run: {e}\nset COIL to a coil binary, or document a coil-lang checkout with --builtins=DIR"))?;
    if !out.status.success() {
        return Err(format!("`{shown}` is too old to describe its builtins (`coil builtin-docs`): update it with `spool self-update`, or document a coil-lang checkout with --builtins=DIR"));
    }
    serde_json::from_slice(&out.stdout).map_err(|e| format!("`{shown} builtin-docs`: {e}"))
}

/// The coil that started this (`coil doc` says which), $COIL, the one beside
/// this program, or the one on PATH.
fn find_coil() -> PathBuf {
    for var in ["COIL_PARENT_EXE", "COIL"] {
        if let Some(path) = std::env::var_os(var).filter(|p| !p.is_empty()) {
            return path.into();
        }
    }
    let name = format!("coil{}", std::env::consts::EXE_SUFFIX);
    match std::env::current_exe().map(|exe| exe.with_file_name(&name)) {
        Ok(beside) if beside.is_file() => beside,
        _ => name.into(),
    }
}
