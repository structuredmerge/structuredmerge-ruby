# Changelog

[![SemVer 2.0.0][📌semver-img]][📌semver] [![Keep-A-Changelog 1.0.0][📗keep-changelog-img]][📗keep-changelog]

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog][📗keep-changelog],
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html),
and [yes][📌major-versions-not-sacred], platform and engine support are part of the [public API][📌semver-breaking].
Please file a bug if you notice a violation of semantic versioning.

[📌semver]: https://semver.org/spec/v2.0.0.html
[📌semver-img]: https://img.shields.io/badge/semver-2.0.0-FFDD67.svg?style=flat
[📌semver-breaking]: https://github.com/semver/semver/issues/716#issuecomment-869336139
[📌major-versions-not-sacred]: https://tom.preston-werner.com/2022/05/23/major-version-numbers-are-not-sacred.html
[📗keep-changelog]: https://keepachangelog.com/en/1.0.0/
[📗keep-changelog-img]: https://img.shields.io/badge/keep--a--changelog-1.0.0-FFDD67.svg?style=flat

## [Unreleased]

### Added

- Templating remembers the last template it merged into a file, under `applied_templates` in `.structuredmerge/kettle-jem.lock`, for YAML, TOML, JSON, RBS and Bash files with `strategy: merge`. The next run merges three ways and brings only what is new in the template. What the project added, changed or removed stays, and a repeated run changes nothing.

### Changed

- **BREAKING**: With a remembered template, a value the project changed stands under `preference: template` too. `preference` decides only the first run, which has no remembered template. That run leaves the items of a list the project already has as they are, because a missing item cannot be told from a removed one.
- YAML, JSON, RBS and Bash templates are merged by the core walk instead of `SmartMerger`. JSON5 files keep their own quotes and layout.
- The first run into an existing RBS or Bash file keeps the project's side whatever `preference` says, as TOML files do.
- Growing config lists are covered by the remembered template. `config_defaults` in the lock is read once, by the first run without one, and no longer written.

### Deprecated

### Removed

- **BREAKING**: The `comment_merge_policy` option. A comment the project removed is remembered like anything else.

### Fixed

- Member CI builds the same pinned core revision as the family jobs and reruns when that pin changes.

- `.gitignore` templating accepts a final rule without a newline with the updated core. Lockfile cleanup uses structural edits and preserves comments, blank lines, and unrelated patterns, including escaped whitespace.

- `.gitignore.example` ignores `gemfiles/**/*.gemfile.lock` at any depth. The rule was anchored to the repository root, so at a monorepo root it never matched `gems/*/gemfiles/`, and release tooling committed the stray lockfiles.

### Security

## [8.1.0] - 2026-12-24

- TAG: [kettle-jem-v8.1.0][8.1.0t]
- COVERAGE: 94.20% -- 12988/13788 lines in 18 files
- BRANCH COVERAGE: 78.40% -- 5750/7334 branches in 18 files
- 23.36% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.30 -> >= 1.0.31)
  - kettle-dev (>= 3.1.50 -> >= 3.1.51)
  - kettle-drift (>= 1.0.26 -> >= 1.0.27)
  - kettle-family (>= 1.3.84 -> >= 1.3.87)
  - kettle-soup-cover (>= 3.0.23 -> >= 3.0.24)
  - kettle-sponsors (>= 2.0.7 -> >= 2.0.8)
  - kettle-test (>= 2.0.37 -> >= 2.0.38)
  - nomono (>= 1.1.26 -> >= 1.1.28)
  - rspec-stubbed_env (>= 1.0.21 -> >= 1.0.22)
  - yard-fence (>= 0.9.13 -> >= 0.9.14)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - codecov/codecov-action v7.1.1 (303a32d7a59b442fa8d48b6a1cc6825c09c847a5) -> v7.2.0 (84b928902c8a96b3233d9019a0c1384c2a593d32)

- [kc] kettle-jem/template: updated 6 project files since the last release:
  - code and tests (1)
  - dependencies (3)
  - documentation (1)
  - workflows (1)

- Share the major and minor version of the other StructuredMerge gems, starting with 8.1.0. Patch versions may still differ.

### Fixed

- Show warnings in quiet mode, avoid seeding nonexistent kettle-drift conflicts, preserve one copy of dependency conflict documentation, and ignore internal test logs.

- kettle-jem-template-20261223-001 - Ignore Combustion internal application test logs.

- Retry Bundler 4 `Bundler::GemspecError` missing/broken git-gemspec races and hold a shared flock (`LOCK_SH`) on non-mutating Bundler steps and probes

