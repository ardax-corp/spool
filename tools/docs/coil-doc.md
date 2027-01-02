# `coil doc`

`coil doc` re-execs `coil-doc` (crate `coil-doc/`), like `coil fmt` and `coil-fmt`; the helper runs on its own too. It reads `.coil` sources with the parser only (no typechecking), so a project that does not compile still gets docs.

## Pipeline

1. **Extract** (`src/extract.rs`): each file's AST to `RawItem`s: name, kind, signature as written (no docs, attributes, body or contracts), generics, parameters with their own `///` lines, return type, clauses (`uses`, `where`, `requires`, `ensures`), class invariants, members, `#[derive]`s, `pub use` re-exports, and the file's `//!` module docs.
2. **Library** (`src/library.rs`): files to modules (`root/a/b.coil` is `a::b`; `--builtins` adds the compiler's virtual-module stubs and embedded Coil modules, which `src/builtins.rs` gets from the installed coil (`coil builtin-docs`, JSON), or reads both from a coil-lang checkout), impl blocks merged into their types (also across files of a library), overloads grouped, derives as trait impls, module intros. What is API: an item with `///`, every item of a doc stub, and a type that documented API names (to a fixpoint). `#[doc(hidden)]` hides items including `const` and `static let` bindings, fields and enum variants. In packages, a `// Internal` comment with no `///` docs also hides an item or member. Both rules apply even with `--all`, which includes other undocumented items. Names starting `__` never show.
3. **Assemble** (`src/assemble.rs`): ids (`lib/module::Item`, members `lib/module::Item::member`), page paths, and links. Inline code in docs that names an item becomes `[`code`](item:<id>)`. Names resolve in the current type, the current module, auto-imported modules, parent-relative paths (`fs::read` from `io`), then the libraries a library depends on (`deps`), as the website generator did. Parameter names are not linked. Trait implementors and re-export targets are filled in.
4. **Render** (`src/render.rs`, `src/theme.rs`, `src/markup.rs`): the model through a theme's minijinja templates. `--format json` writes the model itself (`model.rs`, `schema_version`).

## Themes

A theme is a directory with `theme.toml` and templates: `module.j2`, `item.j2`, optionally `member.j2` (pages for methods) and `index.j2`, plus anything they include, and `static/` files copied to the output. Built in: `default` (HTML: sidebar, search over `static/search-index.js`, light and dark, colors as CSS custom properties), `markdown`, `man` (`man3/<path>.3coil`). `coil doc theme NAME DIR` copies one out to edit. `extends = "markdown"` in a theme's `theme.toml` inherits templates and settings; `--templates DIR` overrides single templates of any theme.

`theme.toml`: `format` (html, markdown, man: what the `docs` filter produces), `extension`, `links` (`relative` file links, or `absolute`: the library's `base_url` plus the page path), `search`, `[files]` name patterns (`{page}`, `{qualified}`, `{module}`), `[[extra]]` templates rendered once (the website's `sources.json`), `[vars]` defaults.

Template context: `docset`, `library`, `module`, `item`, `member`, `file`, `root`, `order`, `vars`, `css`, `title`. Filters: `docs` (doc Markdown in the theme's format, `item:` links resolved), `inline`, `plain`, `unlink`, `first_sentence`, `cell`, `json`, `highlight`, `anchor`, `split`, `roff`, `roff_text`. Functions: `url(id)`, `label(id)`, `page_of(id)`, `lookup(id)`, `asset(path)`.

## Configuration

`coil-doc.toml` (or `--config`): `[output]` (dir, format, theme, templates, css, title, clean, all), `[theme.vars]`, and `[[library]]` (key, name, origin, root, files, repo_dir, repo, commit, source_url, intros, deps, builtins, auto_modules, out, base_url, vars, all). Flags override the file. Several libraries in one run share one link index, so a package's docs link into the standard library's.

## Terminal

`coil doc show NAME` renders the Markdown theme's page for one item and formats it for the terminal (`markup::to_ansi`), through `$PAGER` (default `less -R`) when stdout is a terminal; `NO_COLOR` turns colors off. `coil doc search WORDS` ranks names and summaries. Both read the builtins plus `--root [NAME=]DIR` directories (spool passes the project's). A build takes `--root` too: each one is a dependency library documented beside the project (after the builtins, as `lang`, when `--builtins` is given), and the project's docs link into them; `spool doc` passes the stdlib and every package this way. `--dep [FROM/]NAME:PREFIX` marks a library FROM (the project when left out) imports under a prefix: FROM's docs link `PREFIX::path` into NAME and reach NAME through the prefix only, and `show` takes the prefixed spelling (coil-lang `docs/internals/packages.md`, "Tools").

## The generator in Coil

[`tools/doc`](../doc) is the same command in Coil, on the parser of coil-lang's
`self-hosted/syntax`. It takes the same options, configuration and themes, and
writes the same pages and the same JSON. Its modules:

| Module | Holds |
|--------|-------|
| `reference::extract`, `reference::docs` | the declarations of a file; its `///` docs |
| `reference::builtins`, `reference::library` | the built-ins; files to a library |
| `reference::assemble`, `reference::model` | ids, pages and links; the model and its JSON |
| `reference::check`, `reference::find` | `--check`; `show` and `search` |
| `template::*` | the Jinja templates of themes: values, expressions, statements, filters |
| `markdown::*` | Markdown to HTML, roff and terminal text |
| `theme`, `config`, `settings` | themes, `coil-doc.toml`, and reading either |
| `pages` | the model through a theme, to files |
| `options`, `command` | the command line |

What it does otherwise than the Rust one:

- Messages about wrong arguments have their own wording, and a flag may be
  given twice.
- The templates have what Jinja themes use of minijinja: `if`, `for`, `set`,
  `macro`, `call`, `filter`, `with`, `block`, `extends`, `include`, `import`,
  and its filters and tests. A mistake in one names the page, the file and the
  line.
- HTML takes about 3 ms for a page, where the Rust one takes 0.5 ms. Most of it
  is the sidebar, which each page of the default theme has in full.
- `--clean` also refuses a directory that the home directory, or the one it runs
  in, is somewhere under.

## Doc-tests

Doc-tests stay in `coil test`. A ` ```compile_fail ` example passes when it does not compile (`parser::doc_examples::ExampleMode::CompileFail`).
