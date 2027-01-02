# coil-fmt, coil-doc, coil-lsp and coil-verify

The formatter, the documentation generator, the language server and the
contract prover of Coil. `coil fmt`, `coil doc`, `coil lsp` and `coil verify`
run them. They live here, apart from the compiler, so that a change to them
needs neither a build nor a release of coil.

- [`coil-fmt/`](coil-fmt): [docs/fmt.md](docs/fmt.md)
- [`coil-doc/`](coil-doc): [docs/coil-doc.md](docs/coil-doc.md)
- [`coil-lsp/`](coil-lsp): [docs/lsp.md](docs/lsp.md)
- [`coil-verify/`](coil-verify): [docs/verify.md](docs/verify.md) and coil-lang's
  [contracts.md](https://github.com/ardax-corp/coil-lang/blob/main/docs/internals/contracts.md).
  The compiler turns contracts into SMT queries and reads the proofs back
  (`compiler::verify`); the command, the solver and the report are here. Its
  tests need `z3`.

They are moving from Rust to Coil, one after the other, the formatter first:

- [`fmt/`](fmt): `coil-fmt` in Coil, a package that spool builds and tests. It
  lays code out as the Rust one does, but for what
  [docs/fmt.md](docs/fmt.md#the-formatter-in-coil) lists. Releases hold
  this one.
- [`doc/`](doc): `coil-doc` in Coil. It writes the same pages;
  [docs/coil-doc.md](docs/coil-doc.md#the-generator-in-coil) lists the
  differences. Its `themes/` are a copy of `coil-doc/themes`: change both.
  Releases hold this one.
- [`lsp/`](lsp): `coil-lsp` in Coil, on the compiler of coil-lang's
  `self-hosted/`. It does what the Rust one does and more;
  [docs/lsp.md](docs/lsp.md#the-server-in-coil) lists the differences. Releases
  still hold the Rust one.
- [`verify/`](verify): `coil-verify` in Coil, on the same compiler.
  [docs/verify.md](docs/verify.md#the-prover-in-coil) lists the differences. Its
  tests need `z3`. Releases still hold the Rust one.

The ones in Rust read Coil with the `parser` crate of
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

The tools in Coil read it with the parser of coil-lang's `self-hosted/`, and the
server and the prover check it with the compiler there, which
`scripts/fetch_syntax.sh` gets at the revision it names:

```sh
scripts/fetch_syntax.sh
cd tools/fmt
spool install --locked
spool test
spool build                     # target/coil-fmt
target/coil-fmt --fix --check main.coil src tests tools
```

`tools/doc`, `tools/lsp` and `tools/verify` are built and tested the same way.

**Syntax that is new in coil-lang.** The formatter and the generator of a release read
Coil with coil-lang at the revision in `scripts/fetch_syntax.sh`: set a newer one there.
New nodes of the syntax tree need a printing rule in `fmt/src`, and in
`coil-fmt/src/layout.rs` while the Rust language server formats with that, each with a
test. Until a formatter that knows the syntax is out, `coil-fmt --check --skip-unparsed`
passes over the files it cannot read.

`edge` builds of the language server and the prover take coil-lang's newest compiler and
fall back to the locked revision when that does not compile, each apart from the other.
They run after each merge here and once a day.

**Release.** `.github/workflows/edge.yml` puts `coil-tools-<triple>.tar.gz` into spool's
release. On each platform `scripts/build_coil_tools.sh` builds the tools in Coil with the
spool just made there, and `scripts/build_tools.sh` builds the others.
`scripts/pack_tools.sh` packs them together. `spool setup` and `spool self-update` install
the archive into `~/.coil/bin` beside coil.