- Stop injecting `gemfiles/modular/duel.gemfile` into root `Gemfile` (and strip previously templated entries), keeping Duel in the `perf` appraisal so Dependabot can resolve bundles on gems with `required_ruby_version` below Ruby 3.3 (#256)

## [8.0.9] - 2026-12-22

- TAG: [kettle-jem-v8.0.9][8.0.9t]
- COVERAGE: 94.19% -- 12981/13782 lines in 18 files
- BRANCH COVERAGE: 78.39% -- 5747/7331 branches in 18 files
- 23.36% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - duel (>= 0.4.0 -> >= 0.5.0)
  - kettle-family (>= 1.3.83 -> >= 1.3.84)
  - rbs (>= 4.3.0 -> >= 4.4.0)

## [8.0.8] - 2026-12-22

- TAG: [kettle-jem-v8.0.8][8.0.8t]
- COVERAGE: 94.18% -- 12980/13782 lines in 18 files
- BRANCH COVERAGE: 78.39% -- 5747/7331 branches in 18 files
- 23.36% documented

### Added

- Support `workflows.current.matrix_include` in `.structuredmerge/kettle-jem.yml` for extra `current.yml` matrix rows, and emit a warning with line ranges whenever `accept_template` discards freeze-blocked content ([#238](https://github.com/structuredmerge/structuredmerge-ruby/issues/238))

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - anonymous_loader (>= 0.1.6 -> >= 0.1.7)
  - debug (>= 1.12.0 -> >= 1.13.3)
  - kettle-family (>= 1.3.82 -> >= 1.3.83)
  - version_gem (>= 1.1.18 -> >= 1.1.19)

- [kc] kettle-jem/template: updated 8 project files since the last release:
  - code and tests (1)
  - dependencies (6)
  - documentation (1)

### Fixed

- Generated gemspecs that keep the legacy (< 3.1) version loader now skip loading `version.rb` when it is missing, so Dependabot can evaluate them. Its bundler updater copies only the gemspec, Gemfile and lockfile and rewrites `spec.version` to a literal, and the unguarded top-level `Kernel.load` failed every update with `dependency_file_not_evaluatable`.

- Add unanchored `Gemfile.local.lock` to the `.gitignore.example` template so local-path Bundler lockfiles in standalone gems and monorepo subgems are ignored.

- kettle-jem-template-20261222-001 - `.gitignore` now ignores `Gemfile.local.lock` unanchored at any depth so local-path Bundler lockfiles in standalone gems and monorepo subgems are not accidentally committed.

## [8.0.7] - 2026-12-17

- TAG: [kettle-jem-v8.0.7][8.0.7t]
- COVERAGE: 94.15% -- 12899/13701 lines in 18 files
- BRANCH COVERAGE: 78.37% -- 5711/7287 branches in 18 files
- 23.33% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - anonymous_loader (>= 0.1.5 -> >= 0.1.6)
  - version_gem (>= 1.1.17 -> >= 1.1.18)

- Make Duel performance regression guards opt-out (`default: true`) for `full`-profile gems (opt out via `workflows.duel: false`) and seed a Ruby 1.8-compatible starter `duel/boot_duel.rb` (`duel_process "boot: require <entrypoint>", :code => %(require "<entrypoint>")`) when no `duel/**/*_duel.rb` benchmarks exist yet ([structuredmerge-ruby#225](https://github.com/structuredmerge/structuredmerge-ruby/issues/225)).

- [kc] kettle-jem/template: updated 10 project files since the last release:
  - code and tests (1)
  - dependencies (8)
  - documentation (1)

- kettle-jem-template-20261215-001 - Default CI platforms to Linux for projects without a platform selection; macOS and Windows can be enabled in kettle-jem configuration.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - debug (>= 1.11.2 -> >= 1.12.0)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - actions/checkout v6.0.3 (df4cb1c069e1874edd31b4311f1884172cec0e10) -> v7.0.1 (3d3c42e5aac5ba805825da76410c181273ba90b1)
  - ruby/setup-ruby v1.313.0 (89f90524b88a01fe6e0b732220432cc6142926af) -> v1.349.0 (d04e0ade5751d863a3a446549819cebffb0a6973)

### Fixed

- README templating repairs duplicate `## 🦷 FLOSS Funding` sections: a heading glued to a closing HTML tag (such as `</details>`) was swallowed by the CommonMark HTML block, so 8.0.0 inserted a second section beside the legacy one; the stale section is now removed and the heading separated ([#223](https://github.com/structuredmerge/structuredmerge-ruby/issues/223))

- Copyright notices apply the packaged config template's `author_aliases` as defaults, so projects bootstrapped before an alias was added (for example `|7eter l-|. l3oling`) no longer list one person twice

- kettle-jem-template-20261213-001 - `.gitignore` no longer ignores the main `Gemfile.lock`: templating removes legacy `Gemfile.lock`, `/Gemfile.lock`, and `**/Gemfile.lock` rules, because the lockfile must be committed.

- kettle-jem-template-20261213-002 - Direct-sibling Gemfile wiring now covers sibling gems checked out in a directory with a different name (for example the `ruby-openid` gem in `ruby-openid2/`), passing nomono a `subdirs:` map, so the family `*_DEV` variable resolves them locally.

- kettle-jem-template-20261216-001 - `README.md` templating removes a stale duplicate `## 🦷 FLOSS Funding` section (with its dangling `OPENCOLLECTIVE-ORGANIZATIONS:END` marker and duplicate `[kettle-readme-backers]` reference) left by kettle-jem 8.0.0, and separates headings glued to a closing HTML tag so they are recognized.
- kettle-jem-template-20261217-001 - Copyright notices (`LICENSE.md` and related files) collapse author name aliases from kettle-jem's packaged defaults even when this project's `.structuredmerge/kettle-jem.yml` predates them, removing duplicate holder lines for the same person.

### Added

- Template monorepo-root `.github/workflows/coverage.yml` for family aggregate coverage, propagating `K_SOUP_COV_MIN_LINE` and `K_SOUP_COV_MIN_BRANCH` from root `mise.toml`

- kettle-jem-template-20261214-001 - Templating now adds new template defaults to `patterns` and `license_eye.dependency_licenses` in `.structuredmerge/kettle-jem.yml`, keeps project-added items, and drops only items the template itself removed (tracked under `config_defaults` in `.structuredmerge/kettle-jem.lock`). Empty `.github/FUNDING.yml` platform values (`open_collective`, `ko_fi`, `liberapay`, `buy_me_a_coffee`) are filled from configured funding values; existing values are never overwritten.

## [8.0.6] - 2026-12-15

- TAG: [kettle-jem-v8.0.6][8.0.6t]
- COVERAGE: 94.13% -- 12841/13642 lines in 18 files
- BRANCH COVERAGE: 78.27% -- 5669/7243 branches in 18 files
- 23.26% documented

### Added

- Three-way merge of `.structuredmerge/kettle-jem.yml` default lists (`patterns` keyed by `path`, `license_eye.dependency_licenses` keyed by `name`) using a `config_defaults` base recorded in `kettle-jem.lock`; edits are surgical line insertions/removals that preserve comments and formatting.
- Fill empty `.github/FUNDING.yml` platform values from configured funding facts without overwriting existing values.

### Changed

- Template apply now warns on stderr when a configured plugin cannot be loaded, instead of silently skipping its changes.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - duel (>= 0.3.2 -> >= 0.4.0)
  - kettle-changelog (>= 1.0.29 -> >= 1.0.30)
  - kettle-dev (>= 3.1.49 -> >= 3.1.50)
  - kettle-drift (>= 1.0.25 -> >= 1.0.26)
  - kettle-family (>= 1.3.81 -> >= 1.3.82)
  - kettle-soup-cover (>= 3.0.22 -> >= 3.0.23)
  - kettle-sponsors (>= 2.0.6 -> >= 2.0.7)
  - kettle-test (>= 2.0.36 -> >= 2.0.37)
  - nomono (>= 1.1.25 -> >= 1.1.26)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - github/codeql-action/analyze v4.39.6 (819595899d1cfe1cc8699600736abce75d59edb3) -> v4.39.7 (536ab0cf61cdc964bbc218ac93b5274e7c297b2c)
  - github/codeql-action/autobuild v4.39.6 (819595899d1cfe1cc8699600736abce75d59edb3) -> v4.39.7 (536ab0cf61cdc964bbc218ac93b5274e7c297b2c)
  - github/codeql-action/init v4.39.6 (819595899d1cfe1cc8699600736abce75d59edb3) -> v4.39.7 (536ab0cf61cdc964bbc218ac93b5274e7c297b2c)
  - marocchino/sticky-pull-request-comment v4.0.0 (ce9fea08e4be7d9049893dc16adce10d344b6b2c) -> v4.0.2 (c3e6139e1aa911ef0265c0fbefdcf036f68acdfe)

- Default CI platform selection to Linux; macOS and Windows can be explicitly enabled.

### Fixed

- `kettle-jem install`'s bundled handoff keeps `K_JEM_TEMPLATING=true` when templating was requested, so configured plugins (kettle-drift, kettle-sponsors) load from the templating bundle; previously, outside local-path (`*_DEV`) mode the handoff could not load them and silently dropped their output (e.g. the kettle-drift Rakefile tasks).

## [8.0.5] - 2026-12-14

- TAG: [kettle-jem-v8.0.5][8.0.5t]
- COVERAGE: 94.13% -- 12758/13554 lines in 18 files
- BRANCH COVERAGE: 78.16% -- 5622/7193 branches in 18 files
- 23.07% documented

### Changed

- [kc] kettle-jem/template: updated 12 project files since the last release:
  - code and tests (1)
  - dependencies (10)
  - documentation (1)

- kettle-jem-template-20261212-003 - Update the generated Discord notifier workflow to pin sarisia/actions-status-discord v1.17.0.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.1.48 -> >= 3.1.49)
  - kettle-family (>= 1.3.79 -> >= 1.3.81)
  - kettle-sponsors (>= 2.0.5 -> >= 2.0.6)
  - kettle-test (>= 2.0.35 -> >= 2.0.36)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - sarisia/actions-status-discord v1.17.0 (485f8b89deae0f74947707ce06b866d96b11cbe9) -> v1.17.1 (6503b7955d5dbd166d3800b17ebdb5e0cb965443)

### Fixed

- Direct-sibling discovery finds a sibling gem by gemspec name when its directory name differs (e.g. `ruby-openid` in `ruby-openid2/`) and emits `subdirs:` for nomono, instead of silently skipping it. Unreadable sibling entries are skipped.

- kettle-jem-template-20261209-001 - Materialized every Ruby-series bucket and transitive modular gemfile referenced by static modular loaders (`gemfiles/modular/x_std_libs.gemfile`, `gemfiles/modular/rspec.gemfile`, `gemfiles/modular/runtime_heads.gemfile`, etc.), preventing Dependabot `dependency_file_not_found` errors on static `eval_gemfile` scans.

- kettle-jem-template-20261210-002 - Generated env-switched direct-sibling `eval_nomono_gems` wiring into `Appraisal.root.gemfile` (guarded by `!respond_to?(:generator_only)` so Appraisal2 skips it), allowing Bundler updates on `Appraisal.root.gemfile` to resolve unreleased sibling gems when `<FAMILY>_DEV` is set.

- kettle-jem-template-20261212-001 - License links in generated `LICENSE.md` and `README.md` percent-encode spaces in license file names (e.g. `Apache%20Software%20License%202.0.md`); raw spaces made the link target an invalid URI and crashed `rake yard` via `yard-relative_markdown_links`.

- kettle-jem-template-20261212-002 - The generated gemspec packages the RBS signature at `sig/<entrypoint_require>.rbs`, the path kettle-jem writes it to; gems whose name differs from their entrypoint (e.g. `ruby-openid` -> `openid`) no longer silently drop the signature from the package.

- kettle-jem-template-20261212-004 - Refresh the appraisal-root lockfile after templating changes direct sibling wiring so release tooling can find the locked nomono bootstrap gem.

- kettle-jem-template-20261212-005 - Generated `Appraisal.root.gemfile` now declares `gem "nomono"` outside the env-gated direct-sibling block (guarded by `!respond_to?(:generator_only)` and skipped below Ruby 3.2, nomono's own floor), so Bundler keeps nomono registry-locked in `Appraisal.root.gemfile.lock` across rewrites in every env while old-Ruby compatibility lanes can still bundle; previously the first plain-env `bundle` run dropped it and release bootstrap isolation failed with `Cannot isolate Gemfile bootstrap "nomono"`.

- kettle-jem-template-20261212-006 - Generated `Appraisal.root.gemfile` loads `gemfiles/modular/templating.gemfile` under plain Bundler (`bundle check`/`install`/`update`) when `K_JEM_TEMPLATING=true` or `STRUCTUREDMERGE_DEV` is set, not only inside `generator_only`, so unreleased StructuredMerge siblings resolve outside Appraisal generation.

- `.gitignore` merge drops legacy rules that ignore the main `Gemfile.lock` (`Gemfile.lock`, `/Gemfile.lock`, `**/Gemfile.lock`) instead of keeping them, so templating enforces a committed lockfile.

## [8.0.4] - 2026-12-12

- TAG: [v8.0.4][8.0.4t]
- COVERAGE: 94.13% -- 12740/13535 lines in 18 files
- BRANCH COVERAGE: 78.14% -- 5610/7179 branches in 18 files
- 22.96% documented

### Changed

- Config loading (`kettle_jem_config`, `kettle_jem_config_path`, `kettle_jem_config_relative_path`) delegates to `Ast::Template::ToolConfig`; error messages and classes are unchanged. Requires ast-template >= 8.0.3.

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - sarisia/actions-status-discord v1.16.2 (b80126106271d3a17647371ded5879bdd5b73a7f) -> v1.17.0 (485f8b89deae0f74947707ce06b866d96b11cbe9)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.28 -> >= 1.0.29)
  - kettle-dev (>= 3.1.47 -> >= 3.1.48)
  - kettle-drift (>= 1.0.24 -> >= 1.0.25)
  - kettle-soup-cover (>= 3.0.21 -> >= 3.0.22)
  - kettle-sponsors (>= 2.0.4 -> >= 2.0.5)
  - kettle-test (>= 2.0.34 -> >= 2.0.35)
  - nomono (>= 1.1.24 -> >= 1.1.25)

### Fixed

- `repository.ci_prelude.except` workflows skip only the typed-core job; they keep the prelude `env` and run the member step with `fixtures: false` and `typed-core: false` (which still installs nomono and the bundle), so they can bundle unreleased lockstep siblings via `STRUCTUREDMERGE_DEV`.
- `repository.ci_prelude.except` workflows still get the prelude `env` (only the core job and member step are skipped), so they can bundle unreleased lockstep siblings via `STRUCTUREDMERGE_DEV`.
- `Appraisal.root.gemfile` templating gate now has both branches: the `generator_only` branch and a plain-Bundler `elsif` that loads `templating.gemfile` when `K_JEM_TEMPLATING` or `STRUCTUREDMERGE_DEV` is set. Hand-maintained gate variants are replaced with the canonical gate ([structuredmerge-ruby#206](https://github.com/structuredmerge/structuredmerge-ruby/issues/206)).
- Refresh the appraisal-root lockfile after templating adds or changes direct sibling wiring, and repair stale locks missing the registry copy of nomono.
- Appraisal.root.gemfile: declare gem "nomono" outside the env-gated direct-sibling block (guarded by !respond_to?(:generator_only), and skipped below Ruby 3.2 — nomono's floor — so old-Ruby compatibility lanes still bundle), so Bundler lockfile rewrites keep nomono registry-locked in every env — previously the first plain-env bundle run dropped it and kettle-release bootstrap isolation failed with "Cannot isolate Gemfile bootstrap" (#198)
- kettle-jem's own `Appraisal.root.gemfile` loads `templating.gemfile` under plain Bundler when `STRUCTUREDMERGE_DEV` or `K_JEM_TEMPLATING` is set, so monorepo `bup` resolves unreleased siblings ([structuredmerge-ruby#205](https://github.com/structuredmerge/structuredmerge-ruby/issues/205))

## [8.0.3] - 2026-12-12

- TAG: [kettle-jem-v8.0.3][8.0.3t]
- COVERAGE: 93.98% -- 12713/13527 lines in 18 files
- BRANCH COVERAGE: 77.88% -- 5586/7173 branches in 18 files
- 22.95% documented

### Changed

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - sarisia/actions-status-discord v1.16.1 (74e2ad0c4e57ca8b9ba6aee75d5a7841497bbb87) -> v1.16.2 (b80126106271d3a17647371ded5879bdd5b73a7f)

### Fixed

- The gemspec template packages `sig/{KJ|ENTRYPOINT_REQUIRE}.rbs` instead of `sig/{KJ|GEM_NAME_PATH}.rbs`, matching where the signature is written.
- License links percent-encode spaces in license file names, so licenses such as "Apache Software License 2.0" no longer produce invalid link URIs in generated `LICENSE.md`/`README.md` (which crashed `rake yard`).

## [8.0.2] - 2026-12-12

- TAG: [v8.0.2][8.0.2t]
- COVERAGE: 93.98% -- 12713/13527 lines in 18 files
- BRANCH COVERAGE: 77.88% -- 5586/7173 branches in 18 files
- 22.95% documented

### Changed

- Gate `.github/workflows/platforms.yml` pull requests on branch naming (`platforms/*`, `macos/*`, `windows/*`, `feature/release*`) or `Release ` PR titles — matching JRuby and TruffleRuby workflows — and document the OS platform CI branch conventions in `CONTRIBUTING.md`.
- kettle-jem: the Perf and Perf comment workflow templates now use `appraisal-rb/setup-ruby-flash` (pinned v2.17) instead of `ruby/setup-ruby`, like every other generated workflow.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - debug (>= 1.11.1 -> >= 1.11.2)
  - kettle-dev (>= 3.1.45 -> >= 3.1.47)
  - kettle-drift (>= 1.0.23 -> >= 1.0.24)
  - kettle-family (>= 1.3.73 -> >= 1.3.79)
  - rbs (>= 4.2.0 -> >= 4.3.0)
  - yard (>= 0.9.46 -> >= 0.9.47)
  - yard-galtzo (>= 0.1.0 -> >= 0.1.1)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - appraisal-rb/setup-ruby-flash v2.17 (ebd0a808575303c9a095ada62f54eb34ebc373a8) -> v2.18 (1c8e0eda57156689b08781674fdca1d913f3c03f)
  - github/codeql-action/analyze v4.39.5 (915412ff23e8b7659517e607487dbeae018f2934) -> v4.39.6 (819595899d1cfe1cc8699600736abce75d59edb3)
  - github/codeql-action/autobuild v4.39.5 (915412ff23e8b7659517e607487dbeae018f2934) -> v4.39.6 (819595899d1cfe1cc8699600736abce75d59edb3)
  - github/codeql-action/init v4.39.5 (915412ff23e8b7659517e607487dbeae018f2934) -> v4.39.6 (819595899d1cfe1cc8699600736abce75d59edb3)
  - marocchino/sticky-pull-request-comment v3.0.5 (5770ad5eb8f42dd2c4f34da00c94c5381e49af88) -> v4.0.0 (ce9fea08e4be7d9049893dc16adce10d344b6b2c)
  - ruby/setup-ruby v1.348.0 (7eaac3fe3108dfb746bef3a3c1a21344d57923c7) -> v1.349.0 (d04e0ade5751d863a3a446549819cebffb0a6973)

### Fixed

- Generate env-switched direct-sibling `eval_nomono_gems` wiring into `Appraisal.root.gemfile` (guarded by `!respond_to?(:generator_only)` so Appraisal2 skips it and leaks no local paths into generated `gemfiles/*.gemfile`), allowing `bupb_appraisal_root` and `update-bundler` to resolve unreleased sibling gems when `<FAMILY>_DEV` is set ([structuredmerge-ruby#187](https://github.com/structuredmerge/structuredmerge-ruby/issues/187)).
- Pass HEAD's exact `[tools]` Ruby version from `Find the baseline's Ruby` (`steps.baseline.outputs.head_ruby`) to `setup-ruby-flash` in the Perf (Duel) workflow so floating minor versions or `mise.toml` task lines cannot mismatch Duel's `c.ruby = :version_file` check.
- Materialize every Ruby-series bucket and transitive `gemfiles/modular/...` gemfile referenced by any static modular loader (`x_std_libs.gemfile`, `rspec.gemfile`, `runtime_heads.gemfile`, etc.) on write (and restore previously deleted buckets on re-template), preventing Dependabot `dependency_file_not_found` errors during static `eval_gemfile` scans ([structuredmerge-ruby#185](https://github.com/structuredmerge/structuredmerge-ruby/issues/185)).
- Prune paths that no longer exist on disk from `maintenance_changelog` tracked paths in `.structuredmerge/kettle-jem.lock` and from the `[kc] kettle-jem/template:` Unreleased changelog summary count, including healing stale lockfile and changelog entries on converged reruns without emitting a `0 project files` entry ([structuredmerge-ruby#181](https://github.com/structuredmerge/structuredmerge-ruby/issues/181)).

## [8.0.1] - 2026-12-08

- TAG: [v8.0.1][8.0.1t]
- COVERAGE: 93.90% -- 12518/13331 lines in 18 files
- BRANCH COVERAGE: 77.89% -- 5477/7032 branches in 18 files
- 22.89% documented

### Added

- `bin/kettle-jem-workflow-pins` now also maintains static Ruby version pins in template sources: `ruby = "X.Y.Z"` in `mise.toml*.example` and `ruby-version: "X.Y.Z"` literals in workflow templates are bumped to the latest patch of their major.minor from the canonical ruby-versions index. Floats (`"4.0"`), aliases (`ruby`, `head`), engine versions, and matrix lists are left alone. Ships with offline skip (index unavailable = no-op), idempotency, and per-file change reporting in dry-run and `--write` output.
- Durable per-project `templates.include` / `templates.exclude` config keys, layered over the profile's default entry inventory. The monorepo subgem profile sync and plan-time entry selection both compute `default(profile) + include - exclude`, so per-member deviations survive every templating run (hand-edits to `templates.entries` are still regenerated). `exclude` matches plain paths exactly and source/target entries on either field. Validation rejects non-list values. Regression coverage: repeated syncs, exclude by target, include layering, first-apply effectiveness, and idempotency ([structuredmerge-ruby#171](https://github.com/structuredmerge/structuredmerge-ruby/issues/171)).

- kettle-jem-template-20261206-002 - New optional `templates.include` / `templates.exclude` config keys layer durable per-project deviations over the template profile's default entries; both are re-applied on every templating run. Typical use: monorepos that lint at the root can exclude member RuboCop configs (`exclude: [.rubocop, .rubocop.yml, .rubocop_rspec.yml]`) without the profile sync restoring them.

### Changed

- Admit `tree_sitter_language_pack` 2.x in `gemfiles/modular/templating.gemfile.example`: the default requirements move from `"~> 1.16", ">= 1.16.2"` to `"< 3", ">= 1.16.2"`, so templating-mode bundles resolve the alef-generated TSLP 2.0 native binding while keeping 1.x available (TSLP 2.0 requires Ruby >= 3.3; older Rubies keep resolving 1.x).
- Gate the `autoload` library-loading convention in `AGENTS.md.example` on `required_ruby_version >= 3.2` (and single-threaded CLIs), advising eager `require_relative` (`require` on `< 1.9.2`) for multi-threaded `< 3.2` or TruffleRuby library gems while keeping `kettle-jem`'s generated `version.rb` loading intact.
- Document the `autoload` convention (and the `kettle-jem`-managed `require_relative "<gem>/version"` exception) in `AGENTS.md.example`.
- Raise the `kettle-sponsors` requirement in `gemfiles/modular/templating.gemfile.example` and monorepo-root `Gemfile` templates from `"~> 1.0", ">= 1.0.0"` to `"~> 2.0", ">= 2.0.2"` so released-mode templating installs `kettle-sponsors` 2.x (with StructuredMerge 8.x support, AST slot injection, and attribution blurbs).

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - appraisal2 (>= 3.2.7 -> >= 3.2.9)
  - appraisal2-rubocop (>= 1.0.6 -> >= 1.0.8)
  - gem_bench (>= 2.0.6 -> >= 2.0.8)
  - gitmoji-regex (>= 2.0.17 -> >= 2.0.19)
  - kettle-changelog (>= 1.0.26 -> >= 1.0.28)
  - kettle-dev (>= 3.1.41 -> >= 3.1.45)
  - kettle-drift (>= 1.0.22 -> >= 1.0.23)
  - kettle-family (>= 1.3.64 -> >= 1.3.73)
  - kettle-soup-cover (>= 3.0.19 -> >= 3.0.21)
  - kettle-sponsors (>= 2.0.2 -> >= 2.0.4)
  - kettle-test (>= 2.0.32 -> >= 2.0.34)
  - nomono (>= 1.1.22 -> >= 1.1.24)
  - require_bench (>= 1.0.5 -> >= 1.0.6)
  - rspec-stubbed_env (>= 1.0.19 -> >= 1.0.21)
  - stone_checksums (>= 1.0.11 -> >= 1.0.13)
  - turbo_tests2 (>= 4.0.2 -> >= 4.0.4)
  - yaml-converter (>= 0.2.8 -> >= 0.2.10)
  - yard-fence (>= 0.9.12 -> >= 0.9.13)
  - yard-timekeeper (>= 0.2.11 -> >= 0.2.13)

- [kc] kettle-jem/template: updated 26 project files since the last release:
  - code and tests (2)
  - dependencies (13)
  - documentation (1)
  - other (2)
  - workflows (8)

- kettle-jem-template-20261206-001 - The modular templating Gemfile now admits `tree_sitter_language_pack` 2.x
  (default requirements `"< 3", ">= 1.16.2"`, was `"~> 1.16", ">= 1.16.2"`), so bundles resolve the TSLP 2.0 alef-generated native binding; TSLP 2.0 requires Ruby >= 3.3, so older Rubies keep resolving 1.x.

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - appraisal-rb/setup-ruby-flash v2.15 (b04c0c9f2e443c909968abc828a0b53e77567cf9) -> v2.17 (ebd0a808575303c9a095ada62f54eb34ebc373a8)

- Document the changelog and release policy in `AGENTS.md.example` (user-facing changes require an `## [Unreleased]` entry in `CHANGELOG.md` via `kettle-changelog` in the same PR; purely internal changes need no entry; never propose or cut a release when `## [Unreleased]` is empty) ([structuredmerge-ruby#173](https://github.com/structuredmerge/structuredmerge-ruby/issues/173)).

### Fixed

- Preserve existing `direct_sibling_gems` entries from the destination `Gemfile` when sibling checkouts are absent on disk, and append newly discovered siblings additively (along with their `requirements:` entries) instead of deleting the direct-sibling block on machines without local sibling checkouts; directories that exist on disk with a different gemspec name are still pruned ([structuredmerge-ruby#180](https://github.com/structuredmerge/structuredmerge-ruby/issues/180)).

- Flip `normalize_simplecov_cover_predicates` to canonicalize legacy `SimpleCov::Configuration.instance_methods.include?(:cover)` probes to `SimpleCov::Configuration.method_defined?(:cover)` (matching `.simplecov.example`), and deduplicate identical repeated `SimpleCov::Configuration.method_defined?(:cover)` branches inside `SimpleCov.configure` so `.simplecov` merges are idempotent and already-duplicated files self-heal ([structuredmerge-ruby#179](https://github.com/structuredmerge/structuredmerge-ruby/issues/179)).

- Indent the interpolated nomono bootstrap continuation lines in the direct-sibling `Gemfile` block builder, so rendered Gemfiles keep the bootstrap aligned with the enclosing `if` block instead of producing `Layout/IndentationConsistency` / `Layout/CommentIndentation` findings (regression introduced when the block started emitting flush-left lines).

- Template lint fixes rendered into every project: align the TSLP requirement branch in `gemfiles/modular/templating.gemfile.example` with the project layout style, drop the trailing comma from `local_gem_requirements` in `gemfiles/modular/style_local.gemfile.example`, and use `SimpleCov::Configuration.method_defined?(:cover)` in `.simplecov.example` (`Style/ModuleMemberExistenceCheck`).

- Monorepo workflow wrappers keep coverage-summary comment paths at the workspace root, where the summary action writes them.

- Separate README metadata table markers with blank lines so Kramdown renders the table in YARD documentation.

- Replace safe navigation (`spec&.version`) in `gemfiles/modular/style_local.gemfile.example` with Ruby 2.0-compatible guard clauses (`return false unless spec` / `return false unless spec.version`) so RuboCop-LTS does not report `Lint/Syntax` offenses on projects targeting Ruby < 2.3.

- Superclass-sensitive gemspecs no longer require the anonymous_loader development gem from the Ruby < 3.1 version-loading branch. Bundler evaluates a gemspec before `bundle install` (e.g. `Appraisal.root.gemfile` -> `gemspec`), so that branch raised LoadError on every Ruby 2.4-3.0 lane. version.rb is now evaluated inside an anonymous module via `module_eval`, which isolates the namesake namespace the same way `Kernel.load(path, module)` does on Ruby 3.1+. GEMSPEC_TEMPLATE_POLICY_FINGERPRINT_VERSION bumped to 3 so existing gemspecs re-render.

- GEMSPEC_TEMPLATE_POLICY_FINGERPRINT_VERSION now participates in a gemspec's template input fingerprint. The relative-path file-type classifier only ever returned :appraisals, so the gemspec policy version never reached the checksum fast-path payload and bumping it could not invalidate an existing gemspec lock record. The classifier now delegates to Ast::Template::FileTypes.detect (Appraisals / Appraisal.root.gemfile still classify as appraisals), so gemspecs re-render when their policy version changes.

- kettle-jem-template-20261206-004 - Monorepo coverage wrappers find the generated coverage summary when posting pull request comments.

- kettle-jem-template-20261206-005 - README metadata tables render correctly in Kramdown-based YARD documentation.

- kettle-jem-template-20261207-002 - Direct-sibling dependency blocks in generated `Gemfile`s indent the nomono bootstrap consistently with the enclosing `if` block; previously only its first line inherited indentation and the rest rendered flush-left, producing `Layout/IndentationConsistency` and `Layout/CommentIndentation` findings.

- kettle-jem-template-20261207-003 - Generated `gemfiles/modular/templating.gemfile` aligns the TSLP requirement branch with the project layout style (indented bodies, aligned `else`/`end`, no space inside hash braces).

- kettle-jem-template-20261207-004 - Generated `gemfiles/modular/style_local.gemfile` no longer ends its `local_gem_requirements` hash with a trailing comma (`Style/TrailingCommaInHashLiteral`).

- kettle-jem-template-20261207-005 - Generated `.simplecov` uses `SimpleCov::Configuration.method_defined?(:cover)`, satisfying RuboCop's `Style/ModuleMemberExistenceCheck`.

## [8.0.0] - 2026-12-04

- TAG: [v8.0.0][8.0.0t]
- COVERAGE: 93.90% -- 12488/13299 lines in 18 files
- BRANCH COVERAGE: 77.88% -- 5460/7011 branches in 18 files
- 22.90% documented

### Added

- Opt-in Cloudroom referral paragraph in README.md (`## 🤝 Contributing` and the ungated star section, outside the Open Collective blocks, so it renders for every license), both FUNDING.md variants, and CONTRIBUTING.md (`### AI-assisted contributions`); configure tokens.funding.cloudroom_referral or KJ_FUNDING_CLOUDROOM_REFERRAL with the full referral URL; omitted entirely when unset

- kettle-jem-template-20261203-001 - Monorepo subgems now include
  `.rubocop`, `.rubocop.yml`, and `.rubocop_rspec.yml` so local linting matches
  `rubocop-lts`.

### Changed

- Speed up `git_copyright_lines` on repos with > 64 tracked files by using a single `git log` + `git status` pass instead of spawning one `git blame --porcelain` subprocess per tracked file (~16 min → ~0.4s on the 7,832-file `structuredmerge/ruby` monorepo root).

- Opt into `Token::Resolver::Config`'s compiled `:scanner` parser backend for `TEMPLATE_TOKEN_CONFIG` (raising `token-resolver` floor to `>= 2.0.20`), speeding up template token resolution while remaining backward-compatible with older `token-resolver` versions.

- README: Corporate Sponsorship moved out of the license-gated FLOSS Funding section into its own un-gated `## 🏢 Corporate Sponsorship` section (sponsor cards slot, sponsor detail block, and company pitch), so non-MIT destinations keep their corporate sponsor badges while FLOSS Funding stays license-gated; destinations with the old nested `### Corporate Sponsorship` layout converge without duplication. The monorepo-subgem thin README projection keep list now includes `corporate sponsorship`, so family templating of monorepo members does not delete the section either.

- CONTRIBUTING.md: `## Ruby engine CI branches` is now dynamic based on enabled `engines:` (both JRuby and TruffleRuby, JRuby-only, TruffleRuby-only, or omitted entirely for MRI-only projects), and the manual release steps are collapsed by default inside a `<details>` block.

- CODE_OF_CONDUCT.md and README.md badges updated from Contributor Covenant 2.1 to Contributor Covenant 3.0.

- AGENTS.md template trimmed from ~10.6k to ~4k characters: removed duplicate `Modular Gemfile Architecture` section, hardcoded local path (`/home/pboling/src/my/prism-merge`), and IDE-specific tool names, pointing to `CONTRIBUTING.md`, `RUBOCOP.md`, and `spec/README.md` for reference tables.

- CI workflows: split non-Linux OS lanes (`macos`, `windows`) out of `.github/workflows/current.yml` into `.github/workflows/platforms.yml` (`Current MRI (Platforms)`, `fail-fast: false`, using `Jitujoshi71/soft-fail`) when `linux` is declared, keeping the flagship `Current MRI` workflow and badge Linux-only so macOS runner starvation does not turn it red; Linux-only projects skip and prune `platforms.yml`.

- [kc] kettle-jem/template: updated 20 project files since the last release:
  - code and tests (1)
  - dependencies (10)
  - documentation (1)
  - other (6)
  - workflows (2)

- Local modular gemfiles and the main Gemfile sibling block pass relative_paths: true to nomono, so Gemfile.lock PATH remotes are identical in every checkout location (requires nomono with relative path support; older nomono ignores the option)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - appraisal2 (>= 3.2.6 -> >= 3.2.7)
  - appraisal2-rubocop (>= 1.0.5 -> >= 1.0.6)
  - duel (>= 0.3.1 -> >= 0.3.2)
  - kettle-changelog (>= 1.0.23 -> >= 1.0.26)
  - kettle-dev (>= 3.1.36 -> >= 3.1.41)
  - kettle-drift (>= 1.0.21 -> >= 1.0.22)
  - kettle-family (>= 1.3.57 -> >= 1.3.64)
  - kettle-soup-cover (>= 3.0.18 -> >= 3.0.19)
  - kettle-test (>= 2.0.31 -> >= 2.0.32)
  - nomono (>= 1.1.19 -> >= 1.1.22)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - ruby/setup-ruby v1.346.0 (13841a643d859a0b8166ebb0211afbf488121be4) -> v1.348.0 (7eaac3fe3108dfb746bef3a3c1a21344d57923c7)

- kettle-jem-template-20261203-002 - Updated `CODE_OF_CONDUCT.md` and README
  badges from Contributor Covenant 2.1 to Contributor Covenant 3.0.
- kettle-jem-template-20261203-004 - Development Gemfiles now pass
  `relative_paths: true` to `nomono` (`>= 1.1.20`) so sibling `Gemfile.lock`
  PATH remotes stay relative and checkout-independent.

### Removed

- Tidelift scrubbed post-Sonar-shutdown: the funding platform is never enabled, so README Tidelift badges, the Enterprise Support Tidelift block, and FUNDING.yml `tidelift:` keys are always cleaned from destinations instead of emitted; SECURITY.md now points at the destination's own GitHub Private Vulnerability Reporting page (`{KJ|README:GH_REPOSITORY_URL}/security/advisories/new`).

### Fixed

- Widen `TEMPLATE_MANAGED_DEPENDENCIES` for `kettle-jem` from `["~> 7.1", ">= 7.1.28"]` to `[">= 7.1.28", "< 9"]` so `kettle-jem prepare` in `STRUCTUREDMERGE_DEV` mode does not downgrade `>= 7.1.28, < 9` destination dependencies (like `kettle-jem-appraisals`) back to `< 8.A` and break resolution against `8.0.0` siblings.

- Serialize mutating Bundler steps (`bundle install`, `bundle update`, and `bin/setup`) in `Kettle::Jem::Tasks::InstallTask` across parallel processes with the shared XDG `bundle-install-<ruby-abi>.lock` flock (overridable via `KETTLE_DEV_BUNDLE_INSTALL_LOCK`), and classify `Text file busy` / `Text+file+busy` (`Errno::ETXTBSY`) binstub races as transient Bundler errors for backoff retry.

- `discover_monorepo_root_facts` now prefers configured `licenses:` in `.structuredmerge/kettle-jem.yml` over existing license `.md` files detected on disk (falling back to detected license files only when `licenses:` is unset or empty), so changing a monorepo root's configured license (e.g., to `MIT`) actually regenerates root `LICENSE.md` and `MIT.md`

- Unified `prepare` and `template` maintenance changelog entries under the single `kettle-jem/template` key (stopping duplicate `[kc] kettle-jem/prepare` + `[kc] kettle-jem/template` bullets and double-counted file totals); existing `kettle-jem/prepare` lockfile paths and `[kc] kettle-jem/prepare:` Unreleased entries are automatically folded into `kettle-jem/template` on the next run.

- FUNDING.md now defaults to `strategy: accept_template`: the section-level markdown merge dropped new template paragraphs (such as the Cloudroom referral) inside existing sections while still appending their link definitions. Set `strategy: merge` in kettle-jem.yml to keep hand edits.

- Monorepo root templating now resolves RubyForum tokens (CONTRIBUTING.md no longer aborts with unresolved `{KJ|RUBYFORUM:*}`) and prunes `.github/FUNDING.yml` (including the retired `tidelift` key) during template source application.

- `tokens.funding.open_collective` (where the config template puts it) is now honored for the Open Collective opt-out and org lookup; the legacy top-level `funding.open_collective` still works as a fallback. Previously only the legacy key was read, so `open_collective: false` in the templated config had no effect.

- Plugin callbacks no longer crash when they declare only some keywords (e.g. `do |context:|` raised `unknown keywords: :actor, :phase, :phase_stats, :plugin_name`); each callback now receives just the keywords it declares, or all of them with `**`. `PluginContext` also supports Hash-style reads (`context[:project_root]`) for plugins written against a Hash context, such as kettle-family <= 1.3.57.

- `files:` template strategies are now always honored: `.simplecov: {strategy: keep_destination}` is no longer silently stripped (in memory and from the config file) as a legacy migration, the implicit SimpleCov bootstrap entries for `.simplecov`/`spec/spec_helper.rb` use the configured strategy instead of a hard-coded `merge`, and flat keys such as `spec/spec_helper.rb:` match as well as nested ones.

- Rakefile templating now collapses stacked blank lines on every strategy; an empty whole-line token (`RAKE:TOP_LEVEL_DOCS_TASK` at a monorepo root) no longer leaves two extra blank lines under `accept_template`.

- Monorepo member workflow wrappers (`<member>--<workflow>.yml` at the repository root) keep the `# vX.Y.Z` comment beside each SHA-pinned action. They were dropped by the YAML round-trip, so the member pass and the monorepo-root pass rewrote each other's output on every whole-family template run.

- Post-template changed files are project-relative in monorepo members (git porcelain paths are repository-relative), so local-path Gemfile.lock restores and internal-path filters apply and rename entries parse correctly; previously recorded repository-relative maintenance changelog paths are re-expressed relative to the project

- Monorepo subgem template profiles now include `.rubocop`, `.rubocop.yml`, and `.rubocop_rspec.yml` so post-template `rubocop-gradual` runs use `rubocop-lts` (double quotes) instead of RuboCop's default single-quote style, eliminating the recurring 38-file checksum-protected churn on every template run.

- Boilerplate/generated Markdown templates (`AGENTS.md`, `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `FUNDING.md`, `IRP.md`, `LICENSE.md`, `RUBOCOP.md`, `SECURITY.md`, `.github/copilot_instructions.md`, and `spec/README.md`) now default to `strategy: accept_template`, so template updates inside existing sections—such as replacing the retired Tidelift security contact in `SECURITY.md` or updated guidance in `RUBOCOP.md` and `CONTRIBUTING.md`—actually land on already-templated projects instead of being kept untouched by section-level markdown merge. `README.md`, `CHANGELOG.md`, and verbatim SPDX license texts remain on `strategy: merge`; projects that hand-edit any boilerplate file can set `strategy: merge` or `keep_destination` in `kettle-jem.yml`.

- Allowlist CI macOS hardening step tokens in EMPTY_TEMPLATE_TOKENS, so MRI-only (or otherwise macOS-less) workflow platform sets no longer abort templating with "unresolved kettle-jem template tokens"

## [7.1.45] - 2026-12-01

- TAG: [v7.1.45][7.1.45t]
- COVERAGE: 93.95% -- 12362/13158 lines in 18 files
- BRANCH COVERAGE: 77.89% -- 5405/6939 branches in 18 files
- 22.67% documented

### Added

- Experimental and `*-head` CI workflow templates (`heads.yml`, `jruby.yml`, `jruby-10.0.yml`, `truffleruby-22.3.yml`, `truffleruby-23.1.yml`, and the `jruby` job in `dep-heads.yml`) now run their test step through SHA-pinned `Jitujoshi71/soft-fail` (registered in `github_actions_step_pins`) with `checks: write`, so failures surface as a neutral check run with the tail of the test output instead of a silent green `continue-on-error`.
- `workflows.legacy_engines` entries with `mode: experimental` now also convert the generated workflow's test step to a soft-fail check run and grant `checks: write`, so opted-in EOL engines visibly report regressions.
- `framework-ci.yml` now runs experimental / `*-head` matrix cells through `Jitujoshi71/soft-fail` while stable cells keep hard-failing, via mutually exclusive test steps.
- New `workflows.soft_fail` config knob (list of `dep-heads` and/or `unlocked_deps`) converts those dependency-drift workflows' test steps to soft-fail neutral check runs at template-generation time, so upstream gem breakage warns without failing the workflow.
- README forge badges and the Federated DVCS table now render from `.kettle/forges.yml` (written by `kettle-dvcs`): `live` forges get the usual badges and 💚 rows, `pending` forges get a muted "setup pending" badge and ⏳ row, `off` forges are omitted, and the origin forge is labeled "The Truth". The "(Coming soon!)" summary suffix drops once every forge is live. Without `.kettle/forges.yml` the legacy promotion renders unchanged.
- Added `<!-- kettle-sponsors:shields:start/end -->` and `<!-- kettle-sponsors:cards:start/end -->` AST comment slots to `README.md.example` for `kettle-sponsors` badge injection (#164).
- Added one-time `.kettle/` legacy file migrations in `kettle-jem` moving `.kettle-family.yml` / `.structuredmerge/kettle-family.yml` to `.kettle/family.yml` and `.kettle-drift.lock` to `.kettle/drift.lock` (#164).

- README integration badges can be force-enabled with `readme.integrations.<name>: true` (codecov, coveralls, qlty) for monorepos whose root does not run the service workflow itself

- kettle-sponsors is now a default plugin: a pre-flight step ensures `kettle-sponsors` is listed under `plugins:` in the destination `.structuredmerge/kettle-jem.yml` before templating plans (so it runs on the first templating run, not the one after the template merge adds it), the template config lists it by default, and the templating and monorepo-root Gemfiles declare the gem

- New `repository.ci: own` option for `monorepo-subproject` members that run their own workflows: README CI and coverage badges are then judged by the member's own `.github` instead of the monorepo root's

- Root workflow wrappers for monorepo members that declare `repository.ci: own`: GitHub only runs workflows from the repository root, so every member workflow except the repository-level ones (`auto-assign`, `dependency-review`, `discord-notifier`, `opencollective`, `license-eye`, which exist once at the monorepo root) is wrapped as a generated `.github/workflows/<member>--<workflow>.yml` at the repository root with path-scoped triggers, a member working directory, and workspace-relative paths prefixed. Stale wrappers are removed, and the member README workflow badge URLs point at the wrappers

- The `monorepo-root` template profile now templates the repository-level workflows `auto-assign.yml` and `dependency-review.yml` at the monorepo root, so they exist once for the whole monorepo instead of per member

- Members with `repository.ci: own` write `.kettle/root_outputs.yml` listing the repository-root workflow wrappers they generate (and any they removed), so kettle-family (>= the release that reads it) commits them with the member template run instead of leaving them untracked

- kettle-drift ownership clarified: the gem stays externalized (owned by the generated `gemfiles/modular/templating.gemfile`, never declared directly in destination gemspecs), and a canonical `dependency_conflicts.resolve` template entry plus a built-in `KNOWN_GEM_CONFLICT_RESOLUTIONS` mapping auto-remove any stale direct gemspec declaration without blocking templating. Combined with `kettle-drift`'s new default-rake registration, `kettle:drift:check` gates duplicate drift in every context where the gem is installed

- New `repository.ci_prelude` option (`job`, `step`, `env`, `except`) for members with `repository.ci: own`: root workflow wrappers merge the env, call the reusable `job` once as `ci-prelude`, make each job that sets up Ruby need it, run the composite `step` right after that Ruby setup (turning off its `bundler-cache`), and skip workflows named in `except`, so a member's standalone workflows get the monorepo's typed core, fixtures, and local sibling gems

### Changed

- Refactored `README.md.example` layout to move `## ✨ Installation` after Synopsis, consolidate funding under `## 🦷 FLOSS Funding` (removing duplicate `## 🤑 A request for help`), move `## 💡 Info you can shake a stick at` below funding, and move the Sep 2025 RubyGems note into `### Federated DVCS` (#164).

- Generated GitHub Actions workflows now pin setup-ruby-flash v2.15, whose nested actions are SHA-pinned so repositories that require full-length SHA pins can run it.

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - ruby/setup-ruby v1.344.0 (78c62f2208e480ce3d5ae4dfd9b9e181acf48b63) -> v1.346.0 (13841a643d859a0b8166ebb0211afbf488121be4)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.21 -> >= 1.0.23)
  - kettle-dev (>= 3.1.31 -> >= 3.1.36)
  - kettle-drift (>= 1.0.19 -> >= 1.0.21)
  - kettle-family (>= 1.3.49 -> >= 1.3.57)
  - kettle-soup-cover (>= 3.0.16 -> >= 3.0.18)
  - kettle-test (>= 2.0.30 -> >= 2.0.31)
  - nomono (>= 1.1.18 -> >= 1.1.19)
  - yard (>= 0.9.45 -> >= 0.9.46)

- [kc] kettle-jem/prepare: updated 13 project files since the last release:
  - dependencies (11)
  - other (2)

- [kc] kettle-jem/template: updated 14 project files since the last release:
  - code and tests (1)
  - dependencies (4)
  - documentation (1)
  - other (8)

### Removed

- The pattern-matching README normalizer that rewrote a "Compatible with MRI Ruby ..." sentence from the enabled `engines` is gone; project-owned README templates use the `{KJ|README:CONCORDANT_ENGINES}` token instead (for example `Compatible with MRI Ruby {KJ|MIN_RUBY}+{KJ|README:CONCORDANT_ENGINES}.`), as the shipped template does

### Fixed

- README KLOC badge post-processing guards against `0/0` changelog coverage denominators (never overwriting badges with `0.000`) and falls back to member-scoped `coverage/coverage.json` (local or enclosing `.kettle-family.yml` monorepo root) when no local `CHANGELOG.md` is present

- README integration pruning now detects coverage services configured under `.github/.codecov.yml` (the paths in `COVERAGE_INTEGRATION_CONFIG_PATHS`) so configured Codecov badges are no longer silently removed

- README templating omits the "Code Coverage" section when every coverage service is pruned, instead of leaving an empty "Coverage service badges" details block

- README template restores the config-gated Tidelift block (`KJ:FUNDING_TIDELIFT`) in Enterprise Support

- README sponsor-ask buttons (Open Source Collective, GitHub Sponsors, Liberapay, PayPal, Buy Me a Coffee, Ko-fi) are no longer lost for projects whose FLOSS Funding section is omitted by license (for example AGPL/PolyForm gems): the button row moved out of the gated section to the end of the README, where every README gets it exactly once

- Obsolete-workflow cleanup (scaffold `main.yml`, `tests.yml`, `legacy.yml`, and similar) now also runs for monorepo-subgem members; it was skipped along with the rest of workflow management, so a stray `main.yml` could linger in a member forever

- Monorepo member READMEs now keep the README-ending "Please give the project a star" section, so the sponsor-ask buttons appear at the bottom of every README; the thin member projection previously deleted that section

- Generated GitHub workflows now drop jobs for engines that are not enabled (`engines:`) from the merged result as well as from the template, so a destination-only `jruby`/`truffleruby` job left over from before an engine was disabled is removed on the next template run instead of surviving the merge forever

- README compatibility prose now follows the enabled `engines` through a `{KJ|README:CONCORDANT_ENGINES}` token (replacing a pattern-matching normalizer that a template rewording had silently disabled): the "declared runtime compatibility floor ... with concordant releases of JRuby and TruffleRuby" sentence lists only the enabled non-MRI engines (and drops the clause when only `ruby` is enabled) instead of always naming both

- kettle-jem-template-20260720-004 - MRI-only projects now omit JRuby and
  TruffleRuby workflow jobs.

- Templating now waits out transient Bundler races instead of failing or silently skipping work: when a post-template step or a probe (`bin/rake --tasks`, `bundle list`) fails because another Bundler process was mid-write on a shared git gem's gemspec (`isn't a Gem::Specification (NilClass instead)`, `undefined method 'content_address' for nil`), it is retried with exponential backoff (2, 4, 8, 16, 16 seconds, six attempts) before the step is allowed to fail. Parallel family templating, or an IDE running Bundler on the same gems, no longer kills a run, and a probe failure is no longer misread as "task not available"

## [7.1.44] - 2026-11-25

- TAG: [v7.1.44][7.1.44t]
- COVERAGE: 93.76% -- 11911/12704 lines in 17 files
- BRANCH COVERAGE: 77.54% -- 5185/6687 branches in 17 files
- 21.57% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.20 -> >= 1.0.21)
  - kettle-family (>= 1.3.48 -> >= 1.3.49)

## [7.1.43] - 2026-11-24

- TAG: [v7.1.43][7.1.43t]
- COVERAGE: 93.85% -- 11923/12704 lines in 17 files
- BRANCH COVERAGE: 77.67% -- 5194/6687 branches in 17 files
- 21.57% documented

### Added

- `workflows.legacy_engines` opts an EOL engine workflow back in, as a list (`- truffleruby-24.2`) or a map keyed by workflow name with optional `mode` (`parallel` default, `serial` runs the job with `KETTLE_TEST_RUNNER=rspec`, `experimental` adds `experimental: true` to its matrix entry), `tracking` (issue URL) and `revisit_by` (date; a warning is reported once it has passed). Templating also reports a warning for every EOL workflow it removes, so the deletion is never silent.

### Changed

- Update the opt-in Duel integration to 0.1.8, including fork-safe comments, regression acceptance labels, merge queues, and last-passed push baselines. Existing .duel.rb configurations remain project-owned.

- **Breaking for generated CI:** workflows for EOL engine releases are no longer generated, and existing copies are deleted on the next templating run: `jruby-9.1`, `jruby-9.2`, `jruby-9.3`, `jruby-9.4`, `truffleruby-22.3`, `truffleruby-23.1`, `truffleruby-24.2`, `truffleruby-25.0`. An engine release is EOL when the CRuby it implements is EOL, and the TruffleRuby maintainers have asked projects to stop testing old releases. Their README compatibility badges become the static `(🚫CI)` variant (support is declared via the equivalent MRI job and rubocop-lts rules, as for Ruby < 2.4) instead of being removed. List a workflow under `workflows.legacy_engines` to keep it. See structuredmerge/structuredmerge-ruby#131.

- [kc] kettle-jem/prepare: updated 27 project files:
  - configuration (1)
  - dependencies (26)

- [kc] kettle-jem/template: updated 6 project files:
  - code and tests (1)
  - dependencies (3)
  - documentation (1)
  - other (1)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - addressable (>= 2.9.2 -> >= 2.10.0)
  - duel (>= 0.1.8 -> >= 0.3.1)
  - gem_bench (>= 2.0.5 -> >= 2.0.6)
  - gitmoji-regex (>= 2.0.16 -> >= 2.0.17)
  - kettle-changelog (>= 1.0.18 -> >= 1.0.20)
  - kettle-dev (>= 3.1.29 -> >= 3.1.31)
  - kettle-family (>= 1.3.43 -> >= 1.3.48)
  - kramdown (>= 2.5.2 -> >= 2.6.1)
  - require_bench (>= 1.0.4 -> >= 1.0.5)
  - rspec-stubbed_env (>= 1.0.18 -> >= 1.0.19)
  - stone_checksums (>= 1.0.10 -> >= 1.0.11)
  - yaml-converter (>= 0.2.7 -> >= 0.2.8)
  - yard-fence (>= 0.9.11 -> >= 0.9.12)
  - yard-lint (>= 1.13.1 -> >= 1.15.0)
  - yard-timekeeper (>= 0.2.10 -> >= 0.2.11)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - actions/dependency-review-action v5.0.0 (a1d282b36b6f3519aa1f3fc636f609c47dddb294) -> v5.0.1 (bbc44d14a204704ccc493733616cd1e93a0321ec)
  - github/codeql-action/analyze v4.39.1 (9b3254085494b55a0f7c4c2b3d2d52cc712ce370) -> v4.39.5 (915412ff23e8b7659517e607487dbeae018f2934)
  - github/codeql-action/autobuild v4.39.1 (9b3254085494b55a0f7c4c2b3d2d52cc712ce370) -> v4.39.5 (915412ff23e8b7659517e607487dbeae018f2934)
  - github/codeql-action/init v4.39.1 (9b3254085494b55a0f7c4c2b3d2d52cc712ce370) -> v4.39.5 (915412ff23e8b7659517e607487dbeae018f2934)
  - qltysh/qlty-action/coverage v2.5.0 (ebcd284bf32e36a030afe15f1e136c7be08b9506) -> v2.8.1 (56bee2d751c94b7bd8de22f64c9b5f398048e13f)
  - ruby/setup-ruby v1.335.0 (7f797815d8adceb1c412e7abefdd1ab4abc47a5f) -> v1.344.0 (78c62f2208e480ce3d5ae4dfd9b9e181acf48b63)
  - sarisia/actions-status-discord v1.16.0 (eb045afee445dc055c18d3d90bd0f244fd062708) -> v1.16.1 (74e2ad0c4e57ca8b9ba6aee75d5a7841497bbb87)

- Keep destination-preferred gemspec version loaders aligned with configured Ruby entrypoint paths.

- rspec.gemfile template uses released rspec_junit_formatter ~> 0.8 on Ruby >= 3.3 and keeps the pboling fork (invalid-UTF-8 fix) only for older Rubies ([#136](https://github.com/structuredmerge/structuredmerge-ruby/issues/136))

### Deprecated

### Removed

- Dead remove_excluded_changelog_transfer_entries helper; excluded-key pruning lives in kettle-changelog's TransferMerger, which now only prunes Unreleased (#151).

### Fixed

- Root Gemfile checksum fingerprints now include the config-derived default test bundle, so changing the default framework version triggers a re-render.

- README post-processing no longer treats badge image definitions (shields.io URLs) as workflow references, which stripped the inline badges that use them on every run. Compatible versioned engine badges (for example Truffle Ruby 33.0) whose workflow exists are now added as intended. (#133)

- [kc] alef-gemspec-spec-files: Kettle Jem now merges Alef-generated spec.files candidate lists and exclusion filters while retaining destination gem version metadata.

- Remove the Style/SafeNavigation offense from the generated gemfiles/modular/style_local.gemfile (spec&.version in the local_gem_satisfies? gemspec guard), so templated projects no longer carry a .rubocop_gradual.lock baseline entry for it

- Wire every configured StructuredMerge family gem in local templating bundles to prevent mixed local and registry dependency versions.

- Retemplating after an engine or workflow change no longer deletes transfer-keyed entries from released CHANGELOG sections (#150, #151); kettle-jem now requires kettle-changelog >= 1.0.19, which limits excluded-key pruning to `## [Unreleased]`. The spec that asserted the old remove-from-every-section behavior now asserts released history is preserved.

- README merge no longer duplicates template-owned sections nested inside a preserved destination section: preserved-section bodies now strip nested template-owned subsections, and extra preserved sections anchor only to template sections of equal-or-higher heading level so they are not inserted between a template parent and its nested sections

- Rakefile templating once again strips proven bundle-gem scaffold content (e.g. an eager require of rubocop/rake_task, which breaks release coverage boots) before merging the Rakefile template, instead of preserving scaffold lines forever as destination content; legitimate non-scaffold Rakefiles (alef/native, hand-maintained) keep their RSpec and default-task wiring. (GH#154)

- Templating now strips the bundle-gem scaffold's malformed contact line (a quoted mailto: href from bundler's CODE_OF_CONDUCT.md.tt .inspect bug) from the CODE_OF_CONDUCT.md merge input via markly AST, so newly scaffolded gems no longer carry an invalid URI that crashes yard-relative_markdown_links during the release changelog yard step. (GH#156)

### Security

## [7.1.42] - 2026-10-31

- TAG: [v7.1.42][7.1.42t]

### Changed

- [kc] kettle-jem/prepare: updated 24 project files:
  - configuration (1)
  - dependencies (23)

- [kc] kettle-jem/template: updated 5 project files:
  - code and tests (1)
  - dependencies (2)
  - documentation (1)
  - other (1)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.3.36 -> >= 1.3.37)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - ruby/setup-ruby v1.335.0 (7f797815d8adceb1c412e7abefdd1ab4abc47a5f) -> v1.336.0 (de492cf36cbab201753d720ce4f4e336cd688c94)

### Fixed

- Template sweep no longer deletes per-Ruby-version modular gemfile variants (x_std_libs r2/r3/r3.1 libs.gemfile and the std-lib gem variants they load) while a committed version-split loader still eval_gemfile's them; gemfile sweep deletions now respect the reference closure of the loaders that remain, so only genuinely unreferenced variants are pruned.

## [7.1.41] - 2026-10-29

- TAG: [v7.1.41][7.1.41t]
- COVERAGE: 93.52% -- 11582/12384 lines in 17 files
- BRANCH COVERAGE: 77.20% -- 4998/6474 branches in 17 files
- 20.48% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - anonymous_loader (>= 0.1.3 -> >= 0.1.4)
  - kettle-dev (>= 3.1.22 -> >= 3.1.24)
  - kettle-family (>= 1.3.29 -> >= 1.3.32)
  - version_gem (>= 1.1.15 -> >= 1.1.16)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - qltysh/qlty-action/coverage v2.4.0 (c9b09987143d1e4ac955f4803c7bea742102feb5) -> v2.5.0 (ebcd284bf32e36a030afe15f1e136c7be08b9506)
  - ruby/setup-ruby v1.333.0 (e1bd6146574da5e0795075b5319b300edb30c5b0) -> v1.334.0 (26e5b7d197ebf60545ee9667bcbace0be11ccaec)

- [kc] kettle-jem/prepare: updated 13 project files:
  - dependencies (13)
- [kc] kettle-jem/template: updated 10 project files:
  - code and tests (2)
  - dependencies (2)
  - documentation (1)
  - other (3)
  - workflows (2)
- kettle-jem: cold-start bootstrap runs now materialize the first `.github/FUNDING.yml` structurally from discovered funding facts (GitHub org, Open Collective org, configured platform tokens) instead of relying on the removed unconditional `tidelift:` key; configured runs continue to receive FUNDING.yml from packaged template application

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.3.34 -> >= 1.3.35)
  - duel (>= 0.1.0 -> >= 0.1.1)

- [kc] kettle-deps-floor-extraction: kettle-jem-deps-floor now delegates shared discovery, planning, AST edits, and CLI reporting to the kettle-deps-floor runtime gem while retaining Kettle Jem source defaults and changelog identity. Template sources with {KJ|...} placeholder tokens stay floor-managed through kettle-deps-floor's placeholder_pattern parsing.

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - ruby/setup-ruby v1.334.0 (26e5b7d197ebf60545ee9667bcbace0be11ccaec) -> v1.335.0 (7f797815d8adceb1c412e7abefdd1ab4abc47a5f)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - nomono (>= 1.1.16 -> >= 1.1.17)
  - kettle-dev (>= 3.1.25 -> >= 3.1.26)
  - kettle-changelog (>= 1.0.14 -> >= 1.0.15)
  - kettle-drift (>= 1.0.18 -> >= 1.0.19)
  - kettle-family (>= 1.3.35 -> >= 1.3.36)
  - kettle-test (>= 2.0.28 -> >= 2.0.29)
  - kettle-soup-cover (>= 3.0.15 -> >= 3.0.16)

### Fixed

- Gemspec template: the legacy (Ruby < 3.1) gem_version loader no longer require_relative's version.rb, which defined the gem's top-level namespace whenever the gemspec was evaluated (e.g. by bundler/setup), polluting the load path on old Rubies and breaking isolated-loading specs. It now loads version.rb anonymously via Module#module_eval (available on Ruby 2.2+); the Ruby < 2.2 load-path fallback is unchanged.

- Skip the generated coverage comment step for fork-originated pull requests, where GitHub's read-only token cannot create comments.

- Remove a stale `runtime_heads.gemfile` evaluation from existing `head` appraisals when the separate `dep-heads` appraisal already tests runtime dependency HEADs, avoiding conflicting duplicate requirements for extracted standard libraries.

- Curated x_std_lib modular Gemfiles by the shared Ruby-series bucket ranges; obsolete matrix files are removed when the destination raises its minimum Ruby.

- Cap the Ruby 2.x StringIO templates at the last compatible release lines, so dependency-floor updates cannot select incompatible releases.
- Limit automatic template dependency-floor updates to ordinary modular Gemfiles, their `_local` counterparts, and `vHEAD` lanes; Ruby-version compatibility matrix files remain curated.

- Legacy kettle-jem config handling: templating now fails closed with a clear error when both .structuredmerge/kettle-jem.yml and a legacy .kettle-jem.yml exist (the legacy file was previously ignored silently, dropping any settings it alone held, e.g. readme.corporate_sponsors), and a legacy-only .kettle-jem.yml is now moved to the canonical .structuredmerge/kettle-jem.yml path on apply (including prepare flows), with the legacy file removed.

- kettle-jem: Nomono bundler bootstrap payload now derives its activation floor from TEMPLATE_MANAGED_DEPENDENCIES (was a stale literal >= 1.1.16 while the managed floor is >= 1.1.17), so generated *_local.gemfile bootstraps can no longer drift from the managed nomono floor on floor bumps

### Added

- kettle-jem: corporate sponsor entries now accept optional `since`/`until` ISO 8601 dates defining the sponsorship window; entries render only while active, so lapsed or future sponsors can be listed in static config without manual README edits

- kettle-jem: corporate sponsor entries now support umbrella sponsors via `members` (e.g. Alpha-Omega backed by AWS, Google, Microsoft): the umbrella renders in the top logo row and members render as linked names in a `backed by` caption in the new `{KJ|README:CORPORATE_SPONSORS_DETAIL}` FLOSS Funding block; members support the same `since`/`until` window and cannot nest further

- kettle-jem: corporate sponsor configuration now accepts the explicit target_href and image_src keys alongside legacy url and img_src, preserving existing configs while supporting direct, date-bounded static sponsors.
- kettle-jem: opt-in Duel performance regression guards (https://github.com/sferik/duel-ruby), off by default. With `workflows.duel: true`, the full template generates the Perf workflow (`.github/workflows/perf.yml`), `gemfiles/modular/duel.gemfile` (Duel and StackProf on Ruby 3.4 or later only), a `perf` appraisal, the root Gemfile wiring, a `rake duel` task with a stub for older Rubies, the RuboCop include for `.duel.rb`, and the Duel README badge. It creates `.duel.rb` only when it is missing. While Duel is off, a project's own `.duel.rb`, `perf.yml`, and `duel.gemfile` are neither written nor removed.
- kettle-jem: `actions/download-artifact` joins the template workflow pins, for the Perf workflow's Comment job.
- kettle-jem: the Duel template follows Duel 0.1.1, which it now requires. The Perf workflow's Comment job posts a new comment only when Duel says to (by default when a benchmark fails, as `c.comment` in `.duel.rb` chooses), and never edits one, so the pull request keeps every report. `.duel.rb` adds only the Perf workflow to what Duel watches, as Duel 0.1.1 watches the benchmarks, `.duel.rb`, and the version files itself.

### Removed

- kettle-jem: Tidelift mentions removed from the generated README (subscription URLs are dead post-Sonar acquisition) and from the generated `.github/FUNDING.yml`, including stripping lingering `tidelift:` keys on retemplate; the README Enterprise Support section keeps only the `Lifted` package badge with the caption `Lifted through Tidelift, part of Sonar`; SECURITY.md keeps Tidelift as the security-report channel; the FLOSS Funding section is now split into Corporate Sponsorship (sponsor detail block + company pitch) and Individual Support subsections

## [7.1.40] - 2026-10-23

- TAG: [v7.1.40][7.1.40t]
- COVERAGE: 93.45% -- 11397/12196 lines in 17 files
- BRANCH COVERAGE: 77.11% -- 4911/6369 branches in 17 files
- 19.89% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.1.21 -> >= 3.1.22)
  - rubocop-lts-rspec (>= 1.0.7 -> >= 1.0.8)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - pozil/auto-assign-issue v4.0.2 (bec9ebf443592887b8f9bed643afafdfd3f62f1d) -> v4.1.0 (d6e511896e5f1d2408e74db74416647d8ff80c8c)
  - ruby/setup-ruby v1.332.0 (b1da4809b005e0178fe08a1d57317bffc00b7b4c) -> v1.333.0 (e1bd6146574da5e0795075b5319b300edb30c5b0)

## [7.1.39] - 2026-10-21

- TAG: [v7.1.39][7.1.39t]
- COVERAGE: 93.45% -- 11397/12196 lines in 17 files
- BRANCH COVERAGE: 77.09% -- 4910/6369 branches in 17 files
- 19.89% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.1.20 -> >= 3.1.21)
  - rubocop-minitest (>= 0.40.0 -> >= 0.41.0)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - github/codeql-action/analyze v4.39.0 (6f2ac81f5cd81fe351a197ba0b00d91d03cd2aee) -> v4.39.1 (9b3254085494b55a0f7c4c2b3d2d52cc712ce370)
  - github/codeql-action/autobuild v4.39.0 (6f2ac81f5cd81fe351a197ba0b00d91d03cd2aee) -> v4.39.1 (9b3254085494b55a0f7c4c2b3d2d52cc712ce370)
  - github/codeql-action/init v4.39.0 (6f2ac81f5cd81fe351a197ba0b00d91d03cd2aee) -> v4.39.1 (9b3254085494b55a0f7c4c2b3d2d52cc712ce370)
  - pozil/auto-assign-issue v4.0.1 (af6beea6bdf1e8eb373f061c5bc168681fc6d011) -> v4.0.2 (bec9ebf443592887b8f9bed643afafdfd3f62f1d)
  - ruby/setup-ruby v1.331.0 (824c0e29fdfc7d689c191c27acc969d2d04b7dd8) -> v1.332.0 (b1da4809b005e0178fe08a1d57317bffc00b7b4c)

- kettle-jem-deps-floor: removed the rubocop-minitest FLOOR_HOLDS entry. standard 1.57 requires rubocop ~> 1.91, so rubocop-minitest 0.41.0 (rubocop >= 1.89) is resolvable again and the floor is no longer held.

- [kc] kettle-jem/prepare: updated 7 project files:
  - dependencies (7)

- [kc] kettle-jem/template: updated 6 project files:
  - code and tests (1)
  - dependencies (2)
  - other (1)
  - workflows (2)

### Fixed

- kettle-jem: force `accept_template` strategy for `.licenserc.yaml` — it is fully generated from `license_eye` config tokens, and merge semantics kept stale version-pinned dependency overrides forever, breaking destination license-eye workflows after gem bumps

## [7.1.38] - 2026-10-21

- TAG: [v7.1.38][7.1.38t]
- COVERAGE: 93.45% -- 11396/12195 lines in 17 files
- BRANCH COVERAGE: 77.08% -- 4909/6369 branches in 17 files
- 19.89% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.3.28 -> >= 1.3.29)

## [7.1.37] - 2026-10-21

- TAG: [v7.1.37][7.1.37t]
- COVERAGE: 93.45% -- 11396/12195 lines in 17 files
- BRANCH COVERAGE: 77.08% -- 4909/6369 branches in 17 files
- 19.89% documented

### Changed

- [kc] kettle-jem/prepare: updated 6 project files:
  - dependencies (6)

- [kc] kettle-jem/template: updated 4 project files:
  - code and tests (1)
  - dependencies (2)
  - other (1)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - appraisal2 (>= 3.2.5 -> >= 3.2.6)
  - appraisal2-rubocop (>= 1.0.4 -> >= 1.0.5)
  - kettle-dev (>= 3.1.19 -> >= 3.1.20)
  - kettle-family (>= 1.3.25 -> >= 1.3.28)

### Fixed

- VersionGem bootstrap: emit a compact `%w[version.rb version_gem.rb]` paths loader in the managed version coverage example so generated specs satisfy the default `RSpec/ExampleLength` (Max: 5), and rewrite both previously emitted multi-line array forms (with or without trailing comma) to the compact form on templating.

- Stop materializing exact sibling version pins (= x.y.z) into generated Gemfile and modular *_local.gemfile nomono requirement hashes. The destination's own gemspec already enforces those constraints dynamically via the gemspec directive, so the literal copies only went stale on family version bumps and broke bundle resolution (prepare_lockfiles) before templating could refresh them. Flexible constraints (floors) are still materialized.

- Include ast-crispr-toml in generated local StructuredMerge Gemfiles so Kettle-family and sibling TOML versions resolve from the same checkout.

- Bound JRuby dep-heads bundle and native-extension build concurrency to prevent memory exhaustion on constrained runners

## [7.1.36] - 2026-10-20

- TAG: [v7.1.36][7.1.36t]
- COVERAGE: 93.45% -- 11392/12191 lines in 17 files
- BRANCH COVERAGE: 77.08% -- 4908/6367 branches in 17 files
- 19.90% documented

### Fixed

- Recognize linked Git worktrees of the local RuboCop-LTS checkout and skip redundant branch switching during templating.

## [7.1.35] - 2026-10-20

- TAG: [v7.1.35][7.1.35t]
- COVERAGE: 93.46% -- 11385/12182 lines in 17 files
- BRANCH COVERAGE: 77.09% -- 4907/6365 branches in 17 files
- 19.87% documented

### Fixed

- Match direct-versus-modular dependency decisions across a modular Gemfile and its _local.gemfile counterpart.

## [7.1.34] - 2026-10-20

- TAG: [v7.1.34][7.1.34t]
- COVERAGE: 93.45% -- 11380/12178 lines in 17 files
- BRANCH COVERAGE: 77.09% -- 4907/6365 branches in 17 files
- 19.84% documented

### Changed

- [kc] kettle-jem/prepare: updated 10 project files:
  - dependencies (10)

- [kc] kettle-jem/template: updated 3 project files:
  - code and tests (1)
  - documentation (1)
  - other (1)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.1.18 -> >= 3.1.19)
  - kettle-family (>= 1.3.22 -> >= 1.3.25)
  - nomono (>= 1.1.10 -> >= 1.1.14)

### Fixed

- Monorepo member Gemfiles now wire every family sibling as a local path dependency, not just the dependency-reachable closure: monorepo CI must never resolve family members from the registry, whose published metadata conflicts with the local graph whenever the family is mid-release (version-coupled sibling pins target the next, unpublished version).

- [kc] shape-aware-nomono-requirements: Scope all-sibling path wiring and automatic local lock normalization to monorepo topology, and forward project-fact requirements through eval_nomono_gems in generated Gemfiles.

- [kc] shared-nomono-overrides: Use Nomono 1.1.10 shared overrides instead of template-side dependency replacement in local coverage and templating Gemfiles; preserve fact requirements during repeated bootstrap normalization.

## [7.1.33] - 2026-10-19

- TAG: [v7.1.33][7.1.33t]
- COVERAGE: 93.42% -- 11362/12162 lines in 17 files
- BRANCH COVERAGE: 77.04% -- 4891/6349 branches in 17 files
- 19.80% documented

### Added

- Version gate for local gemfile wiring: _local.gemfile now declares local_gem_requirements from the same template facts style.gemfile uses (KJ|RUBOCOP_LTS_CONSTRAINT, KJ|RUBOCOP_RUBY_CONSTRAINT) and path-wires a local gem only when its checkout version satisfies the requirement; unsatisfied checkouts fall back to the registry declaration. ensure_local_gem_requirements_from_template re-injects the hash after the AST merge, which drops hash assignments absent from the destination.

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.12 -> >= 1.0.13)
  - kettle-dev (>= 3.1.15 -> >= 3.1.18)
  - kettle-family (>= 1.3.11 -> >= 1.3.22)

## [7.1.32] - 2026-10-17

- TAG: [v7.1.32][7.1.32t]
- COVERAGE: 93.48% -- 11335/12125 lines in 17 files
- BRANCH COVERAGE: 77.15% -- 4881/6327 branches in 17 files
- 19.72% documented

### Fixed

- Curated binstub generation now includes kettle-changelog, so templated gems get bin/kettle-changelog during install and pass family readiness gates

- [kc] curated-binstubs-turbo-changelog: Curated binstub generation now includes turbo_tests2 and kettle-changelog, so templated gems get bin/turbo_tests2 (kettle-test runner, CI step) and bin/kettle-changelog during install and pass family readiness gates

## [7.1.31] - 2026-10-17

- TAG: [v7.1.31][7.1.31t]
- COVERAGE: 93.48% -- 11335/12125 lines in 17 files
- BRANCH COVERAGE: 77.15% -- 4881/6327 branches in 17 files
- 19.72% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.10 -> >= 1.0.12)
  - kettle-dev (>= 3.1.13 -> >= 3.1.15)
  - kettle-drift (>= 1.0.16 -> >= 1.0.17)
  - kettle-family (>= 1.3.10 -> >= 1.3.11)
  - kettle-soup-cover (>= 3.0.12 -> >= 3.0.13)
  - kettle-test (>= 2.0.25 -> >= 2.0.27)
  - nomono (>= 1.1.7 -> >= 1.1.8)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - github/codeql-action/analyze v4.38.3 (24c54180a607b1449ed407dd24f251e4e9147c8d) -> v4.39.0 (6f2ac81f5cd81fe351a197ba0b00d91d03cd2aee)
  - github/codeql-action/autobuild v4.38.3 (24c54180a607b1449ed407dd24f251e4e9147c8d) -> v4.39.0 (6f2ac81f5cd81fe351a197ba0b00d91d03cd2aee)
  - github/codeql-action/init v4.38.3 (24c54180a607b1449ed407dd24f251e4e9147c8d) -> v4.39.0 (6f2ac81f5cd81fe351a197ba0b00d91d03cd2aee)

## [7.1.30] - 2026-10-15

- TAG: [v7.1.30][7.1.30t]
- COVERAGE: 93.50% -- 11359/12149 lines in 17 files
- BRANCH COVERAGE: 77.27% -- 4917/6363 branches in 17 files
- 19.72% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.9 -> >= 1.0.10)
  - kettle-dev (>= 3.1.11 -> >= 3.1.13)
  - kettle-test (>= 2.0.24 -> >= 2.0.25)
  - rspec-stubbed_env (>= 1.0.6 -> >= 1.0.17)
  - turbo_tests2 (>= 3.2.14 -> >= 4.0.0)

- [kc] kettle-jem/template: updated 7 project files:
  - code and tests (1)
  - dependencies (4)
  - documentation (1)
  - other (1)

- JRuby workflow templates now cap worker JVMs at 2 (TURBO_TESTS2_MAX_PROCESSES=2) alongside the -Xmx1280m heap cap, and truffleruby workflow templates no longer force serial-only lanes (MAX_PROCESSES 1 -> 2): turbo_tests2 workers are spawn-based and engine-portable, so JVM engines run parallel workers safely once workers x per-worker heap is bounded under the runner RAM; the old serial-only setting wasted CI time and made lanes trip the stall watchdog on legitimately long tests

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - ruby/setup-ruby v1.328.0 (e81a8fa391b11a595c1b7ed84177cc0fe02faf83) -> v1.329.0 (651ff0d62c5c79bed6d53ec518387aae20e72c1a)

- Dependency floors raised: turbo_tests2 4.0.0 (drops parallel_tests for runtime_groups) in the template gemspec and managed-floors registry

### Fixed

- JRuby workflow templates now set TURBO_TESTS2_WATCHDOG_SECONDS=1500 (matching the truffleruby serial-lane margin): JRuby engines cannot fork, so turbo_tests2 runs serial and a single slow spec could exceed the previous 900s watchdog and fail the whole lane (jruby-9.2 killed mid-run after 805 passing examples)

- JRuby workflow templates now cap each turbo_tests2 worker JVM at -Xmx1280m via JRUBY_OPTS: without a cap JRuby defaults to 1/4 of runner RAM per worker and concurrent workers get OOM-killed silently mid-run, which the watchdog then reports as total worker silence (the jruby-9.2 lane died this way with 805 examples passing)

## [7.1.29] - 2026-10-11

- TAG: [v7.1.29][7.1.29t]
- COVERAGE: 93.49% -- 11342/12132 lines in 17 files
- BRANCH COVERAGE: 77.26% -- 4907/6351 branches in 17 files
- 19.68% documented

### Added

- Engine-incompatible dev-dependency detection (case 3 of the dev-dependency
  conflict policy, GEMSPEC_DEV_DEPENDENCY_PLAN.md Phase 4): a direct
  development dependency with a `KNOWN_GEM_CONFLICT_RESOLUTIONS`
  `:engine_incompatible` entry now surfaces a `dependency_conflicts.resolve`
  review entry when it doesn't support one or more of the project's declared
  `engines:` and has no template-managed modular home. Pilot registry entry:
  `sqlite3` (no `jruby`-platform release ever published). Shares the same
  `dependency_conflicts.resolve` list, decision-matching, and review gate as
  the existing template-managed (case 1) conflicts, and the same
  auto-resolution path for any future entry in this category with
  `force_review: false`.
- `workflows.framework_matrix` gemfiles for gems tracked by kettle-rb's
  `Kettle::Rb::GemFloors` (activemodel, activerecord, activesupport, sqlite3)
  require the minor series' security floor when the version's requirement
  still admits the series' first release (e.g.
  `gem "activerecord", "~> 7.1.0", ">= 7.1.6"`), and carry a `# kettle-rb:`
  warning comment when no release in the series fixes an advisory.

- kettle-jem-template-20260913-001 - Templating now also surfaces a review
  entry in `dependency_conflicts.resolve` when a direct development
  dependency doesn't support one or more of this project's declared
  `engines:` and has no template-managed modular home (e.g. `sqlite3` on
  `jruby`). Review each entry and pick a resolution per the project's own
  engine support needs.

- Templating plan phases now prefetch the tree-sitter-language-pack grammars used by template merges (bash, go, html, json, json5, markdown, rbs, ruby, rust, toml, tsx, typescript, yaml) through the language pack's hot-load API before recipes run, so on-demand grammar downloads happen up front with attributable diagnostics instead of failing inside a merge. Configure via KJ_TSLP_PREFETCH_LANGUAGES (space/comma list, or false to disable).

- kettle-jem-deps-floor: add FLOOR_HOLDS registry to exclude a dependency floor from automatic raising when a newer release would produce an unresolvable dependency set in generated projects. Held floors are skipped during planning and reported separately (held_floors in JSON, a 'held' line in text output) so the exclusion is auditable rather than silent. First entry: rubocop-minitest (0.41.0 needs rubocop >= 1.89, but standard ~> 1.56 caps rubocop at ~> 1.88).

- Add Kettle::Rb::PlatformSupport: generated OS-platform support evidence for CI matrix generation. Introduces the CI OS-family vocabulary (linux, macos, windows) as a fourth, explicitly distinct platform vocabulary, with runner-label mapping and per-engine support claims that each carry a citation. TruffleRuby Windows support (zero Windows assets across all releases) and the RubyInstaller series (including ARM64 from 3.4) are derived from live APIs on regeneration; every other claim is documentation-sourced. Regenerate with rake kettle:rb:platform_support:generate.

- kettle-jem: first-class OS-platform support for the CI matrix (spec slice 1038). A new documented `platforms:` config key (CI OS families linux/macos/windows; default linux+macos, Windows opt-in only) drives generation of the current.yml OS matrix from facts via new KJ|CI:OS_MATRIX_ENTRIES and KJ|CI:OS_TEST_STEPS tokens, and a generated KJ|README:PLATFORM_SUPPORT_TABLE tier table under Runtime and Platform Support. Re-templating a repo with existing Windows CI detects and preserves windows via workflow evidence, both in the injected config key and in the facts themselves, so first-run templating cannot silently drop Windows coverage. Platform evidence lives in Kettle::Rb::PlatformSupport (kettle-rb 0.1.17+), with per-claim citations.

### Changed

- Require kettle-rb `>= 0.1.14` (security floor data).
- The `sqlite3` `KNOWN_GEM_CONFLICT_RESOLUTIONS` reason now points at a
  `platforms: [:ruby]` modular gemfile (kettle-jem-appraisals generates
  `gemfiles/modular/activerecord_support/*.gemfile`) instead of saying sqlite3
  has no modular home.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - gitmoji-regex (>= 2.0.13 -> >= 2.0.15)
  - kettle-changelog (>= 1.0.8 -> >= 1.0.9)
  - kettle-dev (>= 3.1.5 -> >= 3.1.10)
  - kettle-drift (>= 1.0.15 -> >= 1.0.16)
  - kettle-family (>= 1.3.3 -> >= 1.3.10)
  - kettle-soup-cover (>= 3.0.11 -> >= 3.0.12)
  - kettle-test (>= 2.0.23 -> >= 2.0.24)
  - nomono (>= 1.1.6 -> >= 1.1.7)
  - reek (>= 6.5.0 -> >= 6.6.0)
  - rubocop-lts-rspec (>= 1.0.6 -> >= 1.0.7)
  - rubocop-minitest (>= 0.40.0 -> >= 0.41.0)
  - standard (>= 1.56.0 -> >= 1.57.0)
  - turbo_tests2 (>= 3.2.12 -> >= 3.2.14)
  - yaml-converter (>= 0.2.6 -> >= 0.2.7)
  - yard-fence (>= 0.9.9 -> >= 0.9.10)
  - yard-timekeeper (>= 0.2.7 -> >= 0.2.9)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - actions/upload-artifact v7.0.1 (043fb46d1a93c77aae656e7c1c64a875d1fc6a0a) -> v7.0.2 (cf430e030ddbb5b0abf93d22962f4752f3646cd9)
  - appraisal-rb/setup-ruby-flash v2.7 (b7ed1caf57f7986cedd2acca8624960b0820bc9a) -> v2.14 (6f8ad36ba7488db591541483afb5464d01e8861b)
  - github/codeql-action/analyze v4.38.2 (2892aa5e19bbd11bc0cff5427e3b750a04d9e3c2) -> v4.38.3 (24c54180a607b1449ed407dd24f251e4e9147c8d)
  - github/codeql-action/autobuild v4.38.2 (2892aa5e19bbd11bc0cff5427e3b750a04d9e3c2) -> v4.38.3 (24c54180a607b1449ed407dd24f251e4e9147c8d)
  - github/codeql-action/init v4.38.2 (2892aa5e19bbd11bc0cff5427e3b750a04d9e3c2) -> v4.38.3 (24c54180a607b1449ed407dd24f251e4e9147c8d)
  - ruby/setup-ruby v1.327.0 (14594264cd68ce8a2345dd349bc3d138a4ef85c8) -> v1.328.0 (e81a8fa391b11a595c1b7ed84177cc0fe02faf83)

- [kc] kettle-jem/prepare: updated 14 project files:
  - dependencies (14)

- [kc] kettle-jem/template: updated 12 project files:
  - code and tests (1)
  - other (1)
  - workflows (10)

- The templating workflow template now restores tree-sitter-language-pack grammar downloads from actions/cache keyed by the templating lockfiles, keeping the self-test off the network in the common case; a cache miss falls back to the in-run tslp_prefetch phase.

- [kc] license-eye-workflow-retry: The generated `.github/workflows/license-eye.yml` retries the license check once before failing. The pinned `apache/skywalking-eyes/dependency` action is a composite that builds license-eye from source on every run, and its own dependency cache is broken upstream: `dependency/action.yml` passes `cache-dependency-path: ${{ github.action_path }}/go.sum`, but `go.sum` lives at the action's repository root rather than in `dependency/` (404 versus 200). setup-go therefore logs "Restore cache failed: Some specified paths were not resolved", the module cache never restores, and each run re-downloads roughly 35 Go modules and re-runs `make`. Every templated repository is consequently exposed to a transient `proxy.golang.org` error on every push; one such run failed with `stream error: stream ID 133; INTERNAL_ERROR; received from peer` after eleven consecutive successes. The retry uses the same `[Attempt 1]`/`[Attempt 2]` idiom as the generated Ruby matrix workflows, and the action pin is unchanged.

- Drop TruffleRuby 23.0 and TruffleRuby HEAD from generated CI. Both deadlocked in the parallel test worker pool during the turbo_tests2 v3.2.14 release: 23.0 was cancelled after hitting its own 30-minute cap with orphan ruby processes terminated, and HEAD ran to GitHub's 6-hour ceiling before being cancelled. 23.0 already carried the serial-worker mitigation (TURBO_TESTS2_MAX_PROCESSES=1), and its log shows '1 processes for 13 specs' followed by 29 minutes of silence, so forcing a single worker did not resolve the deadlock. Removes the truffleruby-23.0 workflow and json gemfile templates, the truffleruby job from the heads workflow template, and the matching README compatibility badges and reference definitions. TruffleRuby 23.1, 24.2, 25.0, 33.0 and current all pass and remain generated; the heads workflow keeps its ruby-head and jruby-head jobs, which both succeed.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.1.10 -> >= 3.1.11)

### Removed

- The `commonmarker-merge` and `kramdown-merge` runtime dependencies, and their
  entries in the local sibling and `templating_local.gemfile` path lists.
  kettle-jem merges Markdown with markly (via `ast-crispr-markdown-markly` and
  `markly-merge`); other Markdown backends are still used when a project installs
  them, but are no longer forced on every bundle. This also stops `commonmarker`'s
  native extension from being compiled, which fails on ruby-head.

### Fixed

- The packaged `Gemfile` no longer overrides `git_source(:github)` with an SSH
  URL. The override was recorded in `Gemfile.lock` as `git@github.com` remotes,
  which CI runners cannot clone; Bundler's built-in HTTPS source is used again.
  Templating now also removes existing overrides of Bundler's built-in git
  sources (`git_source(:github)`, `:gist`, `:bitbucket`) from destination
  Gemfiles, including the managed monorepo root Gemfile.

- Generated Ruby 4 extracted-stdlib Gemfiles now include `ostruct` so suites
  that require it can run on Rubies where it is no longer bundled by default.
- Regenerate `sig/*.rbs` signature stubs from the template instead of merging them, preventing a duplicate top-level declaration when the detected namespace kind (module vs. class) changes between runs.
- Gemspec `spec.files` merging now preserves a destination-only `enumerate_package_files.call("...")` splat for any project-specific directory, matching how `enumerate_package_glob.call(...)` splats were already preserved regardless of the glob pattern, instead of raising an unsupported-assignment error.

- Generated current-MRI workflows now use setup-ruby-flash v2.7, which validates rv-installed bundles before Appraisal and repairs incomplete native-extension installs through Bundler.

- Local template runs retain the released kettle-jem floor in remote templating Gemfiles.

- Run duplicate drift detection after all template orchestration mutations, and generate shared nomono resolver options only once in local Gemfiles.

- Template the bin/turbo_tests2 launcher required by Windows current-workflow tests.

- Refresh locked StructuredMerge sibling gems during local template preparation so Bundler cannot retain stale registry versions.

- Local template runs now preserve the released kettle-jem floor in gemspecs as well as remote Gemfiles.

- Local Gemfile bootstraps now load nomono's Bundler DSL from the path source recorded in Gemfile.lock, avoiding activation of an older installed release during local templating.

- Root and Kettle Changelog Gemfile bootstraps now load Nomono's Bundler DSL from a path-locked checkout instead of activating an installed Nomono release.

- Nomono bootstrap normalization is now idempotent and removes duplicate generated loader blocks after repeated template preparation.

- Kettle Changelog local Gemfile bootstraps now preserve their conditional block indentation when loading Nomono from a path-locked checkout.

- Kettle Changelog's modular bootstrap now reads the project-root Gemfile.lock, so path-locked Nomono is not mistaken for an installed release.

- Prevent commit hooks from resolving repository-local Bundler binstubs when checking commit messages.

- Keep local template dependencies out of generated Appraisal bundles.

- Use Kettle Dev's shared path identity logic when reconciling template and project paths.

- Update the generated appraisal style-toolchain gate to Ruby 3.3 so Ruby 3.2 builds do not resolve unsupported lint dependencies.

- Normalize local nomono bootstrap blocks as a single AST-bounded region, including Gemfiles whose local_gems assignment uses an array literal; keep appraisal style-gate comments attached to their Ruby-version condition.

- Preserve destination Markdown link definitions referenced by README sections retained during templating.

- Include files created by template orchestration steps in change accounting and maintenance changelog entries.

- Local style Gemfiles now include the configured rubocop-packaging plugin, matching the generated RuboCop configuration.

- Generated Gemfiles now include extracted standard-library dependencies on Windows, and only include rubocop-on-rbs on Ruby 3.3 and newer.

- Generated GitHub Actions workflows now pin setup-ruby-flash v2.13 so Windows native gems receive the MSYS2 dependency prefixes required by Psych and OpenSSL.

- Generated GitHub Actions workflows now pin setup-ruby-flash v2.14, which passes Windows-native MSYS2 prefixes and installs the CA trust bundle for OpenSSL.

- Avoid duplicate rubocop-packaging declarations when local style Gemfiles are evaluated.

- The StructuredMerge family link in generated READMEs now points to the consolidated StructuredMerge repository.

- Hold template style.gemfile rubocop-minitest floor at 0.40: version 0.41.0 requires rubocop >= 1.89.0 while standard (~> 1.56) caps rubocop at ~> 1.88.0, making the generated style bundle unsatisfiable and breaking family re-templating (kettle-family template --execute).

- Include modular dependency conflict decisions in template checksums so corrected Gemfile policies are reapplied.

- [kc] deps-floor-changelog-carry-forward: kettle-jem-deps-floor dropped changelog records for dependency floors raised earlier in the same Unreleased cycle that the current run did not touch, because its consolidated [kc] entry was rebuilt from only the current run's changes while the keyed upserter replaces the prior entry wholesale. Existing ranges are now parsed and carried forward, so each floor keeps its earliest baseline and its newest target.

- [kc] workflow-pins-changelog-carry-forward: kettle-jem-workflow-pins dropped changelog records for GitHub Actions re-pinned earlier in the same Unreleased cycle that the current run did not touch, for the same reason as kettle-jem-deps-floor. Existing pin ranges are now parsed and carried forward, keeping each action's earliest baseline ref and newest target ref.

- [kc] git-add-path-escaping-symlinked-home: kettle-jem-deps-floor and kettle-jem-workflow-pins could pass a parent-directory escaping path to git add -- when the project root and the git worktree root were two valid spellings of the same directory, as on hosts where /home is a symlink to /var/home and TMPDIR reports the symlink spelling while git rev-parse --show-toplevel reports the realpath spelling. Both tools now relativize through Kettle::Jem::RelativePaths, which canonicalizes both sides before comparing and refuses to return an escaping path.

- Always load the StructuredMerge sibling closure when `STRUCTUREDMERGE_DEV` is set, not only when `K_JEM_TEMPLATING` is set. StructuredMerge is no longer a templating-only concern: `kettle-changelog` reaches it at runtime through `ast-crispr-markdown-markly` -> `markdown-merge` -> `tree_haver`, so the test, lint, and release bundles resolve the family too. While the family is only partially released, the registry copies pin the last published version with an exact requirement, which cannot be satisfied next to a local lockstep version, and version solving failed for every command in the member bundle rather than only for lint. The generated main `Gemfile` and shim `Gemfile` now evaluate `gemfiles/modular/templating.gemfile` when either flag is set; neither flag set still skips it, so CI and released-mode resolution are unchanged.

- The templated `gemfiles/modular/style_local.gemfile` passed `root: ["src", "rubocop-lts"]` to `eval_nomono_gems`, which nomono resolves through `join_home` to `$HOME/src/rubocop-lts`. The rubocop-lts family actually lives at `$HOME/src/my/rubocop-lts`, so `RUBOCOP_LTS_DEV=true` silently selected a stale sibling checkout when one existed and a missing tree otherwise. Now `["src", "my", "rubocop-lts"]`, matching the other sibling templates and nomono's own default root. Already-templated projects keep the stale root until re-templated.

- kettle-jem: the packaged current.yml Windows test step hardcoded `bin/turbo_tests2`, correct for exactly one destination (and inconsistent even there, since its exec_cmd is kettle-test). The generated step now invokes the destination's own configured test command, resolved to its binstub from ci.exec_cmd. Also: the kettle-dev family local-gems wiring now includes kettle-rb, so destinations can develop against unreleased kettle-rb with KETTLE_DEV_DEV.

## [7.1.28] - 2026-09-10

- TAG: [v7.1.28][7.1.28t]
- COVERAGE: 93.67% -- 11268/12030 lines in 16 files
- BRANCH COVERAGE: 77.10% -- 4794/6218 branches in 16 files
- 18.11% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.3.0 -> >= 1.3.1)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - github/codeql-action/analyze v4.37.9 (cdf488f595d80d6e07e03d4674febd5ab45fa938) -> v4.38.0 (b96794f015dfd88f77b49b1c93e0fa7110f94c63)
  - github/codeql-action/autobuild v4.37.9 (cdf488f595d80d6e07e03d4674febd5ab45fa938) -> v4.38.0 (b96794f015dfd88f77b49b1c93e0fa7110f94c63)
  - github/codeql-action/init v4.37.9 (cdf488f595d80d6e07e03d4674febd5ab45fa938) -> v4.38.0 (b96794f015dfd88f77b49b1c93e0fa7110f94c63)

## [7.1.27] - 2026-09-10

- TAG: [v7.1.27][7.1.27t]
- COVERAGE: 93.67% -- 11269/12030 lines in 16 files
- BRANCH COVERAGE: 77.10% -- 4794/6218 branches in 16 files
- 18.11% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.34 -> >= 3.1.0)
  - kettle-family (>= 1.2.100 -> >= 1.3.0)

## [7.1.26] - 2026-09-10

- TAG: [v7.1.26][7.1.26t]
- COVERAGE: 93.67% -- 11268/12030 lines in 16 files
- BRANCH COVERAGE: 77.10% -- 4794/6218 branches in 16 files
- 18.11% documented

### Added

- Curated Bundler binstub generation now includes `rubocop-gradual`.

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.33 -> >= 3.0.34)
  - kettle-family (>= 1.2.97 -> >= 1.2.100)

- [kc] kettle-jem/prepare: updated 10 project files:
  - dependencies (10)

- [kc] kettle-jem/template: updated 5 project files:
  - code and tests (1)
  - dependencies (3)
  - other (1)

### Fixed

- [kc] kettle-jem/template-file-tracking: Track distinct changed template files across repeated Unreleased template runs.

- Keep branch-stack release CI active by managing the r*_*-*-v* GitHub Actions push trigger.

- Allow KETTLE_DEV_DEV to override a directly declared kettle-dev development dependency in local coverage Gemfiles.

- Predeclare the intentional version_gem runtime-heads dependency overlap in generated Kettle Jem configuration.

- Preserve declared kettle-dev requirements when local coverage and templating Gemfiles replace it with a workspace path.

## [7.1.25] - 2026-09-08

- TAG: [v7.1.25][7.1.25t]
- COVERAGE: 93.66% -- 11248/12010 lines in 16 files
- BRANCH COVERAGE: 77.04% -- 4786/6212 branches in 16 files
- 18.14% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.96 -> >= 1.2.97)

## [7.1.24] - 2026-09-08

- TAG: [v7.1.24][7.1.24t]
- COVERAGE: 93.66% -- 11248/12010 lines in 16 files
- BRANCH COVERAGE: 77.04% -- 4786/6212 branches in 16 files
- 18.14% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.95 -> >= 1.2.96)

### Fixed

- Preserve destination README Advanced Usage sections and their reference definitions during template merges.

- [kc] kettle-jem/template-destination-preservation: Preserve destination Markdown, retain the required version_gem runtime dependency for dedicated entrypoints, and rebuild RuboCop Gradual work lists after template dependency and style-rule updates.

- Rebuild the RuboCop Gradual work list after templating so generated-code, dependency, and rubocop-lts updates cannot retain stale cop names or locations.

## [7.1.23] - 2026-09-07

- TAG: [v7.1.23][7.1.23t]
- COVERAGE: 93.66% -- 11251/12013 lines in 16 files
- BRANCH COVERAGE: 77.07% -- 4789/6214 branches in 16 files
- 18.13% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.32 -> >= 3.0.33)

### Fixed

- Externalize active template tooling from gemspecs, remove legacy gem-release declarations from managed Gemfiles and gemspecs, and enforce self-test divergence thresholds inclusively.

- Load Bundler before JSON in maintenance executables so Ruby 4 default JSON activation cannot conflict with the project bundle.

- Declare JSON v2 as a Kettle Jem development dependency for repository-local maintenance executables.

- Keep managed dependency reconciliation specs aligned with their declared requirements.

## [7.1.22] - 2026-09-07

- TAG: [v7.1.22][7.1.22t]
- COVERAGE: 93.66% -- 11247/12008 lines in 16 files
- BRANCH COVERAGE: 77.06% -- 4787/6212 branches in 16 files
- 18.04% documented

### Fixed

- Reconcile managed template-tool dependency requirements in their existing declarations before template bootstrapping, and maintain their floors with kettle-jem-deps-floor.

- Derive injected kettle-jem template requirements from VersionGem major, minor, and current version so releases cannot leave a stale self-dependency floor.

## [7.1.21] - 2026-09-07

- TAG: [v7.1.21][7.1.21t]
- COVERAGE: 93.62% -- 11176/11937 lines in 16 files
- BRANCH COVERAGE: 77.01% -- 4759/6180 branches in 16 files
- 18.01% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.94 -> >= 1.2.95)
  - kettle-jem (>= 7.1.19 -> >= 7.1.20)

