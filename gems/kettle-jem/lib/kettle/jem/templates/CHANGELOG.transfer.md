# kettle-jem Transferable Changelog

This file contains **destination release notes**, not a record of every template
implementation change. Add an entry only when applying the template change
changes behavior, configuration, compatibility, packaging, documentation, or
developer workflow for a destination gem. A replayed entry is intentionally
inserted into that gem's `Unreleased` section and must make it pending for
release. Do not add entries for internal template refactors, merge mechanics,
or other changes with no destination user or developer impact.

`kettle-jem-template-YYYYMMDD-NNN` is a stable replay identifier, not metadata
that exempts the entry from the destination changelog or release state.

An entry may declare destination-only applicability immediately after its
identifier: `[if field=value & other.field!=value]`. Kettle/Jem evaluates these
filters against a fixed project context, never transfers them to a destination
changelog, and rejects unknown fields, values, and operators. Use filters only
for genuine destination applicability boundaries.

Supported `##` sections are the standard Keep-a-Changelog headings: `Added`,
`Changed`, `Deprecated`, `Removed`, `Fixed`, and `Security`.

Available filter fields:
- `profile` (`=` / `!=`): `full`, `monorepo-root`, `monorepo-subgem-package`,
  `monorepo-subgem-release`, `monorepo-subgem-full`, `shim`
- `topology` (`=` / `!=`): `standalone` (includes monorepo roots),
  `monorepo-subproject`
- `version_gem.mode` (`=` / `!=`): `inline`, `dedicated`, `disabled`
- `ruby.min`: version comparisons (`<`, `<=`, `=`, `!=`, `>=`, `>`)
- Booleans (`=true` / `=false`): `engine.jruby`, `engine.truffleruby`,
  `engine.alternates`, `feature.appraisals`, `feature.rubyforum`,
  `feature.rubyforum_project_tag`, `feature.corporate_sponsors`,
  `feature.organization_logo`, `feature.structuredmerge_driver`,
  `feature.dedicated_version_gem`, `workflow.dep_heads`, `workflow.jruby_94`,
  `workflow.duel`

Validate entries after editing with:
`bundle exec rspec spec/integration/readme_changelog_template_spec.rb -e "transfer"`.

## Added

- kettle-jem-template-20261231-001 - Templating now remembers the last template it merged into YAML, TOML,
  JSON, RBS and Bash files (under `applied_templates` in `.structuredmerge/kettle-jem.lock`). Later runs add only what is new in
  the template and keep the project's own additions, changes and removals. The first run records the template and
  leaves existing lists as they are. The `comment_merge_policy` option was removed.

- kettle-jem-template-20261214-001 - Templating now adds new template defaults to `patterns` and `license_eye.dependency_licenses` in `.structuredmerge/kettle-jem.yml`, keeps project-added items, and drops only items the template itself removed (tracked under `config_defaults` in `.structuredmerge/kettle-jem.lock`). Empty `.github/FUNDING.yml` platform values (`open_collective`, `ko_fi`, `liberapay`, `buy_me_a_coffee`) are filled from configured funding values; existing values are never overwritten.

- kettle-jem-template-20261206-002 - New optional `templates.include` / `templates.exclude` config keys layer durable per-project deviations over the template profile's default entries; both are re-applied on every templating run. Typical use: monorepos that lint at the root can exclude member RuboCop configs (`exclude: [.rubocop, .rubocop.yml, .rubocop_rspec.yml]`) without the profile sync restoring them.


- kettle-jem-template-20260720-001 [if feature.corporate_sponsors=true] - READMEs can now display configured
  corporate sponsor logos.
- kettle-jem-template-20260720-005 - README Support & Community links now
  include RubyForum.
- kettle-jem-template-20260726-001 - Projects now include YARD lint
  configuration and documentation dependencies so documentation issues fail
  before generated docs are refreshed.
- kettle-jem-template-20260727-001 - Spec harness documentation now lists the
  RSpec helpers provided by `kettle-test`.
