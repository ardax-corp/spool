# coil-fmt and coil-doc

The formatter and the documentation generator of Coil. `coil fmt` and
`coil doc` run them. They live here, apart from the compiler, so that a change
to them needs neither a build nor a release of coil.

- [`coil-fmt/`](coil-fmt): [docs/fmt.md](docs/fmt.md)
- [`coil-doc/`](coil-doc): [docs/coil-doc.md](docs/coil-doc.md)

Both are Rust and read Coil with the `parser` crate of
[coil-lang](https://github.com/ardax-corp/coil-lang), a git dependency on its
`main`. `Cargo.lock` holds the revision that builds and tests use.

```sh
cd tools
cargo test
cargo clippy --all-targets -- -D warnings
cargo run -p coil-fmt -- --check ../src
```

**Syntax that is new in coil-lang.** `edge` release builds take coil-lang's
newest parser and fall back to the locked revision when that does not
compile. They run after each merge here and once a day, so syntax the
printer already handles needs no change. New nodes of the syntax tree need a
printing rule in `coil-fmt/src/layout.rs`: run `cargo update -p parser`, add
the rule and a test. Until a formatter that knows the syntax is out,
`coil-fmt --check --skip-unparsed` passes over the files it cannot read.

**Release.** `scripts/build_tools.sh` packs `coil-tools-<triple>.tar.gz` for
spool's release (`.github/workflows/edge.yml`), and `spool setup` and
`spool self-update` install it into `~/.coil/bin` beside coil.