## [7.1.20] - 2026-09-07

- TAG: [v7.1.20][7.1.20t]
- COVERAGE: 93.62% -- 11176/11937 lines in 16 files
- BRANCH COVERAGE: 77.01% -- 4759/6180 branches in 16 files
- 18.01% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.31 -> >= 3.0.32)
  - kettle-jem (>= 7.1.18 -> >= 7.1.19)

## [7.1.19] - 2026-09-07

- TAG: [v7.1.19][7.1.19t]
- COVERAGE: 93.62% -- 11176/11937 lines in 16 files
- BRANCH COVERAGE: 77.01% -- 4759/6180 branches in 16 files
- 18.01% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.93 -> >= 1.2.94)
  - kettle-jem (>= 7.1.17 -> >= 7.1.18)

## [7.1.18] - 2026-09-07

- TAG: [v7.1.18][7.1.18t]
- COVERAGE: 93.62% -- 11176/11937 lines in 16 files
- BRANCH COVERAGE: 77.01% -- 4759/6180 branches in 16 files
- 18.01% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.84 -> >= 1.2.93)

- [kc] kettle-jem/prepare: updated 15 project files:
  - dependencies (15)

- [kc] kettle-jem/template: updated 4 project files:
  - code and tests (2)
  - other (2)

### Fixed

