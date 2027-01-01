# Changelog

## Unreleased

## 3.1.1 (2027-01-01)

- fix: `alt-text.filter` no longer causes the warning Q-11-7 about `FloatRefTarget` on each page that Quarto 2 renders. (#80)
- fix: `alt-text.filter` no longer warns on Quarto 2 about the images of a figure div that has a `fig-alt`. (#82)
- fix: On Quarto 1, `alt-text.filter` now gives the `fig-alt` of a figure div to its images. Before, an HTML page had the text only on the `<div>`, where a screen reader does not read it. (#83)
- fix: On Quarto 1, `alt-text.filter` now keeps the description of an image in a line of text as its alt text, also in a figure with no `fig-alt`. (#84)
- docs: The reference now says that Quarto 2 ignores the `head` of a dependency in `html.ensure_html_dependency`, and names the function to use in its place.

## 3.1.0 (2027-01-01)

- feat: `engine.is_quarto_1` and `engine.is_quarto_2` tell which Quarto runs a filter, for code that has to differ between the two.

## 3.0.0 (2026-12-31)

- feat: `logging.fail` writes an error message and ends the render with exit status 1, on Quarto 1 and Quarto 2.
- refactor: Remove `logging.log_error`, because an error that lets the render continue gives a different exit status on each engine. Use `logging.log_warning` when the render can continue, and `logging.fail` when it cannot.
- refactor: `schema-check.lua` now reports every finding as a warning, so a wrong option no longer makes Quarto 2 end with exit status 1. Strict mode still ends the render, and now shows every finding of a shortcode on Quarto 2.

## 2.24.0 (2026-12-31)

- feat: `schema_check.shortcode` takes an optional third argument, a function that returns the content to keep when `enabled` is `false`. Without it, a shortcode that is off still prints nothing. (#72)
- docs: The reference now says that Quarto 2 writes the page and ends with exit status 1 when a filter or a shortcode logs an error. Quarto 1 ends with exit status 0.

## 2.23.0 (2026-12-30)

- feat: `git.parse_remote_url` reads the repository path from a remote address.
- feat: `string.json_for_script` writes a Lua value as JSON that is safe inside a `<script>` element. (#70)
- fix: `git.get_repository` no longer returns the remote address, with any password or token in it, when it cannot read the name. It now reads names with a dot and keeps every GitLab subgroup, and uses the same parser on every system.
- fix: On Quarto 2, `engine.document_dir` now returns the right folder in a filter that runs after `quarto` in Typst, Word and the other formats that Pandoc writes. When no route gives that folder, it returns `nil` and a reason, and `git.get_repository` returns `nil` too.
- fix: `vendor.sh --sync` now checks a whole manifest, as `--set` and `--update` do, before it writes or removes any file. A source name can no longer point outside `_vendor/`, and a source with no `licence` is now refused. (#69)
- fix: `string.escape_typst` now escapes every character that Typst reads as markup, so the text prints as it is. Before, it escaped only `#`, and a backslash in front of it cancelled that. (#70)
- fix: `string.escape_latex` now prints a backslash without a stray `{}` after it. It also keeps `<`, `>`, `|`, straight single quotes, backticks and double hyphens as they are. (#70)
- fix: `string.escape_js_string` now escapes every `<`, so a text with `<!--` no longer hides the rest of the page. (#70)
- docs: The reference now says that `engine.brand` gives the brand in every filter from Quarto 2.0.56.
- perf: `embedded.load` reads the Quarto version once, and no longer at each call of a bundled filter. A page with many bundled filters renders a little faster.

## 2.22.0 (2026-12-23)

- feat: `embedded.load` now loads bundled filters on Quarto 2. The new option `quarto2 = false` skips a filter that does not run there yet, with a warning.
- fix: On Quarto 2, `engine.use_latex_package` now adds the package to the header of a LaTeX document, and no longer returns a reason.
- fix: `engine.pdf_engine` takes the document metadata. On Quarto 2, it then returns `lualatex` when the document sets no engine, which is what Quarto 2 builds with.
- fix: On Quarto 2, `engine.document_has_brand` ignores a `_brand.yml` file that no `brand` key names, as Quarto 2 does.
- fix: On Quarto 2, `engine.string_to_blocks` reads the source with `pandoc.read`. Callouts and shortcodes work when a filter returns the blocks, but still not when a shortcode returns them.
- fix: Modules find their siblings the same way on both engines. On Quarto 2, this needs a version that has the Lua `debug` library.
- fix: On Quarto 2, when strict mode stops a render in a filter, the log now shows every finding. In a shortcode, it still shows only the first one.
- docs: Each function that depends on the Quarto version now says why in its comment. It also says whether the difference is a workaround, by design or undecided, and when the code can be removed.

## 2.21.1 (2026-12-17)

- fix: On Quarto 1, the `project_*` functions of `engine` give the same value for a page from the freeze cache as for a fresh page. They ignore a `QUARTO_EXECUTE_INFO` file that belongs to another page, and read `_quarto.yml` and the active profiles when no file belongs to the page.

## 2.21.0 (2026-12-13)

- feat: `embedded.load` takes a `before` option, a list of filter names that the bundled filter runs before. It warns when the project copy that replaces the bundled filter runs after one of them.

## 2.20.0 (2026-12-13)

- fix: `git.get_repository` reads the remote of the repository that holds the document, not the one that holds the working directory of the render. Quarto 2 does not change the working directory to the document directory. `git.lua` now needs `engine.lua` beside it.
- feat: Add engine routes for APIs that Quarto 2 does not have yet: markdown parsing, decorated code blocks, bundled resources, HTML dependency heads, brand, LaTeX packages and version parts.

## 2.19.0 (2026-12-04)

- feat: Add `colour.luminance` and `colour.contrast_ratio`, which compute the WCAG relative luminance and contrast ratio of hex colours.
- feat: Add the `alt-text` module, which warns once for each figure or image that has no alt text. The extension passes its own name as the warning prefix.

## 2.18.0 (2026-12-02)

- feat: `guard` takes `options.ungated`, a list of handler names that run even when the extension is off. Use it for a `Meta` handler that sets up a feature that stays on.
- feat: Add `engine.project_metadata`, which returns the `website` and `book` maps as plain Lua tables on Quarto 1 and Quarto 2.
- feat: On Quarto 1, the `project_*` functions of `engine` return the reason `QUARTO_EXECUTE_INFO is unset` when the variable is unset or empty, for example on a page from the freeze cache.

## 2.17.0 (2026-12-02)

- feat: `options` warns when a document still sets `extensions.<name>` for a schema that names `optionsKey`. The warning names the key to use, so the old block is no longer dropped without a word.

## 2.16.0 (2026-12-02)

- feat: Add `Checker:enabled`, `guard` and `shortcode`, which turn an extension off when its `enabled` option is `false`, and read options from the schema `optionsKey`. Needs Quarto Wizard schema 2.6.0, which `vendor.sh --declare` now pins.

## 2.15.1 (2026-12-01)

- fix: A module loads its siblings outside a Quarto filter, such as in a `quarto pandoc lua` test runner, when its path has a dot, such as `.worktrees/` or `../`. A Quarto filter already loaded them.
- docs: Add a social card to the documentation site.

## 2.15.0 (2026-12-01)

- feat: Add `Checker:element`, strict mode through `QUARTO_SCHEMA_STRICT`, and a result from `Checker:call`. `Checker:element` needs Quarto Wizard schema 2.5.0, and `vendor.sh --declare` now pins that release.

## 2.14.0 (2026-11-26)

- fix: `extract_div` walks the blocks with `Div:walk`, which Quarto 2 supports, instead of `pandoc.walk_block`.
- feat: Add the `engine` module, whose functions give the same value in Quarto 1 and Quarto 2 for project values, the document directory, the slide level and output checks.

## 2.13.0 (2026-11-18)

- feat: `embedded.load` takes `options.plugin` and `options.shortcode`, which warn when a project copy would run its Reveal.js plugin or its shortcodes with the bundled filter.

## 2.12.0 (2026-11-17)

- feat: Ship `vendor.sh` and its source catalogue with each release, so an extension can declare, fetch, check and update the modules with one command. (#29)
- fix: `embedded.lua` skips a bundled filter only when the page runs the project's copy, so a copy that `filters` does not name no longer turns the bundled filter off. It also matches folder names exactly, and compares paths by whole components.

## 2.11.0 (2026-11-16)

- feat: Add `embedded.lua`, which loads a filter that an extension bundles and skips it when the project has its own copy of the same extension. (#27)

## 2.10.0 (2026-11-11)

- feat: `ensure_html_dependency` now reads the extension version from `_extension.yml` when you leave out `version`, so the dependency folder changes with each release. The new `get_extension_version` returns that version, and raises an error when the manifest has none, so a filter outside `_extensions` must pass `version`.

## 2.9.0 (2026-11-06)

- feat: Add `remove_sections`, which removes each section whose header matches a predicate and returns the kept and the removed blocks.

## 2.8.0 (2026-10-29)

- feat: `get_project_metadata` returns the `QUARTO_EXECUTE_INFO` path as a third value with each reason, so a caller can name the file without reading the variable again. Its four reasons are now a stable API that callers can compare against. (#21)

## 2.7.0 (2026-10-29)

- feat: Add `get_project_metadata`, which returns the project's `format.metadata` table from the `QUARTO_EXECUTE_INFO` file. When the file is set but can't be used, it returns `nil` and a short reason, so each extension can stay silent or warn in its own words. (#19)
- feat: `get_project_repo_url` takes an optional `format_meta` table. An extension that has already read the project metadata no longer reads the file a second time. (#19)
- fix: `get_project_repo_url` returns `nil` when `QUARTO_EXECUTE_INFO` holds JSON that isn't an object. It used to raise an error and stop the filter. (#19)

## 2.6.0 (2026-10-26)

- feat: Add `Checker:cells`, which checks the comment-pipe options of one code cell against the `cells` section and returns what they resolve to. It needs Quarto Wizard schema 2.3.0 or newer, whose validator provides `validate_cells`. (#16)

## 2.5.1 (2026-10-18)

- fix: Load sibling modules on q2, which has no `debug` library. An extension that vendors the modules no longer stops there with a shortcode script error. (#12)

## 2.5.0 (2026-09-12)

- feat: Add `Checker:format`, which checks one output format's options against the `formats` section and returns what they resolve to. It needs Quarto Wizard 3.6.0 or newer, whose `validate_format` reads the top level of the metadata where Quarto puts them.

## 2.4.0 (2026-09-09)

- feat: Add `Checker:option`, which returns the value the schema resolves an option to. An extension no longer decides for itself what counts as true, so `enabled: no` means the same thing in every extension.
- feat: Add `Checker:attributes`, which checks one element's attributes against the `attributes` section and returns what they resolve to. Both the element's own group and `_any` apply, the named group last.
- docs: State that `Checker:options` reads the metadata of its first call only. A later call returns what the first call resolved, so a caller that needs a second document checked builds a second checker.

## 2.3.0 (2026-09-07)

- refactor: Remove the `@version` line from the header of every module. The release no longer stamps a version into a module, so the bytes of a module now change only when its code changes.

## 2.2.0 (2026-09-06)

- fix: The `schema-check` module could not find the schema of an extension whose entry points are in a subdirectory. `new` now takes the schema path as an optional third argument, and it still reads `_schema.yml` when the argument is absent.

## 2.1.0 (2026-09-06)

- feat: Add the `schema-check` module. It checks a document and a shortcode call against the extension's `_schema.yml`, and it reports what it finds.

## 2.0.0 (2026-09-05)

- refactor: Move `has_extension` and `is_markdown` from the `lookup` module into the `paths` module. Both functions ask a question about a path, so `paths` is where they belong. A consumer that called `lookup.has_extension` or `lookup.is_markdown` must call the same function on `paths`.

## 1.0.0 (2026-08-26)

- feat: Initial release.
