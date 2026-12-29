# coil-fmt, coil-doc, coil-lsp and coil-verify

The formatter, the documentation generator, the language server and the
contract prover of Coil. `coil fmt`, `coil doc`, `coil lsp` and `coil verify`
run them. They live here, apart from the compiler, so that a change to them
needs neither a build nor a release of coil.

- [`coil-fmt/`](coil-fmt): [docs/fmt.md](docs/fmt.md)
- [`coil-doc/`](coil-doc): [docs/coil-doc.md](docs/coil-doc.md)
- [`coil-lsp/`](coil-lsp): [docs/lsp.md](docs/lsp.md)
- [`coil-verify/`](coil-verify): coil-lang's
  [contracts.md](https://github.com/ardax-corp/coil-lang/blob/main/docs/internals/contracts.md).
  The compiler turns contracts into SMT queries and reads the proofs back
  (`compiler::verify`); the command, the solver and the report are here. Its
  tests need `z3`.

All are Rust and read Coil with the `parser` crate of
[coil-lang](https://github.com/ardax-corp/coil-lang), a git dependency on its
`main`. The language server and the prover also type-check, with the
`compiler` crate; the server's formatting and rewrites are `coil-fmt`'s
library. `Cargo.lock` holds the revision that builds and tests use.

```sh
cd tools
COIL=/path/to/coil cargo test   # one language server test builds a program
cargo clippy --all-targets -- -D warnings
cargo run -p coil-fmt -- --check ../src
```

**Syntax that is new in coil-lang.** `edge` release builds take coil-lang's
newest parser and compiler and fall back to the locked revision when that does
not compile, the language server and the prover each apart from the others. They run after each merge here and once a day, so syntax the
printer already handles needs no change. New nodes of the syntax tree need a
printing rule in `coil-fmt/src/layout.rs`: run `cargo update -p parser`, add
the rule and a test. Until a formatter that knows the syntax is out,
`coil-fmt --check --skip-unparsed` passes over the files it cannot read.

**Release.** `scripts/build_tools.sh` packs `coil-tools-<triple>.tar.gz` for
spool's release (`.github/workflows/edge.yml`), and `spool setup` and
`spool self-update` install it into `~/.coil/bin` beside coil.