- Allocate template worker pools from the active kettle-family wave width when provided.

- Apply the family template worker budget to post-template Appraisal generation.

## [7.1.17] - 2026-09-06

- TAG: [v7.1.17][7.1.17t]
- COVERAGE: 93.62% -- 11160/11920 lines in 16 files
- BRANCH COVERAGE: 76.97% -- 4749/6170 branches in 16 files
- 17.92% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.28 -> >= 3.0.30)
  - kettle-family (>= 1.2.82 -> >= 1.2.83)
  - kettle-jem (>= 7.1.15 -> >= 7.1.16)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.83 -> >= 1.2.84)

### Fixed

- Apply StructuredMerge local template dependencies on the active development platform.

## [7.1.16] - 2026-09-01

- TAG: [v7.1.16][7.1.16t]
- COVERAGE: 93.62% -- 11159/11920 lines in 16 files
- BRANCH COVERAGE: 76.97% -- 4749/6170 branches in 16 files
- 17.92% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.27 -> >= 3.0.28)
  - kettle-family (>= 1.2.80 -> >= 1.2.82)

- [kc] kettle-jem/template: updated 1592 project files:
  - code and tests (80)
  - configuration (48)
  - dependencies (588)
  - documentation (36)
  - other (492)
  - workflows (348)