- kettle-jem-template-20260729-005 [if feature.rubyforum_project_tag=true] - Gemspec metadata now publishes this
  project's RubyForum tag as `mailing_list_uri`, and support docs link to the
  tagged RubyForum community alongside Discord.
- kettle-jem-template-20260913-001 - Templating now also surfaces a review
  entry in `dependency_conflicts.resolve` when a direct development
  dependency doesn't support one or more of this project's declared
  `engines:` and has no template-managed modular home (e.g. `sqlite3` on
  `jruby`). Review each entry and pick a resolution per the project's own
  engine support needs.
- kettle-jem-template-20261025-001 [if workflow.duel=true] - Duel performance regression guards: the
  Perf workflow compares each pull request, each push to main, and, on a
  schedule, the last release, and `rake duel` compares local changes, with
  the benchmarks in `duel/`.
- kettle-jem-template-20261203-001 [if topology=monorepo-subproject] - Monorepo subgems now include
  `.rubocop`, `.rubocop.yml`, and `.rubocop_rspec.yml` so local linting matches
  `rubocop-lts`.
- kettle-jem-template-20261217-002 [if profile=monorepo-root] - Monorepo roots now template
  `.github/workflows/coverage.yml` for the family aggregate suite and propagate
  `K_SOUP_COV_MIN_LINE` / `K_SOUP_COV_MIN_BRANCH` thresholds from root `mise.toml`.

## Changed

- kettle-jem-template-20261215-001 - Default CI platforms to Linux for projects without a platform selection; macOS and Windows can be enabled in kettle-jem configuration.
- kettle-jem-template-20261212-003 - Update the generated Discord notifier workflow to pin sarisia/actions-status-discord v1.17.0.

- kettle-jem-template-20260716-002 - Gemspecs now ship fewer repository-only
  files, reducing package noise for downstream packagers.
- kettle-jem-template-20260720-002 - Development Gemfiles now use the released
  `tree_sitter_language_pack` gem 1.13.3 or newer by default.
- kettle-jem-template-20260725-002 - Version specs now use `anonymous_loader` to
  cover `version.rb` without redefining constants, or are removed when version
  specs are not managed for the project.
- kettle-jem-template-20260728-001 [if feature.appraisals=true] - Generated Ruby workflows now use clearer
  setup-ruby-flash planning and can prepare appraisal-only jobs without
  installing the main Gemfile bundle.
- kettle-jem-template-20260801-001 - Generated README gem dashboard links now
  use ClickGems instead of BestGems.
- kettle-jem-template-20261203-002 - Updated `CODE_OF_CONDUCT.md` and README
  badges from Contributor Covenant 2.1 to Contributor Covenant 3.0.
- kettle-jem-template-20261203-003 [if feature.corporate_sponsors=true] - Moved README Corporate Sponsorship
  into its own un-gated `## 🏢 Corporate Sponsorship` section so non-MIT
  projects also display corporate sponsor cards.
- kettle-jem-template-20261203-004 - Development Gemfiles now pass
  `relative_paths: true` to `nomono` (`>= 1.1.20`) so sibling `Gemfile.lock`
  PATH remotes stay relative and checkout-independent.
- kettle-jem-template-20261203-006 [if topology=standalone] - Trimmed generated `AGENTS.md` to ~4k
  characters by removing duplicate sections, a hardcoded local path, and
  IDE-specific tool names.
- kettle-jem-template-20261203-007 [if topology=standalone] - Split non-Linux CI lanes (macOS and
  Windows) out of `.github/workflows/current.yml` into `.github/workflows/platforms.yml`
  (with `fail-fast: false` and `Jitujoshi71/soft-fail`) so macOS runner starvation does not turn the Current MRI badge red.
- kettle-jem-template-20261204-001 [if topology=standalone] - Documented the `autoload` library-loading
  convention and the `kettle-jem`-managed `version.rb` `require_relative` exception in `AGENTS.md`.
