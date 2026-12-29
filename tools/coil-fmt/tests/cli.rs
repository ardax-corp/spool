//! Integration tests for `coil fmt`.

use std::path::PathBuf;
use std::process::Command;

fn coil_fmt() -> Command {
    Command::new(env!("CARGO_BIN_EXE_coil-fmt"))
}

fn scratch_dir(suffix: &str) -> PathBuf {
    let cwd = std::env::temp_dir().join(format!(
        "coil_fmt_{suffix}_{}",
        std::process::id()
    ));
    let _ = std::fs::remove_dir_all(&cwd);
    std::fs::create_dir_all(&cwd).expect("temp cwd");
    cwd
}

#[test]
fn fmt_rewrites_messy_file_in_place() {
    let cwd = scratch_dir("rewrite");
    let path = cwd.join("messy.coil");
    let messy = "fn  main ( ) { return  ; }\n";
    std::fs::write(&path, messy).expect("write");

    let out = coil_fmt()
        .args([path.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt");
    assert!(
        out.status.success(),
        "fmt failed: {}",
        String::from_utf8_lossy(&out.stderr)
    );

    let rewritten = std::fs::read_to_string(&path).expect("read");
    assert_ne!(rewritten, messy);
    assert!(
        rewritten.contains("fn main"),
        "expected formatted fn, got:\n{rewritten}"
    );

    let check = coil_fmt()
        .args(["--check", path.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt --check");
    assert!(
        check.status.success(),
        "already-formatted file should pass --check: {}",
        String::from_utf8_lossy(&check.stderr)
    );

    let _ = std::fs::remove_dir_all(&cwd);
}

#[test]
fn fmt_check_fails_when_reformat_needed() {
    let cwd = scratch_dir("check");
    let path = cwd.join("messy.coil");
    std::fs::write(&path, "fn  main ( ) { return  ; }\n").expect("write");
    let before = std::fs::read_to_string(&path).unwrap();

    let out = coil_fmt()
        .args(["--check", path.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt --check");
    assert!(
        !out.status.success(),
        "expected non-zero exit when reformat needed"
    );
    let err = String::from_utf8_lossy(&out.stderr);
    assert!(
        err.contains("would reformat") || err.contains("would be reformatted"),
        "stderr={err}"
    );
    let after = std::fs::read_to_string(&path).unwrap();
    assert_eq!(before, after, "--check must not rewrite");

    let _ = std::fs::remove_dir_all(&cwd);
}

#[test]
fn fmt_walks_directory() {
    let cwd = scratch_dir("dir");
    let nested = cwd.join("pkg");
    std::fs::create_dir_all(&nested).unwrap();
    let a = cwd.join("a.coil");
    let b = nested.join("b.coil");
    std::fs::write(&a, "fn  main ( ) { return  ; }\n").unwrap();
    std::fs::write(&b, "fn  g ( ) { return  ; }\n").unwrap();

    let out = coil_fmt()
        .args([cwd.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt dir");
    assert!(
        out.status.success(),
        "fmt dir failed: {}",
        String::from_utf8_lossy(&out.stderr)
    );
    assert!(std::fs::read_to_string(&a).unwrap().contains("fn main"));
    assert!(std::fs::read_to_string(&b).unwrap().contains("fn g"));

    let _ = std::fs::remove_dir_all(&cwd);
}

#[test]
fn fmt_preserves_comments_and_docs() {
    let cwd = scratch_dir("docs");
    let path = cwd.join("doc.coil");
    let src = "\
/// Adds one.
fn  add ( int x ) -> int {
    // body note
    return x + 1;
}
";
    std::fs::write(&path, src).expect("write");

    let out = coil_fmt()
        .args([path.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt");
    assert!(
        out.status.success(),
        "fmt failed: {}",
        String::from_utf8_lossy(&out.stderr)
    );

    let rewritten = std::fs::read_to_string(&path).expect("read");
    assert!(
        rewritten.contains("/// Adds one."),
        "docs lost:\n{rewritten}"
    );
    assert!(
        rewritten.contains("// body note"),
        "comment lost:\n{rewritten}"
    );

    let check = coil_fmt()
        .args(["--check", path.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt --check");
    assert!(
        check.status.success(),
        "formatted docs file should pass --check: {}",
        String::from_utf8_lossy(&check.stderr)
    );

    let _ = std::fs::remove_dir_all(&cwd);
}

/// Runs `coil fmt` on `src` and returns the rewritten text, asserting that a
/// second run changes nothing.
fn fmt_roundtrip(suffix: &str, src: &str) -> String {
    let cwd = scratch_dir(suffix);
    let path = cwd.join("case.coil");
    std::fs::write(&path, src).expect("write");
    let out = coil_fmt()
        .args([path.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt");
    assert!(
        out.status.success(),
        "fmt failed: {}",
        String::from_utf8_lossy(&out.stderr)
    );
    let rewritten = std::fs::read_to_string(&path).expect("read");
    let check = coil_fmt()
        .args(["--check", path.to_str().unwrap()])
        .output()
        .expect("spawn coil fmt --check");
    assert!(
        check.status.success(),
        "formatted output should pass --check:\n{rewritten}"
    );
    let _ = std::fs::remove_dir_all(&cwd);
    rewritten
}

/// A `//` comment between declarations of an `extern` block stays inside it
/// (coil-lang#2910).
#[test]
fn fmt_keeps_comments_inside_extern_block() {
    let src = "\
extern \"sum\" {
    // Before the first.
    fn sum(int a, int b) -> int;
    // Between.
    fn widen(int x) -> int;
    // After the last.
}

fn main() {}
";
    let out = fmt_roundtrip("extern_comments", src);
    assert_eq!(out, src, "extern block comments moved:\n{out}");
}

/// `///` before an `impl` is accepted as its docs and survives `coil fmt`.
#[test]
fn fmt_accepts_docs_before_impl() {
    let src = "\
class Point {
    x: int,
    y: int,
}

/// Inherent methods.
impl Point {
    pub fn sum() -> int {
        return self.x + self.y;
    }
}

trait Show {
    fn show(Point p) -> int {}
}

/// The trait instance.
impl Show for Point {
    pub fn show(Point p) -> int {
        return p.x;
    }
}

fn main() {}
";
    let out = fmt_roundtrip("impl_docs", src);
    assert_eq!(out, src, "impl docs lost:\n{out}");
}

/// The parser's own message reaches the user and the file stays as it was.
#[test]
fn a_file_that_does_not_parse_is_reported_and_left_alone() {
    let cwd = scratch_dir("pub-item");
    let path = cwd.join("pub_item.coil");
    let src = "pub const X = 1;\n\nfn main() {\n    println(X);\n}\n";
    std::fs::write(&path, src).expect("write");
    let out = coil_fmt().arg(&path).output().expect("spawn coil fmt");
    let err = String::from_utf8_lossy(&out.stderr);
    assert!(!out.status.success(), "fmt accepted it: {err}");
    assert!(err.contains("`pub` is not allowed on `const`"), "{err}");
    assert_eq!(std::fs::read_to_string(&path).unwrap(), src, "file untouched");

    let check = |flags: &[&str]| coil_fmt().arg("--check").args(flags).arg(&cwd).output().expect("spawn").status.code();
    assert_eq!(check(&[]), Some(1));
    assert_eq!(check(&["--skip-unparsed"]), Some(0));
    std::fs::write(cwd.join("messy.coil"), "fn  main ( ) { return  ; }\n").expect("write");
    assert_eq!(check(&["--skip-unparsed"]), Some(1), "the files that parse are still checked");
    let _ = std::fs::remove_dir_all(&cwd);
}

/// Exit code, stdout and stderr of `coil-fmt flags…` with `input` on stdin.
fn with_stdin(flags: &[&str], input: &str) -> (Option<i32>, String, String) {
    use std::io::Write;
    use std::process::Stdio;
    let mut child = coil_fmt()
        .args(flags)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .expect("spawn coil fmt");
    child.stdin.take().unwrap().write_all(input.as_bytes()).expect("write stdin");
    let out = child.wait_with_output().expect("wait");
    let text = |bytes| String::from_utf8(bytes).expect("utf-8");
    (out.status.code(), text(out.stdout), text(out.stderr))
}

#[test]
fn stdin_is_formatted_to_stdout() {
    assert_eq!(with_stdin(&["-"], "fn  main ( ) { }\n"), (Some(0), "fn main() {}\n".into(), String::new()));
    assert_eq!(with_stdin(&["--check", "-"], "fn  main ( ) { }\n").0, Some(1));
    assert_eq!(with_stdin(&["--check", "-"], "fn main() {}\n").0, Some(0));
    let (code, out, err) = with_stdin(&["-"], "fn main( {\n");
    assert_eq!((code, out.as_str()), (Some(1), ""));
    assert!(err.contains("<stdin>"), "{err}");
}

#[test]
fn suggest_lists_rewrites_with_their_ranges() {
    let (code, out, _) = with_stdin(&["--suggest"], LONGHAND);
    assert_eq!(code, Some(0));
    let found: serde_json::Value = serde_json::from_str(&out).expect("json");
    let one = found.as_array().unwrap().iter().find(|r| r["rule"] == "compound_assign").expect("compound_assign");
    let range = one["start"].as_u64().unwrap() as usize..one["end"].as_u64().unwrap() as usize;
    assert!(LONGHAND[range.clone()].starts_with("n = n + xs[i]"), "{one}");
    assert!(one["replacement"].as_str().unwrap().starts_with("n += xs[i]"), "{one}");
    assert_eq!(with_stdin(&["--suggest"], "fn main( {\n").1, "[]\n");
}

const LONGHAND: &str = "fn sum(Vec<int> xs) -> int {
    let n = 0;
    let i = 0;
    while i < xs.len() {
        n = n + xs[i];
        i = i + 1;
    }
    #[allow(rewrites)]
    {
        n = n + 1;
    }
    return n;
}
";

#[test]
fn fmt_fix_rewrites_and_plain_fmt_does_not() {
    let cwd = scratch_dir("fix");
    let path = cwd.join("a.coil");
    std::fs::write(&path, LONGHAND).expect("write");
    let fmt = |flags: &[&str]| {
        let out = coil_fmt().args(flags).arg(&path).output().expect("spawn coil fmt");
        (out.status.code(), String::from_utf8_lossy(&out.stderr).into_owned(), std::fs::read_to_string(&path).expect("read"))
    };

    assert_eq!(fmt(&["--check"]).0, Some(0), "layout alone is fine");
    assert_eq!(fmt(&[]).2, LONGHAND);

    let (code, listed, text) = fmt(&["--fix", "--check"]);
    assert_eq!((code, text.as_str()), (Some(1), LONGHAND));
    assert!(listed.contains(&format!("{}:5:9: ", path.display())) && listed.contains("(compound_assign)"), "{listed}");
    assert!(!listed.contains(":10:9: "), "an allowed block is left alone: {listed}");

    let (code, _, fixed) = fmt(&["--fix"]);
    assert_eq!(code, Some(0));
    assert!(fixed.contains("n += ") && !fixed.contains("while"), "{fixed}");
    assert!(fixed.contains("    #[allow(rewrites)]\n    {\n        n = n + 1;\n    }\n"), "{fixed}");
    assert_eq!(fmt(&["--fix", "--check"]).0, Some(0), "nothing is left to rewrite");
    let _ = std::fs::remove_dir_all(&cwd);
}