### Fixed

- Use RUBOCOP_LTS_DEV for generated RuboCop-LTS local workspace wiring while accepting RUBOCOP_LTS_LOCAL as a legacy input alias.

- Remove the legacy RUBOCOP_LTS_LOCAL mise environment key during template installation.

- Correct legacy RuboCop-LTS mise selector migration when its value is false.

- Prevent inherited changelog paths from redirecting template maintenance updates.

- Boot workflow-pin maintenance through the repository bundle to avoid mixing installed and checkout Kettle Jem code.

## [7.1.15] - 2026-09-01

- TAG: [v7.1.15][7.1.15t]
- COVERAGE: 93.62% -- 11131/11890 lines in 16 files
- BRANCH COVERAGE: 76.95% -- 4740/6160 branches in 16 files
- 17.95% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.79 -> >= 1.2.80)
  - kettle-jem (>= 7.1.13 -> >= 7.1.14)

- [kc] kettle-jem/prepare: updated 8 project files:
  - dependencies (8)

- [kc] kettle-jem/template: updated 3 project files:
  - code and tests (1)
  - dependencies (1)
  - other (1)

## [7.1.14] - 2026-09-01

- TAG: [v7.1.14][7.1.14t]
- COVERAGE: 93.61% -- 11130/11890 lines in 16 files
- BRANCH COVERAGE: 76.95% -- 4740/6160 branches in 16 files
- 17.95% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.24 -> >= 3.0.27)
  - kettle-family (>= 1.2.74 -> >= 1.2.77)

- [kc] kettle-jem/template: updated 398 project files:
  - code and tests (20)
  - configuration (12)
  - dependencies (147)
  - documentation (9)
  - other (123)
  - workflows (87)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.77 -> >= 1.2.79)

### Fixed

- Preserve destination .gitignore rules while adding template ignore rules, retain SSH GitHub sources, and keep Bundler lockfile checksums during template normalization.

- Preserve class namespaces and matching RBS declarations when templating version_gem package wrappers.

## [7.1.13] - 2026-08-31

- TAG: [v7.1.13][7.1.13t]
- COVERAGE: 93.62% -- 11103/11860 lines in 16 files
- BRANCH COVERAGE: 76.97% -- 4728/6143 branches in 16 files
- 17.96% documented

### Changed

- [kc] kettle-jem/template: updated 796 project files:
  - code and tests (40)
  - configuration (24)
  - dependencies (294)
  - documentation (18)
  - other (246)
  - workflows (174)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.65 -> >= 1.2.74)

### Fixed

- Preserve existing lockfile platforms and add the local host platform during template lockfile normalization.

- Preserve locked dependencies while adding the local host platform to template-normalized lockfiles.

- Preserved configured per-engine CI commands across workflow template updates.

- Invalidate workflow template checksums when a configured per-engine command changes.

## [7.1.12] - 2026-08-30

- TAG: [v7.1.12][7.1.12t]
- COVERAGE: 93.64% -- 11027/11776 lines in 16 files
- BRANCH COVERAGE: 76.95% -- 4698/6105 branches in 16 files
- 17.95% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.64 -> >= 1.2.65)

## [7.1.11] - 2026-08-29

- TAG: [v7.1.11][7.1.11t]
- COVERAGE: 93.64% -- 11027/11776 lines in 16 files
- BRANCH COVERAGE: 76.95% -- 4698/6105 branches in 16 files
- 17.95% documented

### Changed

- [kc] kettle-jem/template: updated 398 project files:
  - code and tests (20)
  - configuration (12)
  - dependencies (147)
  - documentation (9)
  - other (123)
  - workflows (87)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.5 -> >= 1.0.6)
  - kettle-jem (>= 7.1.8 -> >= 7.1.10)
  - turbo_tests2 (>= 3.2.6 -> >= 3.2.7)

- Raise first-party dependency minimums to their latest released versions.

### Fixed

- Preserve inherited version namespaces by declaring their superclass before loading version.rb.

- Template-manage default local test bundles independently from appraisal and framework CI matrices.

## [7.1.10] - 2026-08-29

- TAG: [v7.1.10][7.1.10t]
- COVERAGE: 93.56% -- 10937/11690 lines in 16 files
- BRANCH COVERAGE: 76.95% -- 4658/6053 branches in 16 files
- 17.92% documented

### Changed

- Record template-run changelog updates before the bootstrap commit so generated changes and their maintenance summary are committed together.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.3 -> >= 1.0.5)
  - kettle-dev (>= 3.0.13 -> >= 3.0.16)
  - kettle-drift (>= 1.0.12 -> >= 1.0.13)
  - kettle-family (>= 1.2.62 -> >= 1.2.63)
  - kettle-jem (>= 7.1.7 -> >= 7.1.8)
  - kettle-soup-cover (>= 3.0.9 -> >= 3.0.10)
  - kettle-test (>= 2.0.20 -> >= 2.0.21)
  - nomono (>= 1.1.4 -> >= 1.1.5)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - apache/skywalking-eyes/dependency v0.8.0 (61275cc80d0798a405cb070f7d3a8aaf7cf2c2c1) -> v0.9.0 (a196742f472feaffafea537ce5a2a4c3c53a8de4)
  - github/codeql-action/analyze v4.37.8 (db488ddef3bf6cb639b32c2e9a7c0a7ea8271d28) -> v4.37.9 (cdf488f595d80d6e07e03d4674febd5ab45fa938)
  - github/codeql-action/autobuild v4.37.8 (db488ddef3bf6cb639b32c2e9a7c0a7ea8271d28) -> v4.37.9 (cdf488f595d80d6e07e03d4674febd5ab45fa938)
  - github/codeql-action/init v4.37.8 (db488ddef3bf6cb639b32c2e9a7c0a7ea8271d28) -> v4.37.9 (cdf488f595d80d6e07e03d4674febd5ab45fa938)

- [kc] kettle-jem/template: updated 1194 project files:
  - code and tests (60)
  - configuration (36)
  - dependencies (441)
  - documentation (27)
  - other (369)
  - workflows (261)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.16 -> >= 3.0.17)
  - kettle-family (>= 1.2.63 -> >= 1.2.64)

- [kc] kettle-jem/prepare: updated 13 project files:
  - dependencies (13)

- [kc] kettle-jem/template: updated 3 project files:
  - code and tests (1)
  - dependencies (1)
  - other (1)

### Fixed

- Keep external superclass expressions out of generated standalone version files.

- Skip template changelog recording for partial destination projects that do not contain a changelog.

## [7.1.8] - 2026-08-26

- TAG: [v7.1.8][7.1.8t]
- COVERAGE: 93.68% -- 10873/11606 lines in 16 files
- BRANCH COVERAGE: 77.22% -- 4640/6009 branches in 16 files
- 17.93% documented

### Added

- Gemspec author metadata now expands existing authors with Git-derived copyright holders and consolidates configured author aliases, while applying the documented default machine-account filter.

### Changed

- Copyright filtering now excludes bot-marker identities and the packaged template seeds shared author aliases and machine-account defaults.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.61 -> >= 1.2.62)
  - kettle-jem (>= 7.1.6 -> >= 7.1.7)

## [7.1.7] - 2026-08-26

- TAG: [v7.1.7][7.1.7t]
- COVERAGE: 93.64% -- 10819/11554 lines in 16 files
- BRANCH COVERAGE: 77.24% -- 4629/5993 branches in 16 files
- 17.97% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-family (>= 1.2.60 -> >= 1.2.61)
  - kettle-jem (>= 7.1.5 -> >= 7.1.6)

## [7.1.6] - 2026-08-25

- TAG: [v7.1.6][7.1.6t]
- COVERAGE: 93.64% -- 10819/11554 lines in 16 files
- BRANCH COVERAGE: 77.24% -- 4629/5993 branches in 16 files
- 17.97% documented

### Changed

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-changelog (>= 1.0.2 -> >= 1.0.3)
  - kettle-dev (>= 3.0.10 -> >= 3.0.11)
  - kettle-family (>= 1.2.58 -> >= 1.2.59)
  - kettle-jem (>= 7.1.4 -> >= 7.1.5)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.11 -> >= 3.0.12)
  - kettle-family (>= 1.2.59 -> >= 1.2.60)

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.12 -> >= 3.0.13)

## [7.1.5] - 2026-08-24

- TAG: [v7.1.5][7.1.5t]
- COVERAGE: 93.60% -- 10814/11554 lines in 16 files
- BRANCH COVERAGE: 77.21% -- 4627/5993 branches in 16 files
- 17.97% documented

### Changed

- Template maintenance summaries now use keyed, cumulative [kc] entries with nested file-type counts, so repeated template runs update one changelog entry.

- [kc] kettle-jem/funding-platforms: Configure GitHub funding platforms independently, remove disabled destination-only FUNDING.yml entries, and keep README/FUNDING.md badges aligned with the configured policy.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (>= 3.0.8 -> >= 3.0.10)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - github/codeql-action/analyze v4.37.6 (5595ccaf912efad79be6eef63a5619ff05969be3) -> v4.37.8 (db488ddef3bf6cb639b32c2e9a7c0a7ea8271d28)
  - github/codeql-action/autobuild v4.37.6 (5595ccaf912efad79be6eef63a5619ff05969be3) -> v4.37.8 (db488ddef3bf6cb639b32c2e9a7c0a7ea8271d28)
  - github/codeql-action/init v4.37.6 (5595ccaf912efad79be6eef63a5619ff05969be3) -> v4.37.8 (db488ddef3bf6cb639b32c2e9a7c0a7ea8271d28)

- [kc] kettle-jem/prepare: updated 9 project files:
  - code and tests (1)
  - dependencies (8)

- [kc] kettle-jem/template: updated 4 project files:
  - code and tests (1)
  - dependencies (1)
  - documentation (1)
  - other (1)

- Document the disposable BUNDLE_LOCKFILE workaround in generated CONTRIBUTING.md release guidance.

- Make the repository-local kettle-jem-deps-floor executable bootstrap the consistent StructuredMerge development bundle before loading parser dependencies.

### Fixed

- Use Markdown-safe compound keys for automated kettle-jem template changelog entries so release reference validation does not treat their labels as undefined links.

- Use a dependency-specific switch when omitting kettle-changelog from release Bundler resolution.

- Avoid duplicate tree_sitter_language_pack declarations when templating with a local TSLP override.

## [7.1.4] - 2026-08-12

- TAG: [v7.1.4][7.1.4t]
- COVERAGE: 93.57% -- 10753/11492 lines in 16 files
- BRANCH COVERAGE: 77.10% -- 4599/5965 branches in 16 files
- 18.00% documented

### Changed

- Write-mode dependency-floor and workflow-pin maintenance tools now document their updates in CHANGELOG.md by default.

- [kc] kettle-jem-deps-floor: Update kettle-jem template dependency floors:
  - kettle-dev (~> 3.0, >= 3.0.0 -> ~> 3.0, >= 3.0.6)
  - kettle-family (~> 1.2, >= 1.2.44 -> ~> 1.2, >= 1.2.51)
  - kettle-jem (~> 7.1, >= 7.1.1 -> ~> 7.1, >= 7.1.3)
  - yard-lint (~> 1.10, >= 1.10.3 -> ~> 1.11, >= 1.11.0)

- [kc] kettle-jem-workflow-pins: Update pinned GitHub Actions in kettle-jem templates:
  - github/codeql-action/analyze v4.37.4 (f205ea1c3313d32999d8d6a48b4f6530d4437b38) -> v4.37.6 (5595ccaf912efad79be6eef63a5619ff05969be3)
  - github/codeql-action/autobuild v4.37.4 (f205ea1c3313d32999d8d6a48b4f6530d4437b38) -> v4.37.6 (5595ccaf912efad79be6eef63a5619ff05969be3)
  - github/codeql-action/init v4.37.4 (f205ea1c3313d32999d8d6a48b4f6530d4437b38) -> v4.37.6 (5595ccaf912efad79be6eef63a5619ff05969be3)

- Declare kettle-changelog as a runtime dependency for packaged maintenance commands.

- Main templating commands now record an aggregate Changed entry through kettle-changelog only when template files change, while transfer replay uses kettle-changelog's structural merger.

### Fixed

- Restore source-checkout loading for the repository-local dependency-floor and workflow-pin maintenance tools.

## [7.1.3] - 2026-08-11

- TAG: [v7.1.3][7.1.3t]
- COVERAGE: 93.99% -- 10757/11445 lines in 15 files
- BRANCH COVERAGE: 77.39% -- 4605/5950 branches in 15 files
- 18.01% documented

### Changed

- Generate README star-history embeds with the revived star-history.dera.page service.

- Generate the README Star History section only for GitHub repositories with at least 150 stars.

### Fixed

- Handle comment-only YAML documents while pruning disabled engine workflow jobs.

- Remove disabled engine workflow badge references from generated README files.

- Gemspec templating now discards untouched Bundler allowed-push-host placeholders while preserving destination-specific metadata.

- Prepare profile synchronization now materializes newly added modular Gemfiles before Bundler bootstrapping.

- Generate modular changelog Gemfiles with the released kettle-changelog 1.x dependency floor.

- Synchronize monorepo subgem profiles with a template-owned Rakefile so legacy generated task blocks are replaced instead of duplicated.

- Preserve local Gemfile indentation when removing destination package entries from multiline word arrays.

- Add the generated frozen-string-literal comment to Ruby 3.1 extracted stdlib Gemfiles.

- Retain the MRI runtime floor when normalizing multi-engine README compatibility text.

- Include html-merge in generated StructuredMerge local dependency wiring.

## [7.1.2] - 2026-08-10

- TAG: [v7.1.2][7.1.2t]
- COVERAGE: 93.86% -- 10679/11378 lines in 15 files
- BRANCH COVERAGE: 77.21% -- 4569/5918 branches in 15 files
- 18.04% documented

### Added

- Template generated projects now receive kettle-changelog as a development dependency; kettle-changelog itself is excluded to avoid a self-dependency.

- Local templating dependency wiring now resolves the standalone kettle-changelog development tool alongside the Kettle development stack.

### Changed

- Align generated compatibility workflows with the Ruby 4.0 runtime floor by excluding unsupported TruffleRuby targets

- Resolve kettle-changelog through a Ruby-compatible modular development Gemfile instead of every generated gemspec.

- Keep the standalone kettle-changelog tool in a Ruby-compatible modular Gemfile with explicit local-path wiring, rather than adding it to every generated gemspec.

- Allow kettle-jem to resolve kettle-dev 3.x while retaining compatibility with supported kettle-dev 2.x releases.

- Allow kettle-jem to update independently within the StructuredMerge 7.1 dependency series instead of requiring every sibling gem to share its patch version.

### Fixed

- Preserve enabled engine workflow jobs when pruning disabled jobs from generated YAML

- Generate README compatibility prose from the configured Ruby engine set

- Honor disabled README integrations after destination content is merged

- Temporarily pin generated RuboCop Packaging style Gemfiles to the nested-project config-root fix.

- Keep scoped kettle-jem template runs from applying unselected post-template mutations.

- Preserve destination-only gemspec metadata when the template does not define that key.

- Keep aggregate standard-library Gemfile references available when Ruby-floor pruning would otherwise remove their targets, and generate Appraisal Gemfiles during full kettle-jem installs.

## [7.1.1] - 2026-08-08

- TAG: [v7.1.1][7.1.1t]
- COVERAGE: 93.95% -- 10635/11320 lines in 15 files
- BRANCH COVERAGE: 77.25% -- 4549/5889 branches in 15 files
- 18.04% documented

### Added

- Template NDJSON summaries now distinguish checksum write bypasses, planned
  files left unchanged after rendering, and changed destination files.
- Source-template fingerprinting now uses an explicit renderer-semantics
  version, so unrelated Kettle-Jem code changes do not invalidate every
  destination checksum record.

- `kettle-jem-deps-floor` now keeps a 30-day persistent per-gem RubyGems
  version cache and honors `kettle-release` cache-bust markers, so recently
  released gems refresh while untouched dependency checks can survive transient
  RubyGems API failures.
- Generated spec harness files now document the RSpec helpers made available by
  `kettle-test`.
- Generated main Gemfiles now include `kettle-family`, except when templating
  the `kettle-family` gem itself.
- Monorepo subproject Gemfiles now use the repository package path when
  generating direct sibling local-path wiring, so truthy family workspace envs
  resolve siblings from the member root instead of the repository root.
- Added `.structuredmerge/kettle-jem.lock` for template application state and
  checksum-based template skipping, with `--checksums` modes and
  `--ignore-checksums` as an alias for `--checksums=off`.
- Documented checksum skip modes and the per-destination `input_fingerprint`
  used by template-based skipping.
- `kettle-jem` now uses the shared `kettle-ndjson` event toolkit for NDJSON
  progress stream filtering, emission, recording, and phase timing.
- Added `KJ_GH_ORG` as a GitHub-specific repository-owner override for
  scaffolded GitHub URLs, while keeping generic `FORGE_ORG` at highest
  precedence so personal `KJ_GH_USER` maintainer settings do not seed org-owned
  repos.
- Changelog replay now records a cursor in the managed `kettle-jem` config
  state so first-time templated projects receive only an initial templating
  changelog entry, while previously templated projects replay only missed
  template-impacting entries.
- Curated Bundler binstub generation now includes `kettle-gha-pins` when it is
  present in the destination bundle.
- Generated gemspec templates now include `anonymous_loader` as a development
  dependency, and version spec normalization uses it to execute generated
  `version.rb` files for coverage without redefining package constants.
- Added a transfer changelog query API so family tooling can report how many
  template-impacting changelog replay entries a project has not yet applied.
- Generated documentation tooling now includes `yard-lint` and a
  `.yard-lint.yml` config for kettle-dev's documentation lint task.
- RubyForum tags are now configurable through family/project kettle-jem config
  and ENV, so templated gemspecs set `mailing_list_uri` and support docs point
  to tagged RubyForum pages instead of GitHub Discussions.

- kettle-jem-template-20260727-001 - Spec harness documentation now lists the
  RSpec helpers provided by `kettle-test`.

- Transfer changelog replay now supports destination applicability filters and filter-aware status reporting.

### Changed

- Runtime dependency metadata now requires `kettle-ndjson` 0.1.3 or newer and
  `kettle-rb` 0.1.7 or newer.
- Gemspec package manifest merging now normalizes legacy destination `Dir[...]`
  globs into the generated package-helper shape, preventing duplicated
  `spec.files` assignments after templating.
- Runtime dependency metadata now requires `kettle-gha-pins` 0.3.3 or newer.
- Generated main Gemfiles now require `kettle-family` 1.2.1 or newer, so
  gem-root family commands use the reset helper that runs outside broken
  member bundles.
- Generated main Gemfiles now require `nomono` 1.1.1 or newer.
- Generated Ruby workflow templates now use `appraisal-rb/setup-ruby-flash` for
  Ruby setup, including the workflow summary improvements for resolved Ruby
  versions and head-build revisions.
- Generated Ruby workflow templates now pin the setup-ruby-flash revision that
  supports appraisal-only setup without installing the main Gemfile bundle.
- kettle-jem-template-20260728-001 - Generated Ruby workflows now use clearer
  setup-ruby-flash planning and can prepare appraisal-only jobs without
  installing the main Gemfile bundle.

- The `kettle-jem` executable startup header is now shown only when
  `--verbose` is passed, while `version`, `-v`, and `--version` still print
  just the executable version and exit.
- Transfer changelog replay now reads sectioned Markdown structurally and
  applies transferred entries to the matching destination changelog section.
- Transfer changelog entries now use concise destination-project wording,
  focusing on what maintainers see after templating.
- `kettle-jem-deps-floor --write` now commits its managed dependency floor
  updates by default, with `--no-commit` available for callers that need the
  previous uncommitted write behavior.
- `kettle-jem-deps-floor` now labels text reports with dry-run/write mode and
  prints the exact `--write` hint when stale floors are found in dry-run mode.
- `kettle-jem-deps-floor --write` now stages dependency floor updates correctly
  when `kettle-jem` is nested below a monorepo Git worktree root.
- `kettle-jem-workflow-pins` now labels text reports with dry-run/write mode
  and prints the exact `--write` hint when stale workflow pins are found in
  dry-run mode.
- `kettle-jem-workflow-pins --write` now commits managed workflow pin updates
  by default, with `--no-commit` available for uncommitted writes.
- `kettle-jem-workflow-pins` now detects and updates stale version comments
  when a pinned GitHub Action SHA is already current.
- Generated Kettle local Gemfiles now resolve `KETTLE_DEV_DEV=true` to the
  `kettle-dev` workspace family root instead of sibling directories directly
  under `~/src/my`.
- Runtime dependency metadata now requires `kettle-gha-pins` 0.3.1 or newer.
- `bin/kettle-jem-workflow-pins` now calls the shared `kettle-gha-pins` API
  directly for cache, GitHub ref resolution, and upgrade planning instead of
  shelling out to `kettle-gha-sha-pins`.
- Templating now reuses static, shareable regexes and small lookup lists in the
  recipe dispatch and template-policy paths instead of reallocating them during
  each recipe execution.
- Opt-in recipe-planning Ractor mode now batches worker-safe recipes across a
  bounded chunked worker pool instead of spawning one Ractor per recipe, and it
  keeps parser/merge paths with known unshareable dependency state on the main
  Ractor.
- Templating can now opt into thread-backed recipe planning and file work with
  `KETTLE_JEM_THREAD_WORKERS` and `KETTLE_JEM_THREAD_FILE_WORKERS`, providing a
  benchmarkable alternative to main-thread and Ractor execution.
- Templating now supports benchmark-oriented skip controls for external
  post-template work: `--skip-drift-check`, `--skip-rubocop-gradual`, and
  `--skip-binstubs`, with matching `KETTLE_JEM_SKIP_*` environment variables.