- kettle-jem-template-20261204-002 [if topology=standalone] - Gated the `AGENTS.md` `autoload` loading
  guidance on Ruby `>= 3.2` (and single-threaded CLIs), recommending eager `require_relative` (`require` on `< 1.9.2`) for multi-threaded `< 3.2` or TruffleRuby libraries.
- kettle-jem-template-20261206-001 - The modular templating Gemfile now admits `tree_sitter_language_pack` 2.x
  (default requirements `"< 3", ">= 1.16.2"`, was `"~> 1.16", ">= 1.16.2"`), so bundles resolve the TSLP 2.0 alef-generated native binding; TSLP 2.0 requires Ruby >= 3.3, so older Rubies keep resolving 1.x.
- kettle-jem-template-20261207-001 [if topology=standalone] - Documented the changelog and release policy in `AGENTS.md`: user-facing changes require an `## [Unreleased]` entry in `CHANGELOG.md` in the same PR (added via `bundle exec kettle-changelog --add-unreleased-entry`, the only approved method), purely internal changes need no entry, and no release should be proposed or cut when `## [Unreleased]` is empty.
- kettle-jem-template-20261210-003 [if topology=standalone] - Gated `.github/workflows/platforms.yml` pull requests (macOS and Windows) on branch names (`platforms/*`, `macos/*`, `windows/*`, `feature/release*`) or `Release ` PR titles — matching JRuby and TruffleRuby workflows — and documented the branch conventions in `CONTRIBUTING.md`.
- kettle-jem-template-20261216-002 [if workflow.duel=true] - Duel performance regression guards are now enabled by default for `full`-profile gems (opt out with `workflows.duel: false`), seeding a starter `duel/boot_duel.rb` (`duel_process` using `code:` for Duel 0.4.0+) when no `duel/**/*_duel.rb` benchmarks exist yet; existing projects with custom `duel_process` benchmarks should rename `ruby:` to `code:` for Duel 0.4.0.

## Removed

- kettle-jem-template-20261203-005 [if topology=standalone] - Removed retired Tidelift funding links
  and badges; `SECURITY.md` now directs vulnerability reports to GitHub Private
  Vulnerability Reporting.

## Fixed

- kettle-jem-template-20270102-001 - With the updated core, templates can merge a `.gitignore` whose last rule has no newline. Lockfile cleanup keeps comments, blank lines, and unrelated rules.

- kettle-jem-template-20261231-002 - `.gitignore` now ignores `gemfiles/**/*.gemfile.lock` at any depth, so lockfiles written beside modular gemfiles in monorepo subgems are not accidentally committed.

- kettle-jem-template-20261223-001 - Ignore Combustion internal application test logs.

- kettle-jem-template-20261222-001 - `.gitignore` now ignores `Gemfile.local.lock` unanchored at any depth so local-path Bundler lockfiles in standalone gems and monorepo subgems are not accidentally committed.
- kettle-jem-template-20261217-001 - Copyright notices (`LICENSE.md` and related files) collapse author name aliases from kettle-jem's packaged defaults even when this project's `.structuredmerge/kettle-jem.yml` predates them, removing duplicate holder lines for the same person.
- kettle-jem-template-20261216-001 - `README.md` templating removes a stale duplicate `## 🦷 FLOSS Funding` section (with its dangling `OPENCOLLECTIVE-ORGANIZATIONS:END` marker and duplicate `[kettle-readme-backers]` reference) left by kettle-jem 8.0.0, and separates headings glued to a closing HTML tag so they are recognized.
- kettle-jem-template-20261213-002 - Direct-sibling Gemfile wiring now covers sibling gems checked out in a directory with a different name (for example the `ruby-openid` gem in `ruby-openid2/`), passing nomono a `subdirs:` map, so the family `*_DEV` variable resolves them locally.

- kettle-jem-template-20261213-001 - `.gitignore` no longer ignores the main `Gemfile.lock`: templating removes legacy `Gemfile.lock`, `/Gemfile.lock`, and `**/Gemfile.lock` rules, because the lockfile must be committed.

