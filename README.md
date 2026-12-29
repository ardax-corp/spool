# spool

Project and dependency manager for [Coil](https://github.com/ardax-corp/coil-lang):
the high-level front end over the `coil` toolchain, shipped as one standalone
executable.

- **Projects**: `new`, `init`, `build`, `run`, `check`, `test`, `fmt`, `clean`
- **Dependencies**: git (semver tags or a pinned `rev`) and path deps, a
  `coil.lock`, transitive resolution, `add`/`remove`/`update`, `tree`, `outdated`
- **Natives**: `download` fetches `[[ffi.native]]` shared libraries
- **Tooling**: `doctor`, `cache`, and the sources of `coil fmt`,
  `coil doc` and `coil lsp` ([`tools/`](tools))

coil does not read `[module].roots` from `coil.toml`, so module roots come
from `--root` flags. spool builds those flags from the manifest, the linked
dependencies (the stdlib is one of them), then runs `coil` for you.

## Install

Two ways: download the prebuilt `spool` from the `edge` release and let it
fetch the rest with `spool setup`, or build from source with `bootstrap.sh`
(the contributor path). Either way, spool needs a coil toolchain at run time;
see [What spool needs](#what-spool-needs). There is no global stdlib: each
project declares it as a dependency (see [The stdlib](#the-stdlib)).

### From the edge release

The [`edge` pre-release](https://github.com/ardax-corp/spool/releases/tag/edge)
is rebuilt from `main` after every green CI run. It is a snapshot, not a
stable release. Download the one `spool` file for your machine:

| Platform | File |
|---|---|
| Linux x86-64 (glibc) | `spool-x86_64-unknown-linux-gnu` |
| Linux ARM64 (glibc) | `spool-aarch64-unknown-linux-gnu` |
| Linux x86-64 (musl) | `spool-x86_64-unknown-linux-musl` |
| macOS, Apple silicon | `spool-aarch64-apple-darwin` |

and let it install the rest:

```bash
chmod +x spool-x86_64-unknown-linux-gnu
./spool-x86_64-unknown-linux-gnu setup --channel edge --path --completions
```

That is the whole install. `spool setup`:

- downloads `coil-<triple>.tar.gz` (the musl archive on a musl host) from
  the coil-lang release of the channel, with a progress bar, and checks its
  sha256 against the release's `SHA256SUMS` while it arrives (a release
  without one, or a mismatch, is refused);
- unpacks the toolkit into `~/.coil/bin` (`coil` and its helpers,
  `coil-test`, `coil-debug`, …), swapped in only once complete;
- installs the formatter, the documentation generator, the language server
  and the contract prover (`coil-fmt`, `coil-doc`, `coil-lsp` and
  `coil-verify`, which `coil fmt`, `coil doc`, `coil lsp` and `coil verify`
  run) beside coil, from spool's own release on the same channel; they are
  built from [`tools/`](tools). A
  failure only warns. `--tools-only` installs just these;
- copies itself to `~/.coil/bin/spool` (`--bin-dir DIR` puts it elsewhere,
  `--coil-only` skips it);
- installs [wire](https://github.com/ardax-corp/wire), the build tool, as
  `~/.coil/bin/wire` from wire's release on the same channel (stable, then
  edge, when wire has no release there; a coil tag wire does not have falls
  back the same way), checked against wire's `SHA256SUMS`. A failure only
  warns. `--no-wire` (or `--coil-only`) skips it, `--wire-only` installs
  just wire;
- with `--path`, adds `~/.coil/bin` to `PATH` in your shell's start-up
  file; without it, prints the line to add, in your shell's syntax;
- writes tab-completion scripts for `coil`, `spool` and (bash, zsh, fish)
  `wire` into
  `~/.coil/completions`, and with `--completions` loads them from the same
  start-up file; without it, prints the lines to add.

The shell is the one `$SHELL` names (`--shell NAME` picks another):

| Shell | Start-up file | PATH line | Completions |
|---|---|---|---|
| bash | `~/.bashrc` (`~/.bash_profile` on macOS) | `export PATH=…` | yes |
| zsh | `$ZDOTDIR/.zshrc` or `~/.zshrc` | `export PATH=…` | yes |
| fish | `~/.config/fish/conf.d/coil.fish` | `fish_add_path -g …` | yes |
| nushell | `~/.config/nushell/config.nu` | `$env.PATH = ($env.PATH \| prepend …)` | yes |
| elvish | `~/.config/elvish/rc.elv` | `set paths = [… $@paths]` | yes |
| PowerShell (`pwsh`) | `~/.config/powershell/Microsoft.PowerShell_profile.ps1` | `$env:PATH = … + [IO.Path]::PathSeparator + $env:PATH` | yes |
| tcsh, csh | `~/.tcshrc` | `set path = (… $path)` | no |
| sh and others | `~/.profile` | `export PATH=…` | no |

`~/.config` is `$XDG_CONFIG_HOME` when that is set. `spool self-update`
rewrites the completion scripts in `~/.coil/completions` after an update, so
new commands and flags complete.

**Tab completion by hand.** `spool completions SHELL` and `coil completions
SHELL` print the scripts for bash, zsh, fish, `powershell`, elvish,
`nushell` and `clink` (Windows `cmd` with [Clink](https://chrisant996.github.io/clink/)).
coil renders spool's too (spool hands it a description of its command line),
so `spool test`, `infect`, `debug` and `dissect` complete coil's own flags.

spool does all of this itself (its own https client, sha256 and tar.gz
reader): no `curl`, `tar` or `sha256sum` needed. Without `--channel` (or
`COIL_CHANNEL`), `stable` falls back to `edge` with a note while coil-lang
has no tagged release; an explicit `--channel stable` does not.
`COIL_HOME=DIR` installs into `DIR` instead (spool finds coil there while
`COIL_HOME` is set); `COIL_LANG_URL`, `SPOOL_URL` and `WIRE_URL` point at other
repositories. It does not install a stdlib: projects declare their own (an
old `~/.coil/stdlib` is unused and can be deleted).

**Updating.** `spool self-update` brings coil and spool to the newest build
of the channel setup used (kept in `~/.coil/install.toml`; `--channel`
switches it). It checks the release's `SHA256SUMS` first and downloads only
what changed; `--coil-only` (coil with `coil-fmt`,
`coil-doc`, `coil-lsp` and `coil-verify`) / `--spool-only` / `--tools-only` / `--wire-only` limit it,
`--no-wire` leaves wire alone, `--force` reinstalls. wire is updated with
the rest once setup installed it.
spool replaces its own executable in place.

**Checking.** `spool doctor` shows the toolchain, system, install, shell
and project as panels (`--plain` for plain lines, `--json` for scripts,
`--online` to also ask the releases whether an update is out). The Shell
panel names your shell and says whether coil's and spool's directories are
on `PATH` and whether completions load; under the report, spool prints the
exact line that fixes what is missing, for that shell.

The release also has `spool-<triple>.tar.gz` (the same executable in an
archive, which `self-update` takes) and `SHA256SUMS`; a pushed `v*` tag
publishes the same files in a release of its own. There is no build for
macOS on Intel or for Windows (spool needs a POSIX `sh`; use WSL); on those,
use `bootstrap.sh` below where the platform is supported.

### Downloads

`spool setup`, `self-update` and `spool download` use spool's own https
client (coil-http with coil-tls, linked into the executable). It follows
redirects (never from https to http), honours `HTTPS_PROXY` / `NO_PROXY`,
and trusts the bundled Mozilla roots plus `SPOOL_CA_FILE` (or
`SSL_CERT_FILE`), for a proxy that inspects TLS. Files of 8 MiB or more come
in parallel byte ranges when the server allows it (`SPOOL_DOWNLOAD_JOBS`,
default 4; 1 turns it off). A progress bar shows on a terminal
(`SPOOL_PROGRESS=0` hides it). `SPOOL_DOWNLOADER=curl` hands every download
to `curl` instead, for a network the built-in client cannot get through.

### What spool needs

spool finds coil in this order: `$COIL`, `coil` on `PATH`,
`$COIL_HOME/bin/coil`, then `~/.coil/bin/coil`. The stdlib is not looked up anywhere: it is the
`stdlib` dependency of the project, fetched and locked like any other.
Plain `coil` does not look for modules on its own; `--root` is how a compile
is told where modules live, and spool passes it for you.

Runtime requirements: host `git` and `sh` (and `chmod`, which every POSIX system has).

### With bootstrap.sh

`bootstrap.sh` builds spool from this checkout and can fetch everything
else in one go. It needs `git`, `sh`, `curl` and `tar` (spool itself does
not); it links coil-tls's `libtls.a` from that library's edge release, or
builds it with `cargo` when there is none for the host:

```bash
git clone https://github.com/ardax-corp/spool.git && cd spool
./bootstrap.sh              # → target/spool
./bootstrap.sh --install    # also: ~/.local/bin/spool, and ~/.coil/bin/coil
                            # if bootstrap built or downloaded it
./bootstrap.sh --channel edge --install   # same, with coil from the edge snapshot
```

Without a coil release for your platform (or with `--from-source`), it
builds coil from source, which needs `cargo` and pcre2 dev files.

`bootstrap.sh` does this:

1. Looks for a usable coil: `$COIL`, `coil` on `PATH`, `~/.coil/bin/coil`, or a
   previous bootstrap build. A candidate needs to meet `COIL_MIN_VERSION`, have
   `coil package`, and compile a probe that uses `env::args/exit`. A
   previous bootstrap build is reused only while its checkout is still the
   newest `COIL_LANG_REF`; otherwise it is rebuilt (incrementally). It warns
   when the coil lacks `coil mutate` or `coil test --json`.
2. If none qualifies, it downloads the coil-lang GitHub release asset
   `coil-<triple>.tar.gz` of the chosen channel (see below), when one exists.
   When the release lists a `SHA256SUMS`, the archive is checked against it.
3. If there is no release either, it builds coil-lang `$COIL_LANG_REF` (`main` by default) from source into
   `.bootstrap/coil-lang` (needs `cargo` and pcre2 dev files).
4. Fetches coil-stdlib, coil-toml and coil-json (at the `rev`s
   pinned in this repo's `coil.toml`) into `.bootstrap/`. Pass `--use-siblings`
   to build against `../coil-stdlib`, `../coil-toml` and `../coil-json` instead.
5. Runs `coil package spool.coil -o target/spool`.

### Coil channels

`--channel NAME` (or `COIL_CHANNEL`) picks which coil-lang release step 2
downloads:

| Channel | Release |
|---|---|
| `stable` (default) | the latest tagged release; pre-releases are never picked |
| `edge` | the rolling `edge` pre-release, rebuilt from coil-lang `main` after every green CI run (a snapshot, not a stable release) |
| a tag, e.g. `v0.2.0` | that release |

A channel other than `stable` is asked for on purpose, so step 1 is skipped
(only an explicit `$COIL` still wins) and the release is downloaded again on
every run, to follow the snapshot. A download is kept in
`.bootstrap/release` for the channel it came from only. `edge` requires the
release to publish `SHA256SUMS`; if it is missing or does not match,
bootstrap refuses the archive and falls back to the source build.
`GITHUB_TOKEN` is sent with the release lookup when set, which avoids API rate
limits on shared CI runners.

CI example (coil from edge, then spool built with it):

```bash
export COIL="$(./bootstrap.sh --channel edge --coil-only)"   # prints the coil path
./bootstrap.sh                                               # uses $COIL
```

Other flags: `--from-source` (skip installed coil and releases),
`--coil-only`. Overrides: `COIL_LANG_REPO/REF`, `COIL_STDLIB_REPO/REF`,
`COIL_TOML_REPO/REF`, `COIL_JSON_REPO/REF`, `COIL_STDLIB_DIR`, `COIL_TOML_DIR`,
`COIL_JSON_DIR`, `SPOOL_BOOTSTRAP_DIR`, `COIL_RELEASES_URL`.

## Quick start

```bash
spool new hello && cd hello
spool run                 # packages target/hello and runs it
spool run -- a b          # program arguments after --
spool test                # coil test with the project's roots
spool add greet --git https://github.com/ardax-corp/coil-greet.git --version '^0.1'
spool tree
```

`spool new <name> --lib` creates a library. Its entry module is
`src/<name>.coil`, so consumers write `use <name>::{item}`. More modules can
go in `src/<name>/` (`use <name>::client`) or next to it in `src/`; spool
passes each dependency's `src/` as a root, so consumers resolve them the
way the library resolves them itself.

## Commands

| Command | What it does |
|---|---|
| `new <name> [--lib] [--no-git]` / `init` | scaffold `coil.toml`, `src/`, `tests/`, `.gitignore` (and `git init`) |
| `build [-o PATH] [--release \| --profile NAME] [--jit \| --native] [--target TARGET]` | `coil package` of `[entry].file` (default `src/main.coil`) into `target/<name>`: a native executable, or the JIT runner with `--jit` (see [Packaging mode](#packaging-mode)); the shared natives it pins go into the natives cache. `--target` builds for another OS or CPU into `target/<triple>/<name>`, or for Android, iOS, the web or a target file of your own (see [Cross builds](#cross-builds)). A `lib` or `module` project builds for a host instead (see [Embedding](#embedding)). A build uses coil's release profile unless `--profile` picks another (see [Build profiles](#build-profiles)) |
| `run [--release \| --profile NAME] [--jit \| --native] [-- ARGS]` | build, then exec `target/<name>` with ARGS and its exit code |
| `check` | `coil compile` without packaging. `--deny-warnings` here, on `build` and on `run` treats warnings in the project's own code as errors (dependencies keep theirs) |
| `clean [--all]` | remove `target/` (`--all`: also `.spool/`) |
| `flags [--json] [--for build\|test\|run\|check] [--target TARGET] [--release \| --profile NAME]` | print the flags spool gives coil for this project (module roots, grants, and with `--for build` the `coil package` flags), for tools that run coil themselves; `--json` adds the project's root, name, kind, entry and the coil spool uses; a profile adds `profile` and `profile_flags`, the profile as coil flags |
| `wire [ARGS]` | run [wire](https://github.com/ardax-corp/wire), the build tool for `wire.toml` recipes (`$WIRE`, else `wire` on `PATH`, else `~/.coil/bin/wire`), with `SPOOL` set to this spool |
| `test [PATH] [FLAGS]` | `coil test` (default `./tests`): `--coverage`, `--seed N`, `-j N`, `--fail-fast`, … |
| `coverage [PATH] [FLAGS]` | `test --coverage`: per-file coverage table and `target/coverage/lcov.info` (`--coverage-out F`, `--coverage-per-test F`) |
| `infect [PATH] [FLAGS]` | mutation testing (`coil mutate`): `--files GLOB`, `--operators`, `--min-score P`, `--json`, … |
| `fmt [--check] [--fix] [PATHS]` | `coil fmt` (default `src tests`); `--fix` also rewrites longhand code into idiomatic Coil |
| `debug [FILE] [FLAGS]` | `coil debug` on `[entry].file` (`--dap` for an IDE adapter) |
| `dissect [FILE] [FLAGS]` | `coil dissect` of `[entry].file` (`--fn`, `--hir`, `--ast`, …) |
| `doc [show NAME \| search WORDS] [FLAGS]` | `coil doc`: HTML (or `-f markdown\|man\|json`) from `///` comments into `target/doc`, with the builtins, the stdlib and every linked package documented beside the project so its docs link into them (`--no-builtins`, `--no-deps`); `show` / `search` read the same libraries in the terminal. `[doc]` in `coil.toml` sets the defaults (see below); a `coil-doc.toml` in the project root takes over and spool only forwards the flags |
| `lsp` | `coil lsp` on stdio, started from the project root |
| `coil [ARGS]` | plain `coil ARGS` from the project root (no flags added) |
| `install [--locked] [--with-natives]` | fetch, resolve, prune and link dependencies |
| `add <name> --git URL [--version REQ \| --rev REV]` | declare a git dependency, then install (`REQ` may be `latest`) |
| `add <name> --path DIR` | declare a path dependency, then install |
| `remove <name>` | drop the dependency, prune `coil.lock` and stale links |
| `update [name]` | re-resolve to the newest allowed versions (moves `rev` branches and `latest`) |
| `tree` | print the dependency graph |
| `outdated` | locked vs newest compatible vs newest tag (`latest` and branch `rev`s: locked sha vs the current tip) |
| `download [EXE] [--target TRIPLE]` | fetch FFI natives for the project (shared libraries and prebuilt static archives; `--target`: the static archives for that target) or a packaged EXE |
| `allow-include <name>` | allow a dependency's include-hook |
| `allow-comptime <name>` | let a dependency's compile-time code use its own `[comptime]` grants |
| `target add\|list\|remove TRIPLE...` | install, list or delete the link kits cross builds need (see [Cross builds](#cross-builds)) |
| `doctor [--plain\|--json] [--online]` | check coil, `cc`, git, sh, downloads, the install, cross-build targets (lld, installed kits), your shell (`PATH`, completions), stdlib and project roots |
| `setup [--channel C] [--path] [--completions] [--shell S]` | install coil (and spool itself) into `~/.coil/bin`; put it on `PATH` and load tab completion in your shell |
| `completions SHELL` | print spool's tab-completion script (bash, zsh, fish, powershell, elvish, nushell, clink) |
| `self-update [--coil-only\|--spool-only]` | update coil and spool to the newest build of their channel |
| `cache dir` / `cache clean` | show or clear the shared git cache |
| `cache gc [--dry-run]` | remove cached checkouts and clones no known project's `coil.lock` uses, and prebuilt static natives none declares (see [Cache](#cache)) |

Commands that compile (`build`, `run`, `check`, `test`, `infect`, `debug`,
`dissect`) run `install` first when dependencies are declared but
`.spool/deps` does not exist yet.

`test`, `infect`, `fmt`, `doc`, `debug`, `dissect` and `lsp` forward every flag to
coil unchanged, so `spool <cmd> --help` shows coil's own options and new coil
flags work without a spool release. spool adds the compile flags below and,
for `debug`/`dissect`, `[entry].file` when no file is named.

### Documentation

`spool doc` takes its defaults from a `[doc]` table; options given on the
command line win:

```toml
[doc]
dir = "target/doc"        # -o
format = "html"           # html, markdown, man, json
theme = "doc/theme"       # a built-in theme name or a theme directory
templates = "doc/override"
css = ["doc/extra.css"]
title = "Geo"
clean = true              # empty dir first
all = false               # also undocumented declarations
builtins = true           # document and link the builtin modules
deps = true               # document and link the stdlib and packages

[doc.vars]                # theme variables (--var NAME=VALUE)
accent = "#7c3aed"
```

Each library is documented under its own names. A dependency imported under
a `prefix` is passed as `--dep [<from>/]<name>:<prefix>`, so the docs that
import it link `<prefix>::module` into it; `spool doc show <prefix>::…`
finds its items under the prefix.

### Test and mutation reports

`test` and `infect` run coil with `--json` and render its event stream
while the run goes: one line per test file, failing cases with their reason
and captured output, then a summary (and coverage per file with
`--coverage`). `infect` lists surviving and untested mutants as they finish
and ends with the mutation score. The exit status is 1 on a failed test, a
score under `--min-score`, or a harness error.

| Flag | Effect |
|---|---|
| `--color auto\|always\|never` | default `auto`: color when stdout is a terminal, unless `NO_COLOR` is set or `TERM=dumb` |
| `--plain` | coil's own text report instead |
| `--json` | coil's raw NDJSON events (for tools); also implied by `--log-json` / `--log-lsp` |

This needs a coil whose `coil test` / `coil mutate` stream `--json` events
(ardax-corp/coil-lang#584). With an older coil, spool says so and shows
coil's own report; `spool infect` needs `coil mutate`. `spool doctor` lists
which of these the coil it found has.

`run` packages `target/<name>` rather than running the entry in memory:
`coil FILE` cannot pass program arguments, and the packaged binary sees a
normal argv.

Editors: point the Coil LSP client at `spool lsp`; it is the only thing to
start. From any folder inside the project it links missing dependencies
(scripts off), then starts `coil lsp` with the project directory
(`--workspace`) and the same roots (`[module].roots`, `.spool/deps`, the
stdlib, each dependency's `src/`) and grants as every other command, so imports resolve and granted
calls such as `env::exit` are not flagged, whatever folder the editor sent.
That needs a coil whose `coil lsp` accepts `--root` (ardax-corp/coil-lang#589)
and `--workspace`; with an older one spool passes what it accepts.

`add` and `remove` restore `coil.toml` and `coil.lock` if the install fails.

### Build profiles

coil builds with a profile: `dev` (the default for `coil run` and `coil
test`: every optimization, every contract checked, full debug info),
`release` (only `requires` checked, function names and lines for
backtraces; the default for `coil package`, so for `spool build` and
`spool run`) and `size` (release with smaller code). `--release` and
`--profile NAME` pick one on `build`, `run`, `flags` and the commands that
forward to coil (`test`, `check`, ...).

A `[profile.NAME]` table in `coil.toml` makes another profile from one of
those, or changes one of them. coil never reads `coil.toml`, so spool turns
the table into coil flags:

```toml
[profile.bench]
inherits = "release"   # dev, release, size or another [profile.NAME]
contracts = "all"      # all, requires or off (coil's --contracts)
debug = 2              # 0, 1 or 2 (coil's -g)
```

`spool build --profile bench` runs `coil package --profile release
--contracts all -g 2`. A profile that is not built in needs `inherits`; a
chain of them ends at a built-in one, and the nearest table that sets a key
wins. A profile picks its optimizations only by what it inherits: there is
no optimization level to set. `spool doctor` lists the profile each command
uses and the project's own profiles as the flags they expand to.

### Memory strategy

With a Coil compiler that supports memory strategies, select a policy in the
root project's `coil.toml`. A project using the built-in tracing collector
only needs `strategy = "gc"` under `[memory]`. A project with a registered
allocator in the `policy` module can use the following settings.

```toml
[memory]
strategy = "policy::Batch"
allow = ["policy"]
```

Spool forwards the selection as `--memory` when compiling a program. Use a
built-in key (`rc`, `arena`, `gc`, `none`), a registered name such as `batch`,
or a qualified type. Coil resolves it in each program. An explicit `--memory`
on a forwarded command such as `spool test` takes precedence. Put allocator
arguments on the entry point in Coil using `#[allocator(Batch, size = 4096)]`.

Selection alone grants no raw memory access. Each entry in `allow` produces
`--allow-memory=MODULE` for that module and its children. Use `"*"` only
when every module is trusted. Dependency manifests cannot grant access.

### Compile flags

spool runs `coil` from the project root with:

- `--root` for each `[module].roots` entry (default `./src`)
- with linked dependencies, each one as a package of its own:
  `--package <name>=<checkout>/src`, `--dep <name>[:<prefix>]` for each of the
  project's `[dependencies]`, and `--dep <from>/<name>[:<prefix>]` for each
  dependency a package lists in its own `coil.toml`. The project sees only the
  dependencies it lists, a prefixed one as `use <prefix>::module`; each
  package resolves `use` with its own prefixes (see
  [Modules](https://github.com/ardax-corp/coil-website/blob/main/src/content/docs/language/modules.md#packages))
- without linked dependencies, `--root <stdlib>` when a manifest root is a
  stdlib (coil-stdlib itself). A project without a stdlib compiles with none,
  and spool warns
- grants the manifest records: `[permissions]` (`read`, `write`, `net`,
  `env`, `exec`, `exit`, `libc` set to `true` give `--allow-<name>`, and
  `all = true` gives `--allow-all`, which does not include `libc`), the older `[env]
  allow_exit/allow_ffi_exec`, `[ffi] allow` (`--allow-dload`), and `[ffi]
  search_paths` (`--ffi-search-path`). `[permissions] attach` and `[ffi]
  allow_attach` are accepted and ignored with a note: `Stream.attach` is gone,
  and streams are `io::Read` / `io::Write` values
- `--ffi-search-path` for each linked dependency's own `[ffi] search_paths`,
  after the project's (see [Dependency natives](#dependency-natives))
- `dload` integrity, which coil no longer reads from `coil.toml` /
  `coil.lock` itself:
  - `--dload-pin STEM=SHA256` for each `coil.lock` `[[package.native]]`
    `sha256`. STEM is the native row's `stem` / `lib`, else the package name
    without its `coil-` prefix. A hash that is not 64 hex digits is skipped.
  - `--dload-trusted STEM` for each `trusted = true` dependency: its name,
    the name without `coil-` (`coil-crypto` → `crypto`), and the lock's
    native stems for it
  - for the project's own `[[ffi.native]]` rows (no lock row exists for
    them): `--dload-trusted NAME` when the row sets `trusted = true`, else
    `--dload-pin NAME=SHA256` of the library file spool finds under the row's
    `path` (a file, or a directory holding `lib<name>.so` / `.dylib` /
    `<name>.dll`), hashed on every run, so a rebuild never leaves a stale
    pin. A library that is not built yet adds nothing.
- compile-time grants (see [Compile-time grants](#compile-time-grants)):
  `--comptime-read/-write/-env/-net` for the project's `[comptime]`
  keys, `--comptime-cache <project>/.comptime` (or `[comptime] cache`), and
  each `allow-comptime` dependency's own `[comptime]` grants scoped to its
  modules (`--comptime-env gen=TOKEN`)
- `coil package` (`spool build` / `run`) and `coil natives dump` also get
  one `--ffi-native name=…,version=…,path=…[,package=…][,requires=a;b][,requires-hint=…]`
  per `[[ffi.native]]` row with a `path` (made absolute, `,` in a value
  escaped as `\,`). `coil package` also gets each linked dependency's rows (see
  [Dependency natives](#dependency-natives)); `coil natives dump` gets the
  project's only. A native build passes a row with `static` as
  `--link-static STEM=PATH` (plus one `--link-arg` per `link_args` item)
  instead of `--ffi-native`; a `jit` build passes `--no-aot` (see
  [Packaging mode](#packaging-mode))

`coil.toml.example` lists every key spool reads.

A program needs a grant for each capability its `main` (or a test) can
reach: reading or writing files, the network, environment variables,
running programs (`exec`, for the built-in `process` module), and C or
system libraries (`libc`, for `extern "c"`, `extern "CoreServices"`,
`extern "kernel32"` blocks; they reach past every other grant, so `all`
leaves it out). coil names the missing flag when one is not granted.
`spool add` notes when a dependency's own `coil.toml` asks for `libc`: its
`extern` blocks compile only once the project grants it too:

```toml
[permissions]
read = true
net = true
```

The coil binary is `$COIL`, then `coil` on `PATH`, then `~/.coil/bin/coil`.

## Dependencies

```toml
[dependencies]
greet = { git = "https://github.com/ardax-corp/coil-greet.git", version = "^0.1" }
toml  = { git = "https://github.com/ardax-corp/coil-toml.git", rev = "3e0da9d…" }
msgpack = { git = "https://github.com/ardax-corp/coil-msgpack.git", version = "latest" }
local = { path = "../local" }
```

- `version` is matched against `v`-prefixed or bare semver tags: `^`, `~`,
  `>=`, `>`, `<=`, `<`, `=`, exact, `*`, and comma-joined ranges
  (`">=1.2, <2"`). Prerelease tags are never picked by a range.
- `rev` pins a branch, tag or commit. The lock stores the resolved sha plus the
  `ref`. A branch name tracks that branch: `install` (and `install --locked`)
  checks out the locked sha, and `update` moves it to the branch's newest
  commit and rewrites `coil.lock`. A commit sha never moves. A dependency
  sets `version` or `rev`, not both, and a branch name goes in `rev`:
  `version = "dev"` is refused with a pointer to `rev = "dev"`.
- `version = "latest"` tracks the tip of the default branch, whatever it is
  called (`git ls-remote URL HEAD`), for libraries without release tags. It
  is locked like a branch pin, with `ref = 'HEAD'` and the resolved sha:
  `install` keeps the sha, and `update` moves it to the new tip. It works in
  transitive manifests too, and cannot be combined with `rev`.
- `spool add NAME --git URL` with neither `--version` nor `--rev` writes
  `version = "*"` (the newest release tag). When the repo has no version tags
  at all, it writes `version = "latest"` instead and prints a note:

  ```text
  spool: note: msgpack has no version tags; using version = "latest" (the default branch tip)
  ```
- `trusted = true` lets that dependency's `dload` stems skip the sha256 pin
  (`--dload-trusted`, see [Compile flags](#compile-flags)). The stem still
  needs `[ffi] allow`.
- `prefix = "NAME"` (one identifier) imports that dependency's modules under
  `NAME`: `use NAME::io::sync`. The prefix is the project's alone; libraries
  that use the same dependency keep their own spelling and share its types.

Resolution walks the reachable graph: the project, its path deps, and every
locked checkout's `coil.toml`. Compatible requirements unify. Incompatible
ones fail with the requesters named:

```text
diamond conflict for base: hello requires @dev, mid requires ^1
```

`latest` counts as a pin here: two `latest` requirements unify, but `latest`
together with a range or a different `rev` is a conflict
(`diamond conflict for l: a requires latest, d requires ^1.0`).

Lock rows nothing reaches any more are pruned. `install --locked` fails
instead of changing the lock (CI):

```text
coil.lock is out of date (needs fixture); run without --locked to update it
```

Every locked checkout is verified against its `content_hash` (the git tree
id). A mismatched checkout is deleted from the cache and the command fails.

Names and URLs from any manifest, including transitive ones, are validated.
Package names match `[A-Za-z_][A-Za-z0-9_-]*`. Git URLs must use `https://`,
`http://`, `ssh://`, `git://`, `git@host:`, `file://` or an absolute path.
Values reach `git`/`sh` only as positional arguments, never inside a script.

### Linking

```text
.spool/deps/<name>     -> <checkout>/src
.spool/deps/<name>.coil  -> <checkout>/src/<name>.coil   (when it exists)
```

spool passes `.spool/deps` as a root, and then each `<checkout>/src` (the
real path behind `.spool/deps/<name>`), so a dependency resolves its modules
for you the same way it does in its own repo:

| Import | Resolves to |
|---|---|
| `use toml::{Toml}` | `src/toml.coil`, through the file link (single-file libraries) |
| `use greet::hello` | `src/hello.coil`, through the directory link |
| `use tls::client::{enable}` | `src/tls/client.coil`, through the package's `src/` root |
| `use simd::{features}` (coil-sdl) | `src/simd.coil`, a second top-level module of the package |

Dependency roots come after the stdlib, so a package's top-level module never
shadows a stdlib module. A package without `src/` is linked, and used as a
root, at its checkout root. `coil.toml` is never edited, and consumers do not
add `.spool/deps/<name>` to `[module].roots` (an existing entry like that is
harmless).

### The stdlib

There is no global stdlib. Each project declares it like any other git
dependency, and `spool new` / `spool init` add it:

```toml
[dependencies]
stdlib = { git = "https://github.com/ardax-corp/coil-stdlib.git", version = "latest" }
```

`version = "latest"` follows coil-stdlib's tip (edge): `coil.lock` records
the commit in use and `spool update` moves it. That is risky, so spool warns
on `new` and on every install until it is pinned:

```toml
stdlib = { git = "https://github.com/ardax-corp/coil-stdlib.git", rev = "<full commit sha>" }
```

It is checked out into the shared cache like any package. Projects pinning
different versions each build against their own; projects on the same commit
share one checkout. A library that declares a stdlib requirement constrains
its consumers' stdlib like any shared dependency (a conflict is a diamond
error). `COIL_STDLIB_REPO` changes the URL `spool new` writes.

### Dependency natives

A package that ships a native library names it in its own `coil.toml`,
relative to its own checkout. coil-tls:

```toml
[ffi]
search_paths = ["./native"]

[[ffi.native]]
name = "tls"
version = "0.1.0"
path = "./native"
```

spool resolves those paths against the dependency's checkout (the directory
behind `.spool/deps/<name>`), never against the consumer:

- each dependency's `[ffi] search_paths` becomes `--ffi-search-path`, after
  the project's own and in dependency-name order. Only directories that exist
  inside the checkout are passed: an absolute or `..` path is dropped, and so
  is a consumer-layout path such as coil-http's `./.spool/deps/tls/native`,
  which no checkout has.
- `spool build` / `run` pass each dependency's `[[ffi.native]]` rows to
  `coil package` as `--ffi-native`, for every stem the project does not
  declare itself (the project's own row wins; between dependencies, the first
  by name). The library is taken from the first search directory that holds
  it, the file `spool test` loads (so a sibling build named in the project's
  own `[ffi] search_paths` still wins), else from the row's own `path`, where
  coil names the missing file.
- after packaging, `spool build` copies each library the exe pins into the
  natives cache (see [Native libraries](#native-libraries-spool-download)),
  where a packaged exe looks first. `target/<name>` then runs from any
  directory with no `spool download` and no URL. An entry already there with
  the right sha256 is left alone.
- a native (AOT) build also copies each shared native into `lib/` beside the
  exe (`target/lib/`): coil links an AOT exe's shared natives by name, and the
  loader looks beside the exe and in its `lib/`, not in the natives cache.
  Windows looks only beside the exe, so there the copies go to `target/`.
  Copy `target/` as a whole to move the exe.

These paths only locate files. Loading one still needs the consumer's
`[ffi] allow` and a pin or `trusted = true`.

spool does not build natives. Build one in the dependency's checkout, whose
tree id ignores untracked files (`make -C "$(dirname "$(readlink -f
.spool/deps/tls)")/native" artifact` for coil-tls), or point the project's own
`[ffi] search_paths` at a sibling build. Until then, `spool build` fails with
coil's `expected library at <checkout>/native/libtls.so`.

## Packaging mode

`spool build` and `spool run` make one of two kinds of executable:

- **native** (the default): `coil package` compiles the program and coil's
  runtime to machine code and links them using the host C compiler (`cc`, or
  `$CC`). When the host cannot link one, coil
  warns and packages the JIT runner instead. `--target` builds for another
  OS or CPU (see [Cross builds](#cross-builds)).
- **jit**: the JIT runner with the compiled program inside (`coil package
  --no-aot`). It compiles to machine code when it starts and needs no linker.

`[build] mode = "native"` or `"jit"` in `coil.toml` sets the project's mode;
`--native` or `--jit` on `spool build` / `spool run` overrides it for one
build. `spool doctor` reports whether `cc` is there.

### Static natives

A native executable can link a native library into itself instead of
loading a shared library at run time. Give the `[[ffi.native]]` row a
`static` archive, relative to the package that declares it (the project, or
the dependency's checkout):

```toml
[[ffi.native]]
name = "sdl"                     # the extern "sdl" block's stem
version = "0.1.0"
path = "./native"                # libsdl.so, for `jit` builds and spool test
static = "./native/libsdl.a"     # linked into native builds
link_args = ["-lSDL2", "-lm"]    # the archive's own libraries, after it
```

- A native build passes `--link-static sdl=<abs>/native/libsdl.a` and each
  `link_args` item as `--link-arg`, and no `--ffi-native` for that stem: its
  functions resolve from the executable, with nothing in the natives cache
  and no file to ship. `[ffi] allow` (the `--allow-dload` grant) is still
  needed.
- A JIT build ignores `static` and `link_args` and loads the shared library at
  `path`. A row with `static` and no `path` builds natively only; a `jit` build
  of it fails and says so.
- coil links only the functions an `extern "STEM"` block declares. A library
  reached only through `dload("STEM")` is not linked statically; keep it
  shared.
- The archive comes from one of two places, prebuilt first:
  - `static_url = "https://…/{target}/libsdl.a"` with its `static_sha256`
    (required: coil pins no linked archive, so this hash is its only check).
    `{target}` is the triple of the build: the host's
    (`x86_64-unknown-linux-gnu`, `x86_64-unknown-linux-musl`,
    `aarch64-apple-darwin`, …), or the one `spool build --target` names. spool fetches it
    once into `~/.coil/natives/static/<package>/<version>/<sha256_16>/lib<name>.a`
    and links it from there. One `{target}` URL serves several targets
    with a different archive each, so `static_sha256` may also be a table
    of one hash per triple, `static_sha256 = { x86_64-unknown-linux-gnu =
    "…", aarch64-apple-darwin = "…" }`; a build for a triple the table does
    not list fails and names it. `spool download` (and `spool install
    --with-natives`) fetches every one the project and its dependencies
    declare ahead of time, so the build needs no network; otherwise the
    build fetches it. An entry whose sha256 no longer matches is fetched
    again, never linked. `spool cache gc` removes the ones no project declares
    (see [Cache](#cache)).
  - `static`, a file in the declaring checkout that its build script (or
    `make`) produces, as for shared natives below. spool checks it exists
    before running coil.
- A native build for the host still links libc, libdl and pthread
  dynamically; a cross build links what its target kit says (static musl on
  Linux).

### Cross builds

`spool build --target TRIPLE` packages the program for another OS or CPU
from any machine, with no C compiler, zig or SDK: coil compiles it for that
target and links it with lld and the target's *link kit* (coil's runtime for
that target, its startup objects, C library or stubs and import libraries).

```bash
spool target add x86_64-pc-windows-gnu aarch64-apple-darwin
spool build --target x86_64-pc-windows-gnu    # target/x86_64-pc-windows-gnu/<name>.exe
spool build --target aarch64-apple-darwin     # target/aarch64-apple-darwin/<name>
```

The cross targets are `x86_64-unknown-linux-musl` and
`aarch64-unknown-linux-musl` (fully static, any distro),
`x86_64-pc-windows-gnu`, `aarch64-apple-darwin` and `x86_64-apple-darwin`
(ad-hoc signed), plus `wasm32-wasip1` (`target/wasm32-wasip1/<name>.wasm`,
the program compiled to WebAssembly with coil's runtime, for wasmtime or Node;
only a program that links C libraries needs the kit); `spool target list
--available` shows which of them the release has kits for. glibc Linux and `windows-msvc` build only on their own
machines. `--target host` (or the host's own triple) is a normal build.

- `spool target add TRIPLE...` downloads `coil-target-<triple>.tar.gz` from
  the coil-lang release of the channel `spool setup` installed coil from
  (`--channel` picks another), checks it against the release's `SHA256SUMS`
  and unpacks it into `~/.coil/targets/<triple>` (`$COIL_HOME/targets`). A kit
  links only with the coil build it was made with (`coil targets
  --build-id`), so `add` refuses one from another build and says to run
  `spool self-update`, which brings coil to the channel's newest build and
  downloads every installed kit again. `--force` downloads again and skips
  that check.
- `spool target list` shows the host triple, the lld coil links with and each
  installed kit (and whether this coil can use it); `--available` adds the
  kits the release has. `spool target remove TRIPLE...` deletes kits.
  `spool doctor` shows the same in its Targets panel.
- lld comes with coil (`targets/lld/` beside it in the release archive);
  `COIL_LLD` names another. coil also reads kits from `COIL_TARGETS_DIR`
  and `targets/` beside it.
- Natives go into a cross build statically: each `[[ffi.native]]` row needs a
  `static_url` with `{target}` and a `static_sha256` entry for that triple
  (see [Static natives](#static-natives)); `spool download --target TRIPLE`
  fetches them ahead of time. A shared library spool has is the host's, so a
  row with only `path`, or a `static` archive built on this machine, makes a
  cross build fail and names the row. coil-tls, coil-crypto and coil-regex
  publish archives for every target.
- `[package] kind = "lib"` takes `--target` too (`target/<triple>/lib<name>.a`);
  a `module` (`.ccoil`) runs on any target and takes none. `spool run` runs on
  this machine only.

#### Phones, the web and platforms of your own

An app for a platform that starts it itself is built as what that platform
takes:

| `--target` | Writes | Then |
|---|---|---|
| `aarch64-linux-android`, `x86_64-linux-android` | `target/<triple>/lib<name>.so` | the app's `jniLibs/<abi>/`; needs `spool target add` |
| `aarch64-apple-ios`, `aarch64-apple-ios-sim` | `target/<triple>/lib<name>.a` and `<name>.h` | the Xcode project; no kit |
| `wasm32-unknown-emscripten` | `target/<triple>/<name>.html`, `.js`, `.wasm` | a web server; needs emcc |
| `./board.toml` (a target file) | `target/<file's name>/lib<name>.a`, `<name>.h`, `coil_platform.h` | the platform's own linker |

A target file describes a platform coil has no target for; a target file
kept in a kit directory as `<name>/target.toml` is found by `--target NAME`
too. A program with no `main`, whose entry is an `extern fn` the platform
calls (`android_main`, `SDL_main`), starts the runtime on that first call.

`[targets.NAME]` in `coil.toml` gives a target a short name and, with
`emit`, chooses what an app is built as (`exe`, `shared` or `lib`):

```toml
[targets.android]
target = "aarch64-linux-android"

[targets.board]
target = "./board.toml"     # relative to the project
emit = "lib"
```

`spool build --target android` then writes into `target/android/`.
`spool flags --target NAME` shows the `coil package` flags, and `--json`
adds `emit`.

## Embedding

`[package] kind` says what `spool build` makes:

| `kind` | `spool build` writes | For |
|---|---|---|
| `"app"` (default) | `target/<name>`, an executable | running it |
| `"lib"` | `target/lib<name>.a` and `target/<name>.h` (`coil package --emit lib`) | a C or C++ host that links Coil into itself |
| `"module"` | `target/<name>.ccoil` (`coil compile`) | a host that loads the program on the JIT (`coil_runtime_load`) and reloads it after a rebuild |

```toml
[package]
name = "game"
version = "0.1.0"
kind = "lib"

[entry]
file = "src/game.coil"   # its `extern fn`s are the C API; no `main` needed
```

A `lib` has the runtime inside the archive. `spool build` prints the host's
link line (the archive and the system libraries it needs); a static native is
linked into the archive, and the `link_args` of its row are printed for the
host's link. Shared natives are copied to `target/lib`. A `module` loads no
native library yet. Neither has a program for `spool run`, and neither takes
`--jit` / `--native`. The C API is in the coil docs' "Embedding Coil" page
(`/docs/language/host-natives`).

## Engine range

A package may set `[package].coil` to a semver range. spool compares it with
`coil --version` of the coil it would run. Prerelease suffixes such as
`0.2.0-dev` are compared by their base version.

```toml
[package]
name = "http"
version = "1.2.0"
coil = ">=0.1.0"
```

The project, path deps and locked checkouts are checked before anything is
fetched. New checkouts are checked again before link:

```text
package http requires coil >=0.2.0, running 0.1.0
```

## Hook trust

Hooks are off by default. `may_run_hook` is the gate. Every host `sh` of a user
script goes through it first (`kind` `script` for current-project `[scripts]`,
`kind` `include` for a dependency `[package].include`).

`--enable-scripts` opts in. `--ignore-scripts` always wins, including in CI.
`SPOOL_IGNORE_SCRIPTS=0` is the same opt-in the gate already understands.

```bash
spool install --enable-scripts
spool install --ignore-scripts
spool allow-include http
```

`spool allow-include <name>` records the consumer allowlist in `coil.lock`,
not in `coil.toml`. spool rejects unknown `coil.toml` sections, so do not add
a `[hooks]` table there. `[package].include` is the include path on a
package. The allowlist is the lock `[hooks]` table:

```toml
[hooks]
allow_include = ['http']
```

`[[package]]` stores `hook_path` and `hook_hash` for include-hooks. Those
run after link when opted in. They still need `allow_include` plus a matching
path and hash. Empty hash is first-pin then the same gate. A present hash is
never rewritten. A missing lock row is deny, no `sh`.

`may_run_hook` raises these strings:

```text
hooks are off (--ignore-scripts)
include-hook for http is not allowlisted
untrusted hook: missing lock hash for http
hook path mismatch for http
hook hash mismatch for http
```

## Compile-time grants

Code coil runs while compiling (`comptime`, a `const`, a macro) does IO only
when the build grants it. `[comptime]` in `coil.toml` lists what the
project's own compile-time code may use:

```toml
[comptime]
read = ["schemas"]          # paths, relative to the project
write = ["gen"]
env = ["CI"]
net = ["api.example.com:443"]
cache = ".comptime"         # result cache (the default)
```

Each key becomes `--comptime-<key>` for every module of the project. Paths
are made absolute under the project root.

A dependency's `[comptime]` is ignored until the consumer allows it:

```bash
spool allow-comptime gen
```

That records the package in the lock `[hooks]` table, which install keeps:

```toml
[hooks]
allow_comptime = ['gen']
```

An allowed dependency's grants are scoped to its own top-level modules (the
`.coil` files and directories under its module root): `env = ["GEN_TOKEN"]`
in `gen` gives `--comptime-env gen=GEN_TOKEN`, so the project's modules do
not get them. Paths resolve under the dependency's checkout. A dependency
with `[comptime]` that is not allowed gets a note on stderr.

## Project scripts

The current project's `coil.toml` may declare lifecycle scripts. Paths are
relative to the project root. Missing keys are no-ops. Unknown keys are errors
(spool rejects unknown `coil.toml` keys).

```toml
[scripts]
pre_install = "./scripts/pre-install.sh"
post_install = "./scripts/post-install.sh"
pre_update = "./scripts/pre-update.sh"
post_update = "./scripts/post-update.sh"
```

Default is still off. `--enable-scripts` opts in on `install`, `add`, and
`update`. `--ignore-scripts` wins even when both flags are present.

With `--enable-scripts`:

- `spool install` runs `pre_install` then fetch/link, then `post_install`
- `spool update` runs `pre_update` / `post_update`
- `spool add` uses the install pair

`pre_*` runs after engine checks and before fetch/link. `post_*` runs after a
successful link. `sh` runs from the project root. Non-zero exit is
`spool: error: <path> exited <status>` and aborts. A missing file is
`spool: error: missing script <path>`.

Every `sh` goes through `may_run_hook` first (`kind` `script`). Scripts skip
the include allowlist. They still need a lock hash.

Hashes live in lock `[scripts]`, not on a `[[package]]` row. The hash is
`git hash-object` of the file. First opted-in run records path and hash.
After that, the existing pin is checked first. A changed file is a hash
mismatch. It does not `sh` and does not rewrite the lock:

```toml
[scripts]
pre_install = './scripts/pre-install.sh'
pre_install_hash = 'abc123'
post_install = './scripts/post-install.sh'
post_install_hash = 'def456'
```

That diagnostic is `hook hash mismatch for <package>`, using the current
`[package].name` (or `app` if the name is empty).

A dependency's `[scripts]` are not executed during a consumer install. Those
fire only when that repo is the current project.

## Include hooks

A library may declare a hook that runs when another project depends on it.

```toml
[package]
name = "native-bits"
include = "./hooks/include.sh"
```

The path is relative to that package's checkout, not the consumer. Missing
`include` is a no-op. A declared file that is not on disk is
`spool: error: missing include-hook <name> <path>`.

`spool install`, `add`, and `update` run include-hooks after link, including
transitives. `sh` runs from the checkout. `SPOOL_PROJECT` is still the
consumer.

Default is still off. `--enable-scripts` / `SPOOL_IGNORE_SCRIPTS=0` opt in.
`--ignore-scripts` wins even when both flags are present. Include-hooks also
need `spool allow-include <name>` on the consumer. Opt-in without that
allowlist is deny, no `sh`.

Every include `sh` goes through `may_run_hook` first (`kind` `include`). The
pin is `hook_path` / `hook_hash` on that dep's `[[package]]` row. The hash is
`git hash-object` of the file. First opted-in run records them when that row
exists and `hook_hash` is empty. No `[[package]]` row (a path dep, or any
name not in the lock) is missing lock hash: no first-pin, no `sh`. After a
pin exists, it is checked first. A changed include file is a hash mismatch.
It does not `sh` and does not rewrite the lock:

```toml
[[package]]
name = 'http'
hook_path = './hooks/include.sh'
hook_hash = 'abc123'
```

Non-zero exit aborts the consumer command:

```text
spool: error: include-hook http ./hooks/include.sh exited 9
```

## Install order

1. `coil.toml` parses; `[package].coil` of the project, path deps and cached
   checkouts
2. `pre_install` / `pre_update` if `--enable-scripts`
3. Check out every locked package and verify its tree id
4. Resolve (or, with `--locked`, fail if anything would change), then prune
5. Write `coil.lock` if it changed; engine check on new checkouts
6. Link `.spool/deps` (stale links removed)
7. Include-hooks (the hook can see its own checkout; `SPOOL_PROJECT` is the consumer)
8. `post_install` / `post_update` — only after a successful link
9. `--with-natives`: `download`

`add` and `remove` use the install pair; `update` uses the update pair.

## Native libraries (`spool download`)

Direct shared libraries declared in `[[ffi.native]]` (or embedded in a
packaged exe) are fetched into a content-addressed cache:

```toml
[[ffi.native]]
name = "regex"              # dload stem
package = "coil-regex"      # optional, default: name
version = "0.3.0"
path = "./native"           # holds libregex.so; coil hashes it
url = "https://example.com/coil-regex/0.3.0/libregex.so"
sha256 = "<64 hex digits>"  # optional; checks a fetch of a file not in path yet
requires = ["libpcre2-8.so.0"]
requires_hint = "apt install libpcre2-8-0"
```

```text
~/.coil/natives/cache/<package>/<version>/<sha256_16>/<filename>
```

A packaged exe looks there too. The sha256 and size come from
`coil natives dump --tsv` (`package, version, filename, sha256, size`); coil
carries no URLs, so each one is the `url` of the project's `[[ffi.native]]`
row with that package and version (for a packaged exe too: run it from the
project). Rows without a `url` are skipped: a packaged app also finds a
library beside the executable or in `lib/` there. `spool build` already puts
the libraries it packaged from local files into this cache (see
[Dependency natives](#dependency-natives)); for another machine, putting them
in place is up to you. Only https URLs are fetched. Each file is checked against the sha256
and size before it is moved into place. Transitive sonames (`requires`) must
come from the OS.

In project mode a row whose file is not in its `path` yet has nothing for
coil to hash: `coil natives dump` lists it as `missing`, with no sha256.
spool fetches it from `url` (https only) into the row's `path`, where
`spool build` hashes and pins it. With a `sha256` on the row the download is
checked against it first (on a mismatch the partial file is removed and
`download` fails). Without one it is placed unchecked, with a warning
(`WARNING: fetched … over https without a hash check …; coil package pins it
when it hashes it. Add sha256 = "<hex>" to [[ffi.native]] …`): until then
only https vouches for it. A file already in `path` is left alone. `sha256`
is 64 hex digits (any case; anything else is a manifest error); rows that
are present keep the pinned download above, whose sha256 comes from coil.

```bash
spool download ./hello          # a packaged exe
spool download                  # project [[ffi.native]]
spool install --with-natives
```

## Cache

Default root: `$XDG_CACHE_HOME/coil` or `~/.cache/coil` (the cache coil
itself uses). `[cache] dir` in `~/.config/coil/config.toml` wins.

```text
<cache_root>/git/
  <host>/<owner>/<repo>/     # bare clone
  checkouts/<tree-id>/       # detached worktree
  projects/<hash>            # a project that uses the cache (its root)
```

Checkouts are keyed by tree id: each version of a package gets its own, and
projects that lock the same content share one. Each project links
`.spool/deps/<name>` to the checkout its `coil.lock` names.

Projects may install at the same time: spool holds `<repo>.lock` (a
directory beside the bare clone) while it fetches or adds a checkout, and
moves each checkout into place only once it is complete. A lock whose pid is
gone is taken over; a waiter gives up after ten minutes.

`spool cache gc` frees what no project needs any more. Every install and
every compiling command records its project under `projects/`; gc keeps each
checkout and bare clone a recorded project's `coil.lock` names, forgets
projects whose `coil.lock` is gone, and removes the rest (`--dry-run` lists
it). Anything fetched in the last hour (`SPOOL_CACHE_GC_GRACE_MIN`) and any
clone whose lock is held is kept, so an install in progress is safe. A
project spool has not run in since recording began is unknown to gc; if its
checkouts go, `spool install` there fetches them again. `spool cache clean`
removes everything, including checkouts other projects link to.

gc also prunes prebuilt static natives (`~/.coil/natives/static`, see
[Static natives](#static-natives)): it keeps each entry a recorded project or
its linked dependencies declare with `static_url`, plus anything inside the
grace period, and removes the rest. When a recorded project's natives cannot
be read (a broken `coil.toml`, or dependencies not installed), it keeps every
static entry and says which project stopped it.

## Private git

spool stores no credentials. git runs with `GIT_TERMINAL_PROMPT=0`, so a
missing credential fails instead of hanging. Use whatever works for
`git clone`: ssh-agent with `git@host:owner/repo.git`, `GIT_ASKPASS`,
credential helpers, or `url.<base>.insteadOf`.

## Develop

```bash
export COIL="$(./bootstrap.sh --channel edge --coil-only)"   # newest edge coil
./bootstrap.sh    # → target/spool, built with that coil
# To hack on coil-lang itself: ./bootstrap.sh --from-source (COIL_LANG_REF picks the ref)
./target/spool install        # links the stdlib, coil-toml, … (pinned revs in coil.toml)
./target/spool test           # unit tests
./scripts/smoke_all.sh        # end-to-end smoke tests against target/spool
```

`spool.coil` is the entry; modules are under `src/`:

| Module | Role |
|---|---|
| `cli` | argv parsing |
| `proc` | child processes (constant scripts, positional args) |
| `git` | ls-remote, bare cache, worktrees, tree ids |
| `resolve` | constraints, tag/rev picking, pruning, engine checks |
| `sync` | the install/add/update/remove pipeline |
| `lock`, `manifest` | `coil.lock` and `coil.toml` |
| `roots` | `.spool/deps` links and each dependency's module root |
| `lifecycle`, `hooks` | `[scripts]`, include-hooks, trust gate |
| `toolchain` | coil discovery, compile flags |
| `natives`, `report`, `scaffold` | `download`, `tree`/`outdated`, `new`/`init` |
| `render` | `test`/`infect` reports from coil's `--json` events (uses coil-json) |

## Coil quirks this repo works around

- A call to a function declared later in the file fails to typecheck when
  that function's signature names an imported class (`expected Rec, found
  rec::Rec`). Plain forward references work.
- In a function that returns `Result`, a `Result`-typed **parameter** is
  corrupted (for example, its `Err` payload reads as empty). Helpers that
  inspect a `Result` return `bool` instead (see `tests/include.coil`).
- coil-toml panics (index out of bounds) when a document ends right after a
  value with no trailing newline. `decode_manifest` appends one.
- coil-toml `main` predates field-visibility enforcement. Spool pins the
  default-branch commit with the fix.
- Records are tab-joined strings, from when userland class types could not
  cross module boundaries.