- Templating reports now persist phase duration metadata, install command steps
  record elapsed duration, and benchmark summaries show recipe-phase time apart
  from external command time.
- The benchmark harness now supports `KETTLE_JEM_BENCHMARK_MODE=raw-template`
  to compare scoped raw `TemplateTask` runs separately from the default
  install-orchestrated one-shot template flow.
- The benchmark harness now defaults worker counts to `1,min(4,n/2),min(8,n/2),n`
  instead of only `min(2,n)`, giving higher-core machines a useful default
  scaling matrix while keeping low-core hosts bounded.
- Benchmark summaries now show each variant's median percentage delta against
  `baseline-main` immediately after the variant name.
- README recipe reports now include sub-step timing metadata, and benchmark
  results summarize the baseline README timing breakdown.

- Generated gemspec templates now require `kettle-dev` >= 2.5.10 and declare
  `kettle-dev` literally so dependency floor automation can keep it current.
- Generated `.rspec` files now exclude `spec/tmp/**/*_spec.rb` so temporary
  fixture projects do not get discovered during member-level spec runs.
- kettle-jem now requires `kettle-rb` >= 0.1.4.
- Refreshed generated GitHub Actions workflow pins for `ruby/setup-ruby` and
  CodeQL actions.
- Gemfile and Appraisals template merge adapter failures now fail closed instead
  of silently accepting template content.
- Generated pull request engine workflows now keep JRuby and TruffleRuby
  coverage available via branch opt-in prefixes: `jruby/*` runs JRuby
  workflows, `truffleruby/*` runs TruffleRuby workflows, and `engines/*` runs
  all engine workflows. Other pull request branches continue to run MRI checks
  without the alternate engine jobs.
- Generated CONTRIBUTING docs now explain the `jruby/*`, `truffleruby/*`, and
  `engines/*` branch prefixes that opt pull requests into alternate Ruby engine
  workflows.
- Generated workflow templates now evaluate skip-CI commit messages only for
  push events, and mixed head/dependency-head templates gate JRuby and
  TruffleRuby jobs before runner provisioning on pull requests.
- Generated standalone JRuby and TruffleRuby workflow templates now group their
  push skip checks before their pull request branch guards so ordinary pull
  request branches do not run alternate engine jobs.
- Template apply now restores executable bits on generated Git hook scripts.
- `require "kettle/jem"` now defers parser-backed template runtime dependencies
  until template execution so Rake task installation does not load
  `tree_sitter_language_pack` before RuboCop loads `parser`.
- `require "kettle/jem"` no longer directly loads `version_gem` by default;
  require `kettle/jem/version_gem` for the optional `VersionGem::Basic`
  extension.
- Ruby, engine, Rails, RuboCop, and RuboCop LTS compatibility choices now come
  from `Kettle::Rb::CompatMatrix` in `kettle-rb`.
- Generated `mise.toml` files no longer export `RUBOCOP_LTS_LOCAL=false`;
  local RuboCop-LTS mode is now controlled by setting the variable only when a
  local checkout should be used.
- Generated style Gemfiles now require `rubocop-lts-rspec` >= 1.0.4.
- kettle-jem now declares and loads the direct `rbs` runtime dependency used
  by its RBS signature cleanup logic.
- Version-gem bootstrapping now preserves projects that load `version_gem`
  through a dedicated `lib/<entrypoint>/version_gem.rb` file instead of forcing
  it back into the default entrypoint.
- Version-gem bootstrapping now updates existing generated version specs to
  require a dedicated `lib/<entrypoint>/version_gem.rb` entrypoint when present.
- Gem templates and generated root Gemfiles now require `kettle-dev` >= 2.3.5.
- Gem templates and generated root Gemfiles now require `kettle-test` >= 2.0.11.
- Gem templates and generated root Gemfiles now require `turbo_tests2` >= 3.1.14.
- Generated gemspecs and optional Gemfiles now require `stone_checksums` >= 1.0.6.
- Shim gemspec templates now include `LICENSE.md`, matching the generated
  license template filename, instead of the nonexistent `LICENSE.txt`.
- Monorepo subgem package templating now includes the main `Gemfile` so existing
  generated gems receive the `nomono` bootstrap required by local modular
  Gemfiles during templating-mode CI.
- Templating now applies transferable kettle-jem changelog entries to destination
  `CHANGELOG.md` files using stable `kettle-jem-template-YYYYMMDD-NNN` IDs.
- Generated gemspecs now support explicit extra package-file globs via
  `gemspec.package_files.include` in `.structuredmerge/kettle-jem.yml`.
- Version-gem templates now generate one package-level RBS file at
  `sig/<entrypoint>.rbs` and migrate legacy nested
  `sig/<entrypoint>/version.rbs` files into it.
- Generated gemspec package manifests now omit repository-only governance docs,
  signing certs, recursive signature directories, split license files, and
  `spec.extra_rdoc_files` by default.
- Generated templates now require the released floors for `kettle-dev` 2.3.0,
  `kettle-drift` 1.0.5, `kettle-test` 2.0.9, `nomono` 1.0.8, and
  `token-resolver` 2.0.4.
- Generated gemspecs now require `appraisal2` >= 3.1.4.
- Generated style Gemfiles now require `appraisal2-rubocop` >= 1.0.0.

- Generated optional Gemfiles no longer duplicate the gemspec's direct
  `stone_checksums` development dependency.

- Quiet templating orchestration now passes quiet flags and debug-suppressing
  environment to Bundler commands.
- Generated Appraisal guidance now defaults to `bin/rake appraisal:generate`,
  reserving `appraisal:update` for intentional lock refreshes.
- Gemspec templating now raises preserved `rspec-stubbed_env` dependencies to
  `>= 1.0.6`.
- Generated documentation Gemfiles now require `yard-fence` >= 0.9.6,
  `yard-timekeeper` >= 0.2.3, and `yard-yaml` >= 0.2.3.
- kettle-jem now requires `kettle-rb` >= 0.1.2.

- kettle-jem-template-20260716-002 - Gemspecs now ship fewer repository-only
  files, reducing package noise for downstream packagers.

- kettle-jem-template-20260720-002 - Development Gemfiles now use the released
  `tree_sitter_language_pack` gem 1.13.3 or newer by default.
- kettle-jem-template-20260720-003 - StructuredMerge Git diff driver config now
  uses the installed `smorg-rb` driver command.
- kettle-jem-template-20260720-005 - README Support & Community links now
  include RubyForum.

- kettle-jem-template-20260725-001 - Release pull request branches beginning
  with `feature/release` now run JRuby and TruffleRuby workflows.
- kettle-jem-template-20260725-002 - Version specs now use `anonymous_loader` to
  cover `version.rb` without redefining constants, or are removed when version
  specs are not managed for the project.

- Recognize legacy git ls-files spec.files pipelines when merging gemspec templates.

- Replace legacy byebug-named Gemfile dependencies with debug during templating.

- Generated README gem dashboard links now use ClickGems instead of BestGems.

- Clarify that transferable changelog entries are destination release notes, not internal template metadata.

- kettle-jem-template-20260801-001 - Generated README gem dashboard links now
  use ClickGems instead of BestGems.

- Bootstrap direct-versus-modular dependency conflicts into a reviewable dependency_conflicts.resolve list, including keep_both for compatible overlapping ranges.

- Scope direct-versus-modular conflict discovery to active top-level fragments and x_std_libs; framework appraisal matrix files remain under appraisal resolution.

- Record explicit modular dependency removals and compatible keep_both decisions so repeated templating remains deterministic.

### Fixed

- Templating now removes the obsolete `tree_sitter_language_pack` entry from
  managed StructuredMerge local-gem lists, keeping `STRUCTUREDMERGE_DEV` from
  resolving it under the sibling gems directory.
- Unset optional author ORCIDs now resolve to an empty citation value rather
  than leaking their template token and aborting templating.
- Gemspec package manifest merging now recognizes the historical generated
  `Dir[...] + [...]` shape structurally, retains legitimate destination globs,
  and removes only obsolete generated `certs` and `sig` package helpers.

- Prepare every modular Gemfile referenced by the generated Gemfile before Bundler bootstraps templating dependencies.

- Preserve an existing main Gemfile source while applying templates.

- Use bundle install when a legacy lockfile lacks the required templating bootstrap gems.

- Respect per-file Ruby merge settings when applying templates.

- Canonicalize legacy release headings before replaying transfer changelog entries.

- Generated CI workflows now retry compatibility dependency installation while newly published runtime floors propagate through gem sources.

- Template merges now normalize managed RSpec block bindings structurally, preventing invalid mixed parameter names.

- Template runtime and config synchronization now normalize invalid underscore hostnames in generated documentation and gemspec metadata.

- Generated organization README logos now use GitHub's stable avatar endpoint when no Galtzo-hosted asset is guaranteed.

- Preserve flat Ruby entrypoints and avoid duplicating equivalent version requires during template bootstrap.

- Honor explicit VersionGem disablement and default supported Ruby gems to VersionGem during templating.

- Prune stale template lock records after managed files are removed.

- Avoid recursive project fact discovery while evaluating transfer changelog filters during templating.

- Templating now removes duplicated legacy configuration comments and repeated generated SimpleCov usage guidance from destinations.

- Generated RubyGems download badges now use Shields.io total downloads instead of the discontinued download-rank endpoint.

- Generated documentation Gemfiles now correctly document that `yard-lint`
  1.10 requires Ruby 3.3 or newer; projects testing older Rubies must keep
  documentation tooling out of those targeted appraisals.

- Main Gemfile templating now removes stale direct `tree_sitter_language_pack`
  declarations when the current templates own that dependency through the
  modular templating Gemfile, preventing duplicate Bundler requirements during
  re-templating.
- Kettle config templating now resolves known template tokens retained in
  destination YAML values before the unresolved-token guard runs, while still
  failing unknown token leaks.
- Git preflight now honors `KETTLE_JEM_GIT_LOCK` /
  `KETTLE_JEM_GIT_COMMIT_LOCK`, preventing `.git/index.lock` races when
  family-level monorepo templating runs many members concurrently.
- Old-Ruby version spec normalization now removes the managed VersionGem shared
  example when the destination cannot depend on VersionGem.
- Generated gemspec package file enumeration now honors the destination Ruby
  floor, so old-Ruby and JRuby workflows can parse gemspecs during Bundler
  install while modern gems keep modern helper code.
- kettle-jem-template-20260729-002 - VersionGem bootstrap now preserves
  and templates dedicated `version_gem.rb` entrypoints even when the gemspec
  dependency is intentionally omitted, and generated anonymous-loader specs
  cover both `version.rb` and `version_gem.rb`.
- `kettle-jem prepare` now skips release lockfile reset while local path
  development env is active, so self-templating unreleased template stacks does
  not fail release validation before templating can run.
- `kettle-jem prepare` now keeps templating enabled for bootstrap bundle
  commands while local path development env is active.
- `kettle-jem install` setup commands now also preserve templating when local
  path development env is active.
- `kettle-jem install` now skips release-style bundle lock normalization while
  local path development env is active, so unreleased monorepo siblings are not
  resolved as registry gems during self-templating.
- Generated local templating gemfiles now activate the lockfile's `nomono`
  version before requiring `nomono/bundler`, avoiding early activation conflicts
  when a newer `nomono` is installed locally.
- Generated local templating gemfiles now keep the `kettle-dev` local override
  available even when it is already declared transitively by local `kettle-jem`.
- Generated dep-heads workflows now run TruffleRuby jobs with current RubyGems
  and Bundler, avoiding setup failures before the test suite starts.
- `kettle-jem-workflow-pins --write` now refreshes GitHub Actions release
  metadata instead of trusting a fresh persistent cache entry, so newly
  published action releases are detected immediately.
- `kettle-jem-workflow-pins` no longer downgrades an existing version comment
  such as `# v2.0` to an equivalent but less specific evergreen tag like
  `# v2`.
- kettle-jem-template-20260728-002 - Generated RuboCop configs now ignore the
  same `gemfiles/vendor/bundle` tree as `.gitignore`, so vendored dependency
  installs are not reported as project lint debt.
- Existing generated `spec/spec_helper.rb` files now receive the
  `kettle-test` helper documentation comment when structural merge preserves
  their existing `require "kettle/test/rspec"` line.
- Version spec normalization now removes managed version specs when
  `version_gem` is disabled or incompatible with the project's runtime Ruby
  floor.
- Templating plan reports now include per-recipe duration metadata, template
  planning deduplicates destination and template-source file reads, and runtime
  loading is reduced to explicit main-Ractor extension points. A disabled
  classified planning strategy now identifies worker-safe recipes, can opt into
  experimental Ractor workers with `KETTLE_JEM_RACTOR_WORKERS`, records
  execution counters, and preserves sequential report parity in preparation for
  Ractor-based recipe planning.
- Added a `benchmarks/` harness that templates a reset Bundler gem skeleton and
  compares classified planning and phase-gated file work with and without
  opt-in Ractor workers. The harness now defaults `KJ_MIN_RUBY` to `1.8.7` so
  benchmark runs exercise legacy workflow and gemfile generation through the
  supported one-shot `template --accept-config` flow, prints progress while
  long benchmark matrices run, records planning and file-worker execution
  counters for both Ractors and threads, and records the latest benchmark
  outcome in a committed results README.
- Apply now routes recipe report mutations through explicit write intents and
  phase-gated per-file work units, preparing the file-processing path for
  opt-in `KETTLE_JEM_RACTOR_FILE_WORKERS` execution without changing phase gates
  or final filesystem outcomes.
- The former monolithic thin-slice spec has been split into behavior-named
  integration, system, and end-to-end specs so the project test harness can
  parallelize templating coverage more effectively.
- Generated README Support & Community rows now include a RubyForum help badge.
- Generated READMEs can now render template-managed corporate sponsor logos
  from `readme.corporate_sponsors` config or family-provided sponsorship data.
- `kettle-jem` now supports `--events` for newline-delimited JSON progress
  events, including named event type filters via comma-separated
  `--events=TYPE,...` values, phase events, per-recipe template progress,
  post-apply and command-step events, diagnostics, and summary events for family
  orchestration consumers.
- Generated CI workflow templates now cache `.rspec_status` with explicit
  per-workflow keys so `kettle-test` / `turbo_tests2` can reuse timing data
  across MRI, JRuby, TruffleRuby, coverage, heads, dep-heads, and framework
  matrix runs.
- Generated JRuby and TruffleRuby workflow templates now run when pull request
  head branches start with `feature/release`, so `kettle-release` CI monitoring
  does not treat intentionally skipped engine workflows as release failures.
- Generated dep-heads workflows now document why every engine job runs directly
  from `gemfiles/dep_heads.gemfile`, making that generated Appraisal file
  required checked-in output for the workflow.
- JRuby 9.2 workflow templates now use the legacy-engine bundle install path
  instead of `ruby/setup-ruby` bundler caching so old Bundler does not fail
  setup against gem servers without the full legacy index.
- Gemspec templating now structurally merges destination `spec.files`
  collection entries with template package entries so project-specific
  packaged files are not lost when the template rewrites the generated gemspec
  structure.
- Main Gemfile templating now removes repeated direct sibling execution blocks
  left behind by older `nomono` bootstrap output when applying the simplified
  `require "nomono/bundler"` loader.
- Gemspec templating now restores additional legacy Prism policy behavior for
  destination-only metadata fields, Bundler `git ls-files` package declarations,
  and empty development-dependency section cleanup after runtime dependency
  promotion.
- Added the repo-local `bin/kettle-jem-workflow-pins` maintenance script to
  update the GitHub Actions SHA pin index used by generated workflow templates
  via `kettle-gha-sha-pins`.
- Generated local Gemfile templates now use a simple `require "nomono/bundler"`
  loader, with a provider-relative loader for `nomono` itself, instead of
  emitting runtime lockfile parsing or explicit gem activation ceremony.
- Generated root Gemfiles now declare `nomono` with a plain dependency line
  requiring `nomono` 1.1.0 or newer, and retemplating removes the older
  `nomono_requirements` helper block.
- Added the repo-local `bin/kettle-jem-deps-floor` maintenance script to scan
  dependency-bearing kettle-jem templates and update their dependency floors.
- `kettle-jem install` now generates a curated `bin/appraisal` binstub for the
  `appraisal2` executable.
- Added a default-off `readme.badges.fossa` template option for managed FOSSA
  README badges.
- Added explicit `ruby.test_minimum` template configuration, defaulting to
  Ruby 2.4, for generated CI workflow and Appraisal floors.
- Added top-level `integrations` configuration for disabling coverage
  integrations (`codecov`, `coveralls`, `qlty`) and the SkyWalking Eyes license
  check integration across README badges, upload/check workflow steps, packaged
  config/workflow templates, and cleanup of existing config files or workflows.
- kettle-jem's own `mise` environment now enables templating dependencies so
  templating-only floors are validated in the normal gem bundle.
- Restored `kettle-jem prepare` as a pre-flight dependency bootstrap mode for
  applying the minimal templating Gemfile payload before full templating.
- Gem templates and generated root Gemfiles now require `kettle-dev` >= 2.2.24.
- Version-gem bootstrapping now removes stale top-level RBS `VERSION`
  declarations and generated style workflows load the RBS environment so
  duplicate declarations fail in CI.
- Version-gem bootstrapping now removes literal `bundle gem` scaffold RBS
  `VERSION` declarations before writing the managed `version.rbs` signature.
- Added a destructive `shim` template profile for compatibility wrapper gems.
  Shim templating accepts the replacement gem via `--shimmed-gem` or
  `KETTLE_JEM_SHIMMED_GEM`, generates only the shim runtime/docs/specs/CI, and
  deletes obsolete implementation code, behavior specs, workflows, and gemfiles.

- kettle-jem-template-20260726-001 - Projects now include an optional
  `yard:lint` task and YARD lint configuration for documentation quality checks.

- Generated coverage workflows now treat Coveralls, QLTY, and Codecov uploads
  as optional so third-party coverage outages do not fail CI while the internal
  coverage threshold check remains authoritative.
- Generated version files now document their version namespace and constants,
  reducing warning-only `yard-lint` output in templated gems.
- Existing managed checksum state is now migrated out of the user-managed
  kettle-jem config and into `.structuredmerge/kettle-jem.lock` automatically.
- Legacy root `.kettle-jem.lock` files are now moved to
  `.structuredmerge/kettle-jem.lock` automatically.
- Changelog transfer replay now reads migrated `.structuredmerge/kettle-jem.lock`
  state, so projects do not fall back to first-template changelog behavior after
  checksum-state migration.
- Template checksum fingerprints now hash template token values without writing
  those values into `.structuredmerge/kettle-jem.lock`.
- Generated `.yard-lint.yml` files now use yard-lint's current schema for
  severity gating and tag ordering, so documentation lint can boot before docs
  are regenerated.
- The packaged transfer changelog is now actually grouped by changelog section,
  while replay still treats entries as a key-sorted stack for cursor tracking.
- Changelog replay now corrects stale transfer entries already present in
  released changelog sections by stable transfer ID, preserving release metadata
  and project-authored entries.
- Monorepo templating now serializes local Git driver configuration with the
  shared family Git operation lock and retries transient Git lock conflicts,
  preventing parallel `git config --local` workers from racing on `.git/config`.
- Changelog replay now cross-checks stored replay cursors against the
  destination changelog contents, so legacy templated projects whose cursor was
  stamped before transfer entries landed receive the missing transfer entries
  on the next template run.

- Raised the `kettle-ndjson` runtime dependency floor to v0.1.1 so template
  tooling can install it on the Ruby 2.4+ Kettle support floor.

- The `kettle-jem` executable now uses normal `require` loading and suppresses
  its startup header for `--json` / `--events` machine-readable output.
- Generated MRI 2.4 through 2.7 workflows now bypass `ruby/setup-ruby`
  Bundler caching and run an explicit bundle install, avoiding `bundle lock`
  failures against gem.coop's missing legacy specs index.
- Generated legacy-engine workflows now configure Bundler to mirror gem.coop to
  RubyGems.org during explicit CI installs, avoiding old Bundler full-index
  requests that gem.coop does not support.
- Main Gemfile templating now removes duplicate `eval_gemfile` declarations
  for the same modular dependency file, avoiding duplicate Bundler dependency
  warnings after repeated templating.
- Generated templating workflows now update the root `nomono` bootstrap
  dependency before enabling `K_JEM_TEMPLATING`, so cold CI runners can install
  `nomono` before local templating gemfiles require its Bundler DSL.
- Local Gemfile templating now removes obsolete nomono activation ceremony from
  existing destination files while retaining the simple
  `require "nomono/bundler"` loader.
- Bootstrap commit execution now honors `KETTLE_JEM_GIT_COMMIT_LOCK` by locking
  around the dirty recheck, `git add`, and `git commit` sequence for monorepo
  family templating.
- Generated license summaries now link split license detail files to the
  repository `blob/main` copy instead of packaging-relative files that are
  intentionally excluded from gem manifests.
- Generated root Gemfiles no longer duplicate the
  `tree_sitter_language_pack` declaration that belongs to the templating
  modular Gemfile.
- Generated README source badges now use GitHub's canonical capitalization.
- Generated nomono local Gemfiles now use the normal `require "nomono/bundler"`
  loader instead of a nomono-specific `require_relative` path.
- Install orchestration now bundles each distinct Bundler environment it will
  execute under, and probes RuboCop Gradual tasks with the same environment used
  for the eventual command.
- Bundler child commands now strip inherited command-line Git configuration, so
  parent `safe.bareRepository=explicit` settings do not break Bundler Git source
  caches during templating.
- Generated semantic diff Git driver configuration now consistently uses the
  installed `smorg-rb` executable and Git diff driver name for Ruby diffs.
- Generated multi-engine workflow files, including `heads.yml` and
  `dep-heads.yml`, now omit JRuby and TruffleRuby jobs when the project config
  declares an MRI-only `engines` list.
- `kettle-jem`'s generated development Gemfiles now depend on released
  `tree_sitter_language_pack` 1.13.2 or newer by default, while still
  allowing templating runs to switch to a local source with
  `VENDORED_GEMS=tree_sitter_language_pack` / `VENDOR_GEM_DIR`.
- Gemspec templating now deletes empty generated development-dependency comment
  sections through Prism-backed CRISPR structural edits, preventing blank-line
  churn before the closing `Gem::Specification` `end`.
- Fixed the `kettle-jem` package manifest so runtime template assets are
  included even when the gemspec is loaded from the monorepo root.
- Generated local templating Gemfiles can now route
  `tree_sitter_language_pack` through nomono's `VENDORED_GEMS` /
  `VENDOR_GEM_DIR` support instead of using a one-off inferred local path.

- Templating setup now respects explicit `STRUCTUREDMERGE_DEV=false` and
  `KETTLE_DEV_DEV=false` values when reading the kettle-family local install
  marker, preventing prepare-mode bundle updates from re-enabling stale local
  Gemfile wiring.
- Generated root Gemfiles no longer add a separate `gem "nomono"` bootstrap
  line when templating the `nomono` gem itself, avoiding duplicate dependency
  declarations against the package gemspec.
- `kettle-jem prepare` no longer explicitly asks Bundler to update parser gems
  before they exist in a member lockfile, allowing cold-start templating
  bootstraps to introduce vendored parser path dependencies during
  `bundle install`.
- Workflow template pin maintenance now compares and updates complete pinned
  action strings in source files, so `bin/kettle-jem-workflow-pins --check`
  fails when template files drift from `github_actions_step_pins` even if the
  action name is already covered by the pin index.
- kettle-jem's own gemspec now includes public signing certs in packaged files.
- Generated CI workflow synchronization now emits valid YAML for matrix and
  setup-ruby sections instead of misindenting multi-line template fragments.
- Open Collective badge/funding detection now respects disabled funding policy
  without falling back to the default organization.
- Version-gem RBS consolidation now migrates all legacy nested
  `sig/<entrypoint>/**/*.rbs` content into the package-level signature and
  removes the nested files, including when the package-level signature is
  managed by a template entry.
- Generated dep-heads workflows now run every engine job directly from the
  generated `gemfiles/dep_heads.gemfile`, avoiding `Appraisal.root.gemfile`
  bootstrap failures with RubyGems/Bundler and gem.coop before the dep-heads
  appraisal is selected.
- Packaged Rakefile templating now merges destination Rakefiles by default
  instead of replacing them wholesale, preserving project-specific rake tasks
  such as release or adapter test helpers.
- Version-gem namespace discovery no longer treats nested implementation
  namespaces in the public entrypoint, such as `Kettle::Dev::Tasks`, as the gem
  namespace when the existing version namespace is more specific.
- Gemfile and gemspec templating byte-offset rewrites now splice source with
  byte-aware slicing so non-ASCII content before an edited AST node does not
  corrupt generated Ruby.
- Generated legacy-engine CI workflows now install Bundler gems under
  `${RUNNER_TEMP}/bundle` instead of `vendor/bundle`, preventing Appraisal
  installs from creating nested `gemfiles/vendor` bundles.
- Generated RuboCop configs now exclude `**/vendor/**/*` so nested vendored
  dependency trees are not linted.

- Fixed `bin/kettle-jem-workflow-pins` so its default project root resolves to
  the kettle-jem gem root relative to the script instead of the caller's working
  directory.
- Generated GitHub Actions workflows now preserve existing push branch filters
  from destination workflows.
- GitHub Actions workflow templating now preserves existing destination SHA
  pins for the same action/version when accepted templates are stale, and emits
  a final warning telling maintainers to update the workflow template pins.