- kettle-jem-template-20261212-006 [if feature.appraisals=true] - Generated `Appraisal.root.gemfile` loads `gemfiles/modular/templating.gemfile` under plain Bundler (`bundle check`/`install`/`update`) when `K_JEM_TEMPLATING=true` or `STRUCTUREDMERGE_DEV` is set, not only inside `generator_only`, so unreleased StructuredMerge siblings resolve outside Appraisal generation.

- kettle-jem-template-20261212-004 [if feature.appraisals=true] - Refresh the appraisal-root lockfile after templating changes direct sibling wiring so release tooling can find the locked nomono bootstrap gem.

- kettle-jem-template-20261212-005 [if feature.appraisals=true] - Generated `Appraisal.root.gemfile` now declares `gem "nomono"` outside the env-gated direct-sibling block (guarded by `!respond_to?(:generator_only)` and skipped below Ruby 3.2, nomono's own floor), so Bundler keeps nomono registry-locked in `Appraisal.root.gemfile.lock` across rewrites in every env while old-Ruby compatibility lanes can still bundle; previously the first plain-env `bundle` run dropped it and release bootstrap isolation failed with `Cannot isolate Gemfile bootstrap "nomono"`.

- kettle-jem-template-20261212-002 - The generated gemspec packages the RBS signature at `sig/<entrypoint_require>.rbs`, the path kettle-jem writes it to; gems whose name differs from their entrypoint (e.g. `ruby-openid` -> `openid`) no longer silently drop the signature from the package.

- kettle-jem-template-20261212-001 - License links in generated `LICENSE.md` and `README.md` percent-encode spaces in license file names (e.g. `Apache%20Software%20License%202.0.md`); raw spaces made the link target an invalid URI and crashed `rake yard` via `yard-relative_markdown_links`.

- kettle-jem-template-20261210-001 [if workflow.duel=true] - Updated `.github/workflows/perf.yml` to pass HEAD's exact version-file Ruby (`steps.baseline.outputs.head_ruby`) to `setup-ruby-flash`, preventing Duel `c.ruby = :version_file` mismatches from floating minor caches or `mise.toml` task lines.

- kettle-jem-template-20261210-002 [if feature.appraisals=true] - Generated env-switched direct-sibling `eval_nomono_gems` wiring into `Appraisal.root.gemfile` (guarded by `!respond_to?(:generator_only)` so Appraisal2 skips it), allowing Bundler updates on `Appraisal.root.gemfile` to resolve unreleased sibling gems when `<FAMILY>_DEV` is set.

- kettle-jem-template-20261209-001 [if profile!=monorepo-root & profile!=shim] - Materialized every Ruby-series bucket and transitive modular gemfile referenced by static modular loaders (`gemfiles/modular/x_std_libs.gemfile`, `gemfiles/modular/rspec.gemfile`, `gemfiles/modular/runtime_heads.gemfile`, etc.), preventing Dependabot `dependency_file_not_found` errors on static `eval_gemfile` scans.

- kettle-jem-template-20261207-002 - Direct-sibling dependency blocks in generated `Gemfile`s indent the nomono bootstrap consistently with the enclosing `if` block; previously only its first line inherited indentation and the rest rendered flush-left, producing `Layout/IndentationConsistency` and `Layout/CommentIndentation` findings.

- kettle-jem-template-20261207-003 - Generated `gemfiles/modular/templating.gemfile` aligns the TSLP requirement branch with the project layout style (indented bodies, aligned `else`/`end`, no space inside hash braces).

- kettle-jem-template-20261207-004 - Generated `gemfiles/modular/style_local.gemfile` no longer ends its `local_gem_requirements` hash with a trailing comma (`Style/TrailingCommaInHashLiteral`).

- kettle-jem-template-20261207-005 - Generated `.simplecov` uses `SimpleCov::Configuration.method_defined?(:cover)`, satisfying RuboCop's `Style/ModuleMemberExistenceCheck`.

- kettle-jem-template-20260802-001 - Devcontainer JSON files now merge as JSONC,
  preserving comments and trailing commas during template updates.
- kettle-jem-template-20260801-004 - Generated organization README logos now
  use GitHub's stable organization avatar endpoint instead of assuming a
  matching Galtzo-hosted asset exists.
- kettle-jem-template-20260801-003 - Generated project metadata and
  documentation now normalize configured underscore hostnames to valid
  hyphenated hostnames.
- kettle-jem-template-20260801-002 - Generated RSpec helpers now normalize
  managed configuration block bindings structurally, preventing mixed block
  parameter names from producing invalid configuration after a merge.
- kettle-jem-template-20260716-001 [if profile=shim] - Shim gems now package `LICENSE.md` instead
  of a missing `LICENSE.txt` file.
- kettle-jem-template-20260720-003 [if feature.structuredmerge_driver=true] - StructuredMerge Git diff driver config now
  uses the installed `smorg-rb` driver command.
- kettle-jem-template-20260720-004 [if engine.alternates=false] - MRI-only projects now omit JRuby and
  TruffleRuby workflow jobs.
- kettle-jem-template-20260725-001 [if engine.alternates=true] - Release pull request branches beginning
  with `feature/release` now run JRuby and TruffleRuby workflows.
- kettle-jem-template-20260726-002 - Generated version files now document their
  version namespace and constants, reducing warning-only YARD lint output.
- kettle-jem-template-20260726-003 - Coverage upload steps now treat Coveralls,
  QLTY, and Codecov as optional, so provider outages do not fail CI when local
  coverage thresholds still pass.
- kettle-jem-template-20260728-002 - Generated RuboCop configs now ignore the
  same `gemfiles/vendor/bundle` tree as `.gitignore`, so vendored dependency
  installs are not reported as project lint debt.
- kettle-jem-template-20260728-003 [if workflow.dep_heads=true & engine.truffleruby=true] - Generated dep-heads workflows now run
  TruffleRuby jobs with current RubyGems and Bundler, avoiding setup failures
  before the test suite starts.
- kettle-jem-template-20260728-004 [if workflow.dep_heads=true & feature.appraisals=true] - Generated dep-heads workflows now use the
  setup-ruby Bundler install path for direct appraisal Gemfiles, avoiding rv
  lockfile parser failures on Git and path dependencies.
- kettle-jem-template-20260728-005 - VersionGem bootstrap now creates the
  missing canonical version spec when a project only has shim namespace version
  specs.
- kettle-jem-template-20260729-001 [if workflow.jruby_94=true] - Generated JRuby 9.4 workflows now use the
  legacy manual bundle install path, avoiding setup-time Bundler full-index
  failures against `gem.coop`.
- kettle-jem-template-20260729-002 [if feature.dedicated_version_gem=true] - VersionGem bootstrap now preserves
  and templates dedicated `version_gem.rb` entrypoints even when the gemspec
  dependency is intentionally omitted, and generated anonymous-loader specs
  cover both `version.rb` and `version_gem.rb`.
- kettle-jem-template-20260729-003 [if ruby.min<2.2] - Old-Ruby gems below the VersionGem runtime
  floor now get managed minimal `version.rb` files and anonymous-loader version
  specs without adding `version_gem`.
- kettle-jem-template-20260730-001 - Gemspec package file enumeration now runs
  relative to the gemspec directory, so release package contents stay correct
  even when the gemspec is loaded from another working directory.
- kettle-jem-template-20261204-003 [if ruby.min<2.3] - Replaced safe navigation (`spec&.version`) in `gemfiles/modular/style_local.gemfile` with Ruby 2.0-compatible guard clauses so RuboCop-LTS no longer reports `Lint/Syntax` errors on projects targeting Ruby < 2.3.
- kettle-jem-template-20261224-001 [if workflow.duel=true] - Removed `gemfiles/modular/duel.gemfile` from the root `Gemfile` (keeping Duel in the `perf` appraisal / `gemfiles/perf.gemfile`) so Dependabot can resolve bundles on gems with `required_ruby_version` below Ruby 3.3.