- SimpleCov templating now removes legacy kettle-soup-cover startup requires
  from `.simplecov` and upgrades modifier-form `spec_helper` coverage bootstraps
  to the full kettle-soup-cover `SimpleCov.start` block.
- Root Gemfile templating now keeps `nomono_requirements` before existing
  `gem "nomono", *nomono_requirements` calls when merging legacy local sibling
  wiring.
- Root Gemfile templating no longer adds generic direct-sibling path wiring for
  runtime dependencies already handled by project-specific local modular
  Gemfiles.
- Root Gemfile templating now evaluates the paired modular Gemfile for direct
  runtime dependencies handled by `*_local.gemfile` overrides, preserving
  released-vs-local switching after `accept_template` Gemfile rewrites.
- Root Gemfile templating now recognizes `eval_nomono_gems(gems: local_gems)`
  declarations in `*_local.gemfile` files before deciding whether a runtime
  dependency is already handled by paired modular local wiring.
- Local GitHub remotes now override generated gemspec `source_code_uri` tag URLs
  when deriving repository owner tokens, preventing stale homepage metadata from
  corrupting README logos and local sibling workspace env names.
- Bootstrap configs now seed runtime URI values, OpenCollective ENV overrides,
  and Gemfile template ownership so first-time full templating does not leave
  raw URI tokens or merge legacy Gemfile dependency sets into the generated
  bundle.
- Generated Gemfiles now activate the Bundler-locked `nomono` before loading
  `nomono/bundler`, avoiding global gem activation conflicts during
  templating.
- Generated Gemfiles now scope templating-only direct sibling local-path
  environment overrides to the direct dependency block so later modular
  Gemfiles do not accidentally enter local sibling mode.
- Generated style Gemfiles now skip released RuboCop-LTS gems that were already
  declared by earlier Gemfile evaluation, avoiding duplicate path/version
  declarations during templating.
- Generated documentation local Gemfiles now skip the current package and
  already declared gems before adding local family path overrides.
- Gem templates now require `appraisal2` >= 3.1.3.
- Generated style Gemfiles now require `appraisal2-rubocop` >= 0.2.2.
- Generated main Gemfiles now require `nomono` >= 1.0.6.
- Generated templating local Gemfiles now only use `TSLP_DEV` for local
  `tree_sitter_language_pack` path overrides and no longer derive that path
  from `STRUCTUREDMERGE_DEV`.
- Generated gemspecs now require `version_gem` >= 1.1.14.
- Generated gemspecs now require `gitmoji-regex` >= 2.0.4.
- Generated documentation Gemfiles now require `yaml-converter` >= 0.2.3.
- Generated documentation Gemfiles now require `yard-fence` >= 0.9.5.
- Generated documentation Gemfiles now require `yard-timekeeper` >= 0.2.2.
- Generated documentation Gemfiles now require `yard-yaml` >= 0.2.2.
- Gemfile, gemspec, Appraisal, and Rakefile template merging now derives Ruby
  call source ranges and static string values from Prism nodes so heredoc
  string arguments are preserved transparently.
- Gemspec dependency preservation now rewrites project-version constant
  interpolation in dependency requirements to `spec.version` so preserved
  dependencies remain loadable after anonymous-module version loading.
- Removed retired funding links and template tokens from generated kettle-jem
  funding and README templates.
- Retemplated generated project metadata, support documentation, CI workflows,
  binstubs, and development dependency floors with `kettle-jem` v7.0.0.
- Generated README and workflow templates now treat Ruby 4.0 as MRI current,
  add discrete JRuby 10.0 and TruffleRuby 33.0 workflows/badges, and include a
  TruffleRuby HEAD badge pointing at the shared heads workflow.
- Generated CI workflows now disable `ruby/setup-ruby` Bundler caching for
  TruffleRuby 25.0 and JRuby 9.3 and run a serial Bundler install to avoid
  legacy engine setup failures.
- `kettle-jem install` now runs `rubocop_gradual:autocorrect` after templating
  and before the bootstrap commit when the destination project provides
  `bin/rake`, so project-local Ruby syntax floors can normalize generated
  files.
- `RUBOCOP_LTS_LOCAL` templating now switches the local `rubocop-lts/rubocop-lts`
  checkout to the branch matching the selected `rubocop-rubyN_N` wrapper before
  running setup and RuboCop Gradual normalization.
- Generated RuboCop-LTS local style Gemfiles now exclude the current project
  package and already-declared gems before adding local family path overrides.
- Generated funding templates now default missing OpenCollective orgs to
  `galtzo-floss` and warn when that fallback differs from the GitHub org.
- Shim gemspec templates now include the kettle-dev release/test harness
  dependencies required by `kettle-changelog`, `kettle-test`, and release tasks.
- Shim gemspec templates now resolve the generated gem version token instead of
  leaving `{KJ|GEM_VERSION}` unresolved.
- Shim and monorepo-root template profiles now include generated `.gitignore`
  files so local `.env.local` configuration is ignored consistently.
- Shim Gemfile templates now include `nomono` and the generated templating
  Gemfiles so `K_JEM_TEMPLATING=true bundle exec kettle-jem install` works.
- Shim Gemfile templates no longer add a Git-sourced replacement gem fallback;
  the released replacement gem is already declared by the generated gemspec.
- Shim Gemfile templates now use `https://gem.coop`, matching the full template
  and allowing released replacement gems to resolve without Git sources.
- Generated README compatibility sections now use prose for the test-matrix
  credit and render all generated details blocks with Markdown enabled.
- Generated README compatibility sections now pair the test-matrix credit with
  the kettle-dev logo and use a kettle-dev-specific details summary.
- The generated README dev/test stack table now includes `kettle-jem` with its
  Appraisals and CI workflow template role.
- The generated README dev/test stack table now includes `kettle-dev` and keeps
  stack gems in A-Z order while preserving self-exclusion.
- Gem templates and generated root Gemfiles now require `kettle-dev` >= 2.2.22.
- Generated SimpleCov setup now keeps `.simplecov` configuration-only and
  starts coverage explicitly from `spec/spec_helper.rb` for SimpleCov v1.
- `.simplecov` templating now removes obsolete `SimpleCov.start` blocks with a
  Prism AST cleanup pass while preserving destination-local configuration.
- `.simplecov` templating now removes the obsolete kettle-soup-cover config
  require with the same Prism AST cleanup pass so SimpleCov finishes loading
  before formatter configuration is required.
- `.simplecov` templating now migrates old generated `keep_destination`
  overrides and converts preserved `track_files` calls to `cover` calls.
- Generated spec helper templating now normalizes stale SimpleCov bootstrap
  blocks by deduplicating SimpleCov requires and restoring the formatter config
  require before `SimpleCov.start`.
- Generated spec helpers now document that requiring SimpleCov loads the
  configuration-only `.simplecov` before coverage starts.
- Generated coverage Gemfiles no longer pin SimpleCov to the pre-release-only
  `kettle-dev/simplecov` `fix-final-parallel-worker-formatting` branch.
- Generated workspace path examples now use the renamed `my` local workspace
  instead of the old `kettle-rb` checkout path.
- Generated coverage Gemfiles now require `kettle-soup-cover` >= 3.0.0.
- Generated Rakefiles now use `# simplecov:disable` / `# simplecov:enable`
  blocks instead of deprecated legacy coverage markers.
- `kettle-jem install` now uses the latest `kettle-family install` marker to
  activate locally installed template-stack source roots during templating
  setup.
- Generated Gemfiles now guard preserved runtime `eval_nomono_gems` workspace
  overrides during `K_JEM_TEMPLATING=true`, keeping templating bundles isolated
  from target runtime sibling path dependencies.
- Generated main Gemfiles now add templating-aware `nomono` wiring for direct
  runtime dependencies that exist as sibling gems in the same local family
  workspace.
- Install lockfile normalization now keeps direct sibling runtime dependencies
  available through the generated family `*_DEV` environment while still
  disabling templating-only path overrides.
- Generated kettle-jem usage instructions now use the `kettle-jem` executable as
  the bootstrap entrypoint instead of starting from `bundle exec kettle-jem`.
- Generated templating Gemfiles now resolve the local tree-sitter language pack
  workspace fork from `structuredmerge/vendor`.
- Generated Appraisals now use modern keyword hash syntax for the
  `appraisal2-rubocop` plugin declaration.
- Refreshed the generated `codecov/codecov-action` workflow pin and made
  workflow-pin specs validate immutable pin shape instead of exact live SHAs.
- Refreshed generated workflow templates to pin `actions/checkout` to the
  `v7.0.0` release.
- Gem templates and generated templating Gemfiles now require `kettle-dev` >= 2.2.12.
- The packaged gemspec template now uses the same `kettle-dev` 2.2.12 floor as
  generated Gemfile tooling.
- Generated templating Gemfiles now require `kettle-drift` >= 1.0.4.
- Gem templates now require `kettle-test` >= 2.0.8.
- Generated coverage Gemfiles now require `kettle-soup-cover` >= 2.0.2.
- Generated style Gemfiles now require `rubocop-gradual` >= 0.4.0.
- Generated style Gemfiles now require `appraisal2-rubocop` >= 0.2.1.
- Generated main Gemfiles now require `nomono` >= 1.0.4.
- Generated gemspec templates now preserve the full existing gemspec author list
  instead of replacing it with the primary author token.
- Retemplating now removes legacy `.github/workflows/tests.yml` files as
  obsolete workflows.
- Runtime dependency `token-resolver` now requires 2.0.3 or newer.
- Gem templates now require `turbo_tests2` >= 3.1.6 for the default
  `kettle-test` runner dependency.
- The README template now links `kettle-readme-backers` to the generated
  `bin/` binstub instead of a non-existent `exe/` path.
- The README template's test matrix credit now highlights the Kettle dev/test
  stack with BestGems, GitHub, and daily download rank links, excluding the
  current gem from its own stack table.
- The README dev/test stack table now includes `kettle-soup-cover`.
- Documentation templates now require `yard-yaml` >= 0.2.1.
- Gemfile and gemspec source checks now prefer Prism-backed call records instead
  of regex/string fallback matching for dependency and project-name decisions.
- Appraisals template merging now delegates same-name DSL call reconciliation to
  `Prism::Merge` instead of custom source-line dependency comparison.
- Generated gemspec version-loader fallbacks now use `require_relative` for
  gems whose runtime Ruby floor is 2.2 or newer, reserving `$LOAD_PATH`
  mutation for gems that still target older Rubies.
- Generated gemspec version-loader guards now use `Gem.ruby_version`, avoiding
  RuboCop `Gemspec/RubyVersionGlobalsUsage` violations.
- Generated auto-assign workflows now pin `pozil/auto-assign-issue` to the
  immutable SHA for v4.
- Generated GitHub Actions workflow templates now pin `actions/checkout` to
  the peeled commit SHA for v6.0.3 and `qltysh/qlty-action/coverage` to the
  immutable SHA for v2.2.1.
- Generated GitHub Actions workflow templates now refresh pins for
  `coverallsapp/github-action` and `codecov/codecov-action`.
- Generated templating and unlocked dependency workflows no longer install the
  legacy tree-sitter action and rely on the packaged
  `tree_sitter_language_pack` runtime instead.
- Generated templating workflows and `kettle-jem prepare` now update `nomono`
  before install/selftest commands run, so stale locks do not activate old
  local-workspace wiring code.
- Generated GitHub Actions workflow templates now refresh pins for
  `github/codeql-action` sub-actions to v4.36.2.
- Generated workflow templates now pin `coverallsapp/github-action` and
  `codecov/codecov-action` to resolvable release SHAs instead of stripped
  SemVer strings.
- Generated README badge URLs now use the same URI-normalized form as
  `kettle-pre-release`, avoiding churn between encoded namespace separators
  and Unicode badge messages.
- Generated GitHub Actions workflow templates now refresh `ruby/setup-ruby` to
  the immutable SHA for v1.312.0 and `codecov/codecov-action` to the latest
  v7.0.0 release comment.
- Generated GitHub Actions workflow templates now refresh `ruby/setup-ruby`,
  `coverallsapp/github-action`, and `pozil/auto-assign-issue` pins.
- Generated coverage workflows now publish QLTY coverage with GitHub OIDC so
  repositories do not require `QLTY_COVERAGE_TOKEN` to be configured.
- Generated README and FUNDING OpenCollective links now use the configured
  OpenCollective slug instead of assuming it matches the GitHub organization.
- Generated coverage workflow uploads now share the same template token as
  custom workflow injection, avoiding duplicate coverage upload step templates.
- Generated coverage workflows no longer gain an extra blank line after the
  shared coverage upload step token is expanded at end of file.
- Generated Appraisal/RuboCop templates now use Appraisal2 3.1.1's `plugin`
  and `generator_only` DSLs to provide the full style toolchain from modern
  Appraisal root bundles without leaking style dependencies into old-Ruby
  appraisal bundles, while still evaluating the style toolchain for Bundler.
- Generated Appraisals no longer add a separate `cgi >= 0.5` declaration to
  the `head` appraisal because the extracted stdlib gemfiles already provide
  the Ruby-specific `cgi` dependency.
- Generated Appraisal root Gemfiles now load the style toolchain only on Ruby
  3.2+, matching the current RuboCop-LTS dependency floor.
- Generated Open Collective backers workflows now skip the README update step
  when `README_UPDATER_TOKEN` is not configured instead of failing the workflow.
- Generated style toolchains now use `appraisal2-rubocop` 0.2.0 as their floor.
- Generated style toolchains now include `rubocop-minitest` so projects with
  preserved Minitest RuboCop config can run `rubocop_gradual`.
- Template strategy documentation now clarifies that `raw_copy` is a bootstrap
  path that bypasses token resolution and StructuredMerge normalization.
- Generated EOL TruffleRuby 22.3, 23.0, and 23.1 workflows now mark their
  matrix entries experimental so native extension build failures do not fail
  the whole workflow.
- Documented `kettle-jem install` as the canonical full templating entrypoint
  and marked generated `kettle:jem:*` rake tasks as internal orchestration targets.
- Bare `kettle-jem template` now aliases to the full install path; use
  `kettle-jem template --only PATH` or `--include PATH` for scoped file updates.
- `kettle-jem` project fact discovery now uses `Kettle::Jem::GemSpecReader`
  and RubyGems specification objects instead of parsing gemspec source.
- `kettle-jem` namespace discovery now prefers existing source-tree version
  namespaces before stale gemspec metadata so non-standard acronym namespaces
  such as `OAuth2` and `OmniAuth` are preserved.
- README and CONTRIBUTING templates now document the effective
  `ruby.test_minimum` value used when the project was templated.
- README templates now list Ruby 2.3 as supported but untested, matching Ruby
  2.2 and older, instead of rendering a Ruby 2.3 CI workflow badge.
- README templates now include a closing note that identifies kettle-jem and
  StructuredMerge as the templating and merge-contract tooling.
- Generated gemspec summary and description assignments now use package
  metadata tokens instead of emoji-only placeholders.
- README logo templating now splits config-driven `top_logos` from
  `h2_synopsis_logos`, renders logos as aligned HTML images, and normalizes logo
  assets to 128px.
- README logo config now accepts optional per-logo widths with `type|width`
  entries, such as `org|12%` or `ruby|96px`.
- README Ruby language logos now link to Ruby Toolbox.
- Documented `rubygems.min_ruby` in the generated `.kettle-jem.yml` so projects
  can make the published runtime Ruby floor explicit.
- Documentation templates now require `yard-yaml` >= 0.2.0.
- Documentation templates now require `yard-fence` >= 0.9.4.
- Documentation templates now require `yard-timekeeper` >= 0.2.1.
- Gem templates and generated templating Gemfiles now require `kettle-dev` >= 2.1.1.
- Gem templates now require `kettle-test` >= 2.0.3.
- Gem templates now require `appraisal2` >= 3.1.1.
- Generated templating Gemfiles now require `kettle-drift` >= 1.0.1.
- Runtime dependency `token-resolver` now requires the released 2.x line.
- Development lockfile generation now uses Bundler 4.0.12.
- Rake task specs now run from a sandboxed temporary project root.
- Ruby, engine, Bundler, RubyGems, RuboCop, and Rails compatibility choices now
  come from an `RRRRB_MATRIX` source of truth so generated workflows and
  appraisals can select the newest stable compatible toolchain per Ruby.
- Generated JRuby 9.1 and 9.2 workflows now install RubyGems 3.3.27 and
  Bundler 2.3.27 instead of using the default JRuby toolchain versions.
- Generated TruffleRuby 23.1 workflows now bootstrap from the Ruby 3.2
  appraisal Gemfile so Ruby 3.2-specific dependency restrictions apply before
  Bundler cache installation, then run tests directly under that bundle instead
  of regenerating the active appraisal Gemfile.
- Generated Ruby 3.0 and Ruby 3.2 appraisal Gemfiles now include
  TruffleRuby-only `json` modules that pin to the default `json` gem shipped
  with EOL TruffleRuby releases instead of constraining MRI Ruby bundles.
- Generated main Gemfiles now install `nomono` >= 1.0.3 so local workspace
  override Gemfiles can load `nomono/bundler` from the released gem.
- Generated coverage workflows now pass `K_SOUP_COV_MIN_LINE` and
  `K_SOUP_COV_MIN_BRANCH` through to Code Coverage Summary thresholds instead
  of hardcoding `100 100`.
- Default semantic Git driver setup now writes repo-local `diff.smorg-*`
  command config as well as managed `.gitattributes`, so local `git diff`
  can actually invoke StructuredMerge drivers after templating.
- Runtime dependency `token-resolver` now requires 2.0.1 or newer.
- Generated gemspecs now require `version_gem` >= 1.1.12 while allowing the
  released 1.1 line.
- Gem templates now require `gitmoji-regex` >= 2.0.2.
- Gem templates now require `turbo_tests2` >= 3.1.1 for the default
  `kettle-test` runner.
- Generated style Gemfiles now use the latest released `rubocop-ruby*`
  wrapper patch constraints for the RuboCop-LTS family.
- Generated style Gemfiles now use the latest released `rubocop-lts` track
  constraints for every supported Ruby floor.
- Generated style Gemfiles now treat style dependency floors as latest-Ruby
  task dependencies, independent from the gemspec runtime Ruby floor.
- kettle-jem now requires `kettle-rb` >= 0.1.1.
- Generated coverage Gemfiles now require `kettle-soup-cover` >= 2.0.1.
- Generated documentation Gemfiles now require `yaml-converter` >= 0.2.1
  while allowing the released 0.2 line.

- Generated root Gemfiles no longer path-wire direct sibling dependencies from
  stale sibling directories whose gemspec defines a different gem name.
- Generated root Gemfiles now remove previously generated direct sibling wiring
  when the current sibling directory no longer defines the dependency gem.
- Generated RuboCop configs now activate the `rubocop-rspec` plugin for the
  packaged RSpec RuboCop overlay.
- Gemspec `spec.files` merging now supports the generated `Dir[...] + [...]`
  assignment shape on subsequent template runs instead of rejecting it as
  unsupported.
- Generated modular Gemfiles no longer redeclare runtime dependencies that are
  already supplied by the project gemspec.
- Existing generated gemspecs with splat-based `spec.files` assignments now
  retain configured root license files from the template instead of preserving
  the old splat-only assignment wholesale.
- Gemspec `spec.files` templating now fails hard for unsupported package-list
  shapes instead of silently preserving destination content.
- Generated gemspecs now package active root license files declared by the
  project license configuration.
- Gemspec templating no longer preserves frozen `spec.files` override blocks;
  `spec.files` is structurally merged so stale frozen package lists cannot
  replace the merged package payload.
- README template merging no longer duplicates preserved destination-only
  subsections when they are already inside another preserved destination
  section.
- Generated gemspecs now add an inline `Gemspec/RequiredRubyVersion` RuboCop
  disable when the published runtime Ruby floor is below 2.0.
- `kettle-jem install` no longer tries to switch the local RuboCop-LTS checkout
  while templating the RuboCop-LTS checkout itself.
- Generated style Gemfiles now require `rubocop-ruby3_2` >= 3.0.6 so
  Appraisal/RuboCop tasks do not select damaged packages missing
  packaged RuboCop-LTS configuration files.
- Gemspec `spec.files` merging now preserves `Dir[...]` glob expansion when
  merging destination glob entries into an array-based template assignment by
  generating concatenated `Dir[...] + [...]` package file expressions.
- Quiet templating orchestration no longer passes unsupported `--quiet`
  switches to Bundler subcommands such as `bundle binstubs` or `bundle lock`;
  only Bundler subcommands documented with `--quiet` receive that flag.
- Gemspec `spec.files` merging now inserts missing trailing commas when moving
  existing collection entries before appended template entries, preventing
  invalid Ruby when a destination's former last entry had no comma.
- Gemfile templating now preserves destination-only Ruby-bucket
  `eval_gemfile` entries, preventing configured recording Gemfiles from being
  dropped when the main Gemfile template is reapplied, and restores the main
  recording Gemfile eval when existing Appraisals show recording is configured.
- Generated templating Gemfiles no longer duplicate `appraisal2-rubocop`; the
  Appraisal generator formatter is provided by the style Gemfile loaded from
  `Appraisal.root.gemfile`.
- Generated local Gemfile overrides now load `nomono/bundler` without activating
  nomono's runtime dependencies during Bundler Gemfile evaluation, and bundled
  handoff no longer runs through the RubyGems `kettle-jem` wrapper.
- Gemspec template merging now preserves chained squiggly heredoc assignments
  such as `spec.description = <<~DESC.strip` instead of replacing only the
  opener line.
- Generated README post-processing now adds missing compatible JRuby 10.0 and
  TruffleRuby 33.0 compatibility badges when the matching workflow files exist.
- Shunted Gemfile generation no longer duplicates broad gemspec development
  dependencies that already have explicit modular Gemfile compatibility
  overrides, such as old-Ruby fork handling.
- `kettle-jem install` no longer fails a stale outer bootstrap commit step when
  the bundled handoff already committed the generated changes.
- Shim template discovery now recovers the package version from the git index
  or `HEAD` when a previous failed run already replaced the working-tree
  version file with replacement-gem aliases.
- Shim profile version files now alias the replacement gem version constants
  and compute the replacement version require path relative to the generated
  shim version file, fixing nested require paths such as `omniauth/jwt`
  shimming `omniauth/jwt2`.
- `kettle-jem install` now skips its bundled handoff when the destination bundle
  does not include `kettle-jem`, allowing shim-only gems to finish templating.
- Namespace discovery now detects nested module declarations in the public
  entrypoint before falling back to a stale generated version namespace, and the
  README namespace badge now uses the shield-safe namespace token.
- OpenCollective template tokens now use `.github/FUNDING.yml` as a valid org
  source, preventing empty `https://opencollective.com//...` README and
  FUNDING links when destination env variables are not loaded.
- Monorepo-root templating now uses the no-OpenCollective funding templates
  when no OpenCollective slug is configured, preventing empty generated
  OpenCollective badge URLs in root `FUNDING.md` files.
- The `kettle-jem` CLI now refuses to run from the `kettle-jem` project root
  against a different destination, so templating cannot silently use
  `kettle-jem`'s own environment instead of the target repo's environment.
- Fixed `bin/kettle-jem-workflow-pins` so its synthetic workflow is valid YAML
  and child command failures include stdout diagnostics.
- Fixed `bin/kettle-jem-workflow-pins` so sub-action updates reported under the
  parent action repository, such as `github/codeql-action`, update the full
  pinned action path instead of being silently counted as zero updates.
- Fixed `bin/kettle-jem-workflow-pins` to default to the same broad upgrade
  strategy used by family workflow pin maintenance, so minor action releases
  such as `ruby/setup-ruby` are not missed by template pin refreshes.
- README compatibility badge pruning now compares Ruby minor series so patch
  floors like `>= 1.8.7` and `>= 2.2.2` keep their matching minor badges.
- Gemspec template summary and description tokens now strip an already-present
  project emoji and escape double quotes before rendering inside Ruby strings.
- Templates now remove `version_gem` dependencies and entrypoint references for
  gems whose minimum Ruby is below 2.2 while keeping the standard
  `<Namespace>::Version::VERSION` constant shape.
- Curated Bundler binstub pruning now keeps any executable owned by the curated
  binstub gems, so newly added executables such as `kettle-bump` are retained
  without hardcoding every executable name.
- Gem templates now require `appraisal2` >= 3.1.2.
- Gemspec merging now lets explicit `KJ_AUTHOR_EMAIL` and `KJ_AUTHOR_NAME`
  environment overrides replace destination `spec.email` and `spec.authors`
  metadata instead of preserving stale project fields over resolved template
  tokens.
- Explicit `rubygems.min_ruby: "0"` template configuration now renders the
  zero runtime floor consistently while omitting `required_ruby_version` and
  runtime dependencies that cannot support Ruby 1.x.
- Generated Ruby 4/head extracted-stdlib Gemfiles now include `cgi` and
  `webrick` so legacy suites that require extracted standard libraries can run
  on modern Rubies.
- `kettle-jem install` now ensures curated Bundler binstubs are executable,
  including legacy `bin/rake` and rewritten `bin/yard` binstubs used by
  `kettle-changelog`.
- Generated `LICENSE.md` copyright notice lines now render as a Markdown list.
- Appraisals templating now treats `eval_gemfile "path"` and
  `eval_gemfile("path")` as the same dependency when merging same-named
  appraisal blocks.
- Generated freeze-marker guidance now consistently names `kettle-jem` as the
  templating tool instead of substituting the destination gem name.
- Templating now prunes legacy dashed Ruby workflow filenames such as
  `ruby-2-4.yml` when replacing them with dotted packaged workflow filenames.
- Gemspec freeze-block preservation now honors configured custom
  `defaults.freeze_token` values.
- RuboCop config templating now removes destination `AllCops.TargetRubyVersion`
  settings so Ruby target selection remains owned by the `rubocop-lts` family.
- Coverage workflow templating now preserves `K_SOUP_COV_MIN_LINE` and
  `K_SOUP_COV_MIN_BRANCH` from `mise.toml`, keeping the generated SimpleCov
  hard gate aligned with the project's configured thresholds.
- Framework CI workflow templating no longer emits duplicate matrix environment
  keys when generated matrix entries are visited through overlapping YAML nodes.
- Gemspec templating no longer preserves stale `kettle-soup-cover` development
  dependencies now that coverage dependencies are owned by the modular coverage
  Gemfile.
- Workflow action pin normalization now keeps `pozil/auto-assign-issue` on the
  pinned v4 ref.
- Workflow templating no longer rewrites coverage summary thresholds back to
  literal numbers after applying destination-specific coverage env values.
- Generated coverage workflows now keep Codecov upload failures non-gating, so
  generated coverage reports remain the authoritative CI gate.
- Generated style workflows now run `rbs validate` through the appraisal bundle
  instead of the project `bin/rbs` wrapper.
- Workflow templating now normalizes obsolete Appraisal-relative `kettle-test`
  commands to the canonical project-root `kettle-test` command.
- Local override Gemfile and gemspec templates no longer emit RuboCop-Gradual
  regressions from trailing commas or unnecessary encoding comments.
- README logo templating now preserves generated Synopsis H2 logo HTML during
  README heading normalization, migrates legacy combined `top_logos` config into
  `top_logos` plus `h2_synopsis_logos`, and removes unused old logo link
  definitions.
- Ruby template merges now preserve template-only require/bootstrap nodes and
  place them at their template anchor instead of deleting them after merge.
- Ruby template merges now preserve coverage bootstrap ordering when the
  package name and entrypoint require path differ, avoiding duplicate or
  pre-coverage library requires in generated spec helpers.
- Generated style Gemfiles now include released `rubocop-lts-rspec` in the
  non-local RuboCop-LTS bundle instead of requiring `rubocop-rspec` directly.
- Fixed generated documentation URLs for standalone gems so template-owned
  citation and documentation links do not retain monorepo `gems/` paths.
- Monorepo-root templating now applies without a root gemspec, detects root
  license files ahead of stale config values, installs the generated Rakefile
  task plumbing, and syncs root Gemfile tooling dependencies without duplicating
  local nomono declarations.
- Generated `gemfiles/modular/x_std_libs.gemfile` now selects the extracted
  stdlib dependency set from the active Ruby version, so dependency solvers
  running on Ruby 3.1 do not receive Ruby 4-only stdlib requirements.
- README merging now preserves a destination front `## Important`/warning
  section before Synopsis when that section encloses the badge cloud.
- Same-named destination gemspecs loaded from different project directories no
  longer bleed metadata into one another during templating.
- `kettle-jem install` now strips inherited Bundler activation variables before
  running destination setup commands, so generated `bin/setup` can run
  `bundle install` even when the destination lockfile references gems that are
  not installed yet.
- Generated `bin/yard` now routes through `bin/rake yard` so documentation
  plugins installed by the templated rake task, such as yard-timekeeper, run
  consistently.
- GemSpec template merging now keeps the greater version requirement between
  template-managed dependencies and destination dependencies, allowing newer
  destination constraints to remain while still upgrading stale template-owned
  floors.
- Generated evergreen JRuby workflows now mark the current JRuby and
  `dep-heads` JRuby jobs experimental, so JRuby 10/arjdbc incompatibilities
  remain visible without blocking release CI.
- Same-named Appraisal blocks now merge destination-only `gem` and
  `eval_gemfile` entries into the templated block, so framework/appraisal tools
  can enrich standard `ruby-X-Y` appraisals without losing template updates.
- Standard test Appraisal blocks now include configured
  `appraisal_matrix.appraisal_gemfiles`, allowing kettle-jem-appraisals to
  model required framework dependencies without duplicating the simple
  framework matrix.
- Standard Appraisal gemfile injection now skips blocks already enriched by a
  collapsed framework/appraisal matrix dependency gemfile, avoiding duplicate
  broad and version-pinned framework dependency declarations.
- Standard Appraisal gemfile injection now distinguishes ordinary modular
  support gemfiles from framework matrix fragments, so coverage and dependency
  test appraisals still receive required framework dependencies.
- TOML recipe merging now loads the concrete TOML backend provider with
  kettle-jem, so `.toml` template merges have a registered parser in ordinary
  bundle contexts.
- The generated `.kettle-jem.yml` keeps `Appraisal.root.gemfile`
  template-owned so stale root-appraisal content is replaced cleanly.
- Simple `workflows.framework_matrix` version entries can now target an
  existing appraisal with `appraisal`, `appraisal_name`, or
  `standard_appraisal`, allowing explicit collapse onto standard appraisals.
- Collapsed `workflows.framework_matrix` appraisals now preserve configured
  per-version environment variables, can skip framework workflow generation,
  respect `keep_destination` framework gemfiles, and remove replaced standalone
  framework appraisal blocks.
- Collapsed framework matrix environment variables now render into generated
  GitHub workflow matrices instead of mutating `ENV` from `Appraisals`, so each
  appraisal run receives its own framework version without definition-order
  leakage.
- README merge preservation now keeps configured destination-only sections
  instead of dropping them when the packaged README template has no matching
  heading.
- Added `KETTLE_JEM_SKIP_LOCK_NORMALIZATION` for self-templating unreleased
  gems whose dependencies cannot yet resolve from remote sources.
- Added a native `Kettle::Jem::GemSpecReader` for gemspec metadata so tooling
  built on `kettle-jem` no longer needs to call into `kettle-dev` for project
  Ruby floors and gemspec facts.
- Kept malformed destination gemspecs from leaving template tokens unresolved
  by falling back to filename-derived gem identity inside `GemSpecReader`.
- Fixed generated appraisal `eval_gemfile` paths so Appraisal2 resolves
  modular gemfiles relative to `gemfiles/` instead of `gemfiles/gemfiles/`.
- Fixed generated Appraisals content so it does not end with an extra blank line.
- Fixed generated version-gem Ruby and RBS files so whole-file template tokens
  do not add an extra blank line at EOF.
- Generated Rakefiles now install a `kettle:jem:selftest` fallback when the
  installed `kettle-jem` package lacks rake task support.
- Generated Rakefile merging now normalizes section spacing so template-added
  task blocks do not introduce RuboCop `Layout/EmptyLines` offenses.
- Fixed generated framework workflow YAML indentation so `framework:` remains
  under `strategy.matrix`.
- Removed duplicate generated `spec.homepage` assignments when destination
  gemspecs already carry the configured homepage.
- `kettle-jem install --hook-templates l` now activates the generated
  project-local `.git-hooks` by setting `core.hooksPath` to `.git-hooks` and
  ensuring the generated hook scripts are executable.
- Removed stale `continue-on-error` handling from the generated style workflow
  so RuboCop Gradual failures are enforced by default.
- Removed stale `continue-on-error` handling from the generated current workflow.
- Marked generated workflow files as template-owned by default to prevent stale
  YAML keys from surviving future template runs.
- Replaced generated Appraisal workflow matrix Gemfile indirection with a
  fixed `Appraisal.root.gemfile` job environment so Appraisal never falls back
  to the root development `Gemfile`.
- Changed packaged GitHub workflow templates to whole-file replacement so stale
  job steps from older matrix formats cannot accumulate beside new steps.
- Preserved destination coverage thresholds when replacing generated coverage
  workflows.
- Preserved the current gem in local modular gemfile workspace arrays when the
  generated local dependency wiring needs to include it.
- Excluded the current gem from generated `eval_nomono_gems` calls so local
  workspace lists do not conflict with the root `gemspec` dependency.
- Excluded already-declared gemspec dependencies from generated local
  `eval_nomono_gems` calls so local modular gemfiles do not conflict with
  development dependencies declared by the project gemspec.
- Changed post-template lockfile normalization to run `bundle update` with
  templating and local sibling overrides disabled, so dependency template
  updates are fully re-resolved against released gems.
- `kettle-jem install --accept-config` now immediately applies the newly
  bootstrapped canonical config before running bundle setup and bundled handoff,
  so first-time templating installs generate the Gemfile templating wiring that
  makes `bundle exec kettle-jem` available.
- First-time config bootstrap now seeds `project_emoji` from the destination
  gemspec summary or description when the README does not expose a leading H1
  emoji.
- Generated `mise.toml` files now preserve existing coverage thresholds from
  the destination `mise.toml` or legacy coverage workflow, so local
  `kettle-test` runs keep the project's established coverage floor.
- Added curated `rbs` and `rspec-core` binstubs because generated CI templates
  call `bin/rbs` and `bin/rspec` directly through appraisals.
- Generated optional Gemfiles now include `rbs` and `stone_checksums`,
  matching the curated binstubs generated during `kettle-jem install`.
- Updated the generated coverage bundle to require `kettle-soup-cover` 2.0.0 or newer.
- Removed the generated CodeQL workflow so templated repositories can rely on
  GitHub CodeQL default setup instead of failing from duplicate advanced setup.
- Generated workflow pruning now treats TruffleRuby 23.1 as Ruby 3.1
  compatible, matching README compatibility pruning and removing that stale
  workflow from Ruby 3.2+ projects.
- Generated JRuby 9.3 workflows now use RubyGems 3.4.22 and Bundler 2.4.22,
  matching Ruby 2.6 compatibility workflows and avoiding default-gem activation
  conflicts during Appraisal setup.
- Monorepo-root template bootstrap now falls back to package-derived namespace
  and entrypoint tokens when no gemspec-backed RubyGems config is present.
- Updated the generated documentation bundle to require `yard-fence` 0.9.1 or newer.
- Removed `--plugin timekeeper` from generated `.yardopts` because
  yard-timekeeper is installed through the rake `yard` task hook.
- Escaped generated README metadata table cells so multiline gemspec
  descriptions render with `<br>` instead of breaking table rows.
- Fixed gemspec emoji normalization so multiline quoted summaries and
  descriptions remain valid Ruby after templating.
- Fixed version-gem bootstrap so an explicit `rubygems.namespace` in
  `.kettle-jem.yml` wins over stale inferred entrypoint namespaces.
- Updated the generated contributing guide to refresh the `REEK` backlog with
  `bin/rake reek:update` instead of redirecting the raw `reek` executable.
- Replaced `bundle binstubs --all` during template install with curated
  binstubs for documented project entrypoints, and prune stale Bundler-generated
  development-tool binstubs such as `bin/reek`.
- Added `kettle-test` to the curated generated binstub set, and preserve
  `kettle-drift` binstubs when they already exist from local/plugin installs
  without requiring unreleased `kettle-drift` in every generated gemspec.
- Added `kettle-drift` to generated templating Gemfiles, resolved remotely in
  templating mode and via `KETTLE_DEV_DEV` locally, separate from the
  `STRUCTUREDMERGE_DEV` StructuredMerge local gem set.
- Refreshed generated README metadata blocks after template README merging so
  version-derived gemspec metadata such as `source_code_uri` does not stay stale.
- Added `yard-yaml` to generated local documentation Gemfiles so local
  `GALTZO_FLOSS_DEV` runs match the released documentation plugin set.
- Updated the generated development dependency on `kettle-test` to require
  2.0.1 or newer.
- Updated the generated development dependency on `kettle-dev` to require
  2.0.5 or newer.
- Monorepo-root bootstrap now keeps existing changelogs instead of replacing
  release history with a blank generated template.
- Monorepo-root Rakefiles no longer lose existing RSpec/default tasks during
  scaffold cleanup before plugin task injection runs.
- StructuredMerge family templating now runs child gem updates under the
  kettle-jem bundle so child directories without a Gemfile do not inherit the
  workspace root bundle.
- StructuredMerge family templating now uses a gitmoji-prefixed default commit
  message so scripted commits satisfy the local commit hook.
- Generated framework CI now uses an explicit framework matrix axis instead
  of GitHub Actions `include` expansion.
- Scrubbed parent Bundler activation variables before the post-template
  lockfile normalization command runs in the destination project.
- Preserved multiline heredoc gemspec assignments as whole fields during
  gemspec template merging.
- Generated two-segment framework requirements as patch-bounded pessimistic
  constraints, e.g. `~> 7.0.0`, so framework appraisals do not drift to
  later minor versions.
- Removed generated gemspec development dependencies when the destination
  already declares the same gem as a runtime dependency.
- Preserved zero-byte generated template outputs such as `REEK` instead of
  normalizing them to a single blank line.
- Added `workflows.recording` to `.kettle-jem.yml` so generated Appraisals only
  include VCR/WebMock recording gemfiles for projects that opt in.
- Applied configured `rubygems.min_ruby` to generated gemspec
  `required_ruby_version` instead of preserving a stale destination value.
- Preserved heredoc gemspec descriptions when applying project emoji
  normalization so templating does not corrupt valid `<<~` assignments.
- Generated local templating Gemfiles now wire `tree_sitter_language_pack` from
  the sibling StructuredMerge checkout when iterating on unreleased
  `kettle-jem`, avoiding broken released native gem materialization.
- Generated `spec/spec_helper.rb` now starts `kettle-soup-cover`/SimpleCov
  before loading the library so `kettle-test` produces the canonical
  `coverage/coverage.json` consumed by `kettle-changelog`.
- VersionGem-managed `version.rb` and `version.rbs` packaged template targets
  now default to whole-file replacement, preventing legacy version constants
  from being merged into the generated shape.

- kettle-jem-template-20260726-002 - Generated version files now document their
  version namespace and constants, reducing warning-only YARD lint output.

- kettle-jem-template-20260726-003 - Coverage upload steps now treat Coveralls,
  QLTY, and Codecov as optional, so provider outages do not fail CI when local
  coverage thresholds still pass.
- kettle-jem-template-20260728-004 - Generated dep-heads workflows now use the
  setup-ruby Bundler install path for direct appraisal Gemfiles, avoiding rv
  lockfile parser failures on Git and path dependencies.
- kettle-jem-template-20260728-005 - VersionGem bootstrap now creates the
  missing canonical version spec when a project only has shim namespace version
  specs.

- kettle-jem-template-20260730-001 - Gemspec package file enumeration now runs
  relative to the gemspec directory, so packaged template assets are included
  even when the gemspec is loaded from another working directory.

- kettle-jem-template-20260801-002 - Generated RSpec helpers now normalize
  managed configuration block bindings structurally, preventing mixed block
  parameter names from producing invalid configuration after a merge.
- kettle-jem-template-20260801-003 - Generated project metadata and
  documentation now normalize configured underscore hostnames to valid
  hyphenated hostnames.
- kettle-jem-template-20260801-004 - Generated organization README logos now
  use GitHub's stable organization avatar endpoint instead of assuming a
  matching Galtzo-hosted asset exists.

- Repair stale executable version headers when a configured entrypoint differs from the package name.

- Generated README titles now lead with the package name when a gem retains a different legacy namespace.

- Generated gitignore files now ignore nested modular Gemfile lockfiles.

- Preserve destination README KLOC badges when current changelog coverage metadata is unavailable.

- Allow local Gemfile bootstraps to reuse an already activated compatible nomono version instead of pinning an older lockfile version.

- Remove legacy rubocop-rspec development dependencies that conflict with generated rubocop-lts-rspec tooling.

- Recover legacy lockfiles with unsupported tree_sitter_language_pack platforms during templating bootstrap.

- Remove legacy yard-junk development dependencies that conflict with generated documentation tooling.

- Gemfile accept-template strategy now replaces an existing dependency source instead of retaining it.

- Transfer changelog filters now remove inapplicable template-owned entries from released and Unreleased sections.

- Preserve generated version requires before executable entrypoint code when later requires exist.

- Merge devcontainer JSON files as JSONC so comments and trailing commas are supported.

- Keep parser-backed and stateful template recipes out of parallel planning workers.

- Preserve destination-specific SimpleCov filters and formatters when migrating legacy SimpleCov.start configuration blocks.

- Remove legacy standard-library declarations from Appraisals blocks managed by modular x_std_libs gemfiles.

- Recreate missing managed modular Gemfiles instead of treating empty checksum records as cache hits.

- Recognize legacy Dir.chdir-wrapped git ls-files gemspec package manifests during templating.

- Replace stale byebug-family spec helper requires with debug during templating.

- Migrate byebug-family dependencies to debug independently within each appraisal.

- Remove preserved duplicate gemspec dependency declarations after template merge.

- Template policy fingerprints now invalidate cached Appraisal, gemspec, and spec helper transforms when their merge behavior changes.

- Modular Gemfile fragments now retain their named runtime dependency when materializing missing files.

- kettle-jem-template-20260802-001 - Devcontainer JSON files now merge as JSONC,
  preserving comments and trailing commas during template updates.

- Fail templating when direct project dependencies collide with templated modular Gemfiles unless an exact decision is recorded in kettle-jem configuration.

- Preserve explicit Bundler checksum validation settings during template setup.

- Prevent local modular Gemfiles from evaluating the destination gem as a sibling path dependency.

- Avoid pinning local nomono bootstraps to unavailable versions from stale lockfiles.

- Clarify modular dependency conflict decisions and reject incompatible keep_both requirements.

- Repair legacy local Gemfile nomono bootstraps before the templating dependency bundle starts.

- Run legacy local Gemfile bootstrap repair after managed template application so stale nomono pins cannot reach Bundler.

- Remove direct rdoc development dependencies from templated gemspecs; Yard owns documentation dependencies.

- Remove explicit rdoc development dependency declarations from documentation modular Gemfiles.

- Generate engine-specific dependency lockfiles for JRuby CI workflows

- Generate JRuby dependency lockfiles directly instead of requiring ignored appraisal lockfiles

- Refresh kettle-family with nomono in the templating workflow.

- Guard generated debug requires for Ruby versions below the debug gem support floor.

- Bootstrap VersionGem wiring in existing package-level shims instead of nested implementation files.

- Infer direct VERSION namespaces and remove stale VersionGem wiring from former nested implementation entrypoints.

- Allow legacy appraisal projects to opt into a compatible Bundler via KJ_BUNDLER_VERSION.

- Normalize stale VersionGem class extensions when repairing an existing package shim.

- Remove legacy VersionGem extensions from nested implementation files during package-shim repair.

- Preserve local modular Gemfile bodies during template finalization.

- Avoid duplicate version requires when a package shim delegates version loading to its implementation.

- Version specs now load inline version-gem package entrypoints before exercising the VersionGem API.

- Version specs now require the discovered Ruby entrypoint for hyphenated package names.

- Version bootstrap repairs remove stale package-name requires when the discovered Ruby entrypoint uses a different require path.

- Version specs for packages with nested version entrypoints now load the package shim when it owns the version bootstrap.

- Use the canonical version file when deriving a gem namespace during templating.

- Invalidate version namespace template checksums after renderer policy changes so corrected bootstrap output can repair prior template damage.

- Reconcile malformed version namespaces against destination class declarations during templating.

- Preserve class-based version namespaces during template bootstrap.

- Preserve modular Gemfile content while filtering direct dependency conflicts.

- Keep policy-preserving modular Gemfile rewrites during lint autocorrection.

- Preserve explicit class namespace superclasses when generating VersionGem version files.

- Preserve tracked project-owned Bundler binstubs during template bootstrap.

- Preserve existing Version module includes when templating version files.

- Generated workflows now pin the setup-ruby-flash revision that supports compatibility-bundle retries.

- Debug requires generated by templating now remain opt-in and disabled in CI

- Define the Discord badge reference in generated CONTRIBUTING.md files.

- Restore legacy LICENSE.txt and workflow cleanup during templating, and treat falsey TSLP_DEV values as unset.

- Migrate MIT LICENSE.txt copyright notices safely and preserve custom license files with an unlabelled LICENSE.md link.

- Keep git-blame copyright facts authoritative when migrating legacy MIT LICENSE.txt files.

- Monorepo subgem mise templates no longer enforce aggregate coverage thresholds during per-gem release checks.

- Exclude the intentional vHEAD.gemfile appraisal filename from templated RuboCop filename checks.

- Include the canonical Rakefile scaffold in monorepo subgem templates.

- Resolve all local StructuredMerge sibling dependencies in isolated require-boundary tests.

## [7.0.0] - 2026-05-05

- TAG: [v7.0.0][7.0.0t]

### Added

- Released kettle-jem as part of the initial StructuredMerge Ruby 7.0.0 gem set.
- Included packaged templates and parser-backed merge support for Ruby gem templating.

[Unreleased]: https://github.com/structuredmerge/structuredmerge-ruby/compare/kettle-jem-v8.1.0...HEAD
[8.1.0]: https://github.com/structuredmerge/structuredmerge-ruby/compare/kettle-jem-v8.0.9...kettle-jem-v8.1.0
[8.1.0t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/kettle-jem-v8.1.0
[8.0.9]: https://github.com/structuredmerge/structuredmerge-ruby/compare/kettle-jem-v8.0.8...kettle-jem-v8.0.9
[8.0.9t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/kettle-jem-v8.0.9
[8.0.8]: https://github.com/structuredmerge/structuredmerge-ruby/compare/kettle-jem-v8.0.7...kettle-jem-v8.0.8
[8.0.8t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/kettle-jem-v8.0.8
[8.0.7]: https://github.com/structuredmerge/structuredmerge-ruby/compare/kettle-jem-v8.0.6...kettle-jem-v8.0.7
[8.0.7t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/kettle-jem-v8.0.7
[8.0.6]: https://github.com/structuredmerge/structuredmerge-ruby/compare/kettle-jem-v8.0.5...kettle-jem-v8.0.6
[8.0.6t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/kettle-jem-v8.0.6
[8.0.5]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.4...kettle-jem-v8.0.5
[8.0.5t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/kettle-jem-v8.0.5
[8.0.4]: https://github.com/structuredmerge/structuredmerge-ruby/compare/kettle-jem-v8.0.3...v8.0.4
[8.0.4t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.4
[8.0.3]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.2...kettle-jem-v8.0.3
[8.0.3t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/kettle-jem-v8.0.3
[8.0.2]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.1...v8.0.2
[8.0.2t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.2
[8.0.1]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.0...v8.0.1
[8.0.1t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.1
[8.0.0]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.45...v8.0.0
[8.0.0t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.0
[7.1.45]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.44...v7.1.45
[7.1.45t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.45
[7.1.44]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.43...v7.1.44
[7.1.44t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.44
[7.1.43]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.42...v7.1.43
[7.1.43t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.43
[7.1.42]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.41...v7.1.42
[7.1.42t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.42
[7.1.41]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.40...v7.1.41
[7.1.41t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.41
[7.1.40]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.39...v7.1.40
[7.1.40t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.40
[7.1.39]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.38...v7.1.39
[7.1.39t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.39
[7.1.38]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.37...v7.1.38
[7.1.38t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.38
[7.1.37]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.36...v7.1.37
[7.1.37t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.37
[7.1.36]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.35...v7.1.36
[7.1.36t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.36
[7.1.35]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.34...v7.1.35
[7.1.35t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.35
[7.1.34]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.33...v7.1.34
[7.1.34t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.34
[7.1.33]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.32...v7.1.33
[7.1.33t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.33
[7.1.32]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.31...v7.1.32
[7.1.32t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.32
[7.1.31]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.30...v7.1.31
[7.1.31t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.31
[7.1.30]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.29...v7.1.30
[7.1.30t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.30
[7.1.29]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.28...v7.1.29
[7.1.29t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.29
[7.1.28]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.27...v7.1.28
[7.1.28t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.28
[7.1.27]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.26...v7.1.27
[7.1.27t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.27
[7.1.26]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.25...v7.1.26
[7.1.26t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.26
[7.1.25]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.24...v7.1.25
[7.1.25t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.25
[7.1.24]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.23...v7.1.24
[7.1.24t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.24
[7.1.23]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.22...v7.1.23
[7.1.23t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.23
[7.1.22]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.21...v7.1.22
[7.1.22t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.22
[7.1.21]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.20...v7.1.21
[7.1.21t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.21
[7.1.20]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.19...v7.1.20
[7.1.20t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.20
[7.1.19]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.18...v7.1.19
[7.1.19t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.19
[7.1.18]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.17...v7.1.18
[7.1.18t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.18
[7.1.17]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.16...v7.1.17
[7.1.17t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.17
[7.1.16]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.15...v7.1.16
[7.1.16t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.16
[7.1.15]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.14...v7.1.15
[7.1.15t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.15
[7.1.14]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.13...v7.1.14
[7.1.14t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.14
[7.1.13]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.12...v7.1.13
[7.1.13t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.13
[7.1.12]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.11...v7.1.12
[7.1.12t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.12
[7.1.11]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.10...v7.1.11
[7.1.11t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.11
[7.1.10]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.8...v7.1.10
[7.1.10t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.10
[7.1.8]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.7...v7.1.8
[7.1.8t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.8
[7.1.7]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.6...v7.1.7
[7.1.7t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.7
[7.1.6]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.5...v7.1.6
[7.1.6t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.6
[7.1.5]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.4...v7.1.5
[7.1.5t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.5
[7.1.4]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.3...v7.1.4
[7.1.4t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.4
[7.1.3]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.2...v7.1.3
[7.1.3t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.3
[7.1.2]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.1...v7.1.2
[7.1.2t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.2
[7.1.1]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.0.0...v7.1.1
[7.1.1t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.1
[7.0.0]: https://github.com/structuredmerge/structuredmerge-ruby/compare/0aae485e7ca20583b73f8c146f467a64e526ca41...v7.0.0
[7.0.0t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.0.0
