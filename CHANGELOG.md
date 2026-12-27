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

- **prism-merge** exposes the Gemfile dialect and the two-way merge options `preference` and `add_template_only_nodes` through the typed `rust.ruby` provider.

- **prism-merge** adds the opt-in `rust.ruby` provider. It runs two-way and three-way Ruby merges through the core walk using the bundled native Prism parser.

### Changed

- **go-merge**: Each spec in an `import ( … )` block is now its own owner, with the signature the same import has outside a block (`[:import, [nil, "os"]]`). The `import (` and `)` lines are the owners `[:import_block, N, :open]` and `[:import_block, N, :close]`. A three-way merge therefore takes the union of the imports both sides added, and an import change in a block no longer blocks the whole file with `unproven_grouped_ownership`. An import theirs added goes next to the imports around it in theirs. This matches the core kernel. A block written on shared lines keeps the single `[:import_group, …]` owner. `var`, `const` and `type` blocks are unchanged.

### Deprecated

### Removed

### Fixed

- **prism-merge**: Merging no longer drops source. Kept now: `__END__` and the data after it, class and module bodies with their own `rescue` or `ensure`, comments above the first statement of a `begin` body, comment-only class bodies, `=begin` comments, and separate operator assignments such as `@a ||= 1` and `@b ||= 1`.

- **prism-merge**: Statements documented with the same line, such as `# @return [void]`, each keep it. With template preference only the first one did.

- **prism-merge**: Class and block headers that span several lines are merged into valid Ruby.

- **prism-merge**: Files with `next`, `break`, `redo` or `retry` in a merged body, destructured parameters, or `@example` tags in doc comments no longer raise an error or garble the comment. An `@example` is matched by its title and added or kept like a statement.

- **prism-merge**: Comments after a statement are written once, and those of the destination are no longer replaced by those of the template when the destination is preferred.

- **prism-merge**: Merging a second time no longer deletes comments, repeats comments, adds statements late, or adds and removes blank lines in the cases of issue 290.

- **prism-merge**: Comments and blank lines after the last statement of a `begin` body are kept.

- **prism-merge**: Comments with the same text above or below different statements of the destination are each kept.

- **prism-merge**: A comment below `# frozen_string_literal: true` in a template with only comments is no longer added again on every merge.

- **prism-merge**: With template preference, a comment of the destination with a blank line below it is kept above a statement both sides have. A comment the destination ends with gets a blank line before the template's next comment.

- **prism-merge**: A template statement is added when the only copy in the destination is dropped with a block deeper down, with the second of two alike blocks, or with a block the template does not have. It was missing from the result until the next merge.

### Security

## [8.1.0] - 2026-12-24

- TAG: [v8.1.0][8.1.0t]
- COVERAGE: 85.99% -- 54908/63852 lines in 572 files
- BRANCH COVERAGE: 66.31% -- 19364/29203 branches in 572 files
- 73.07% documented

### Added

- Add experimental `smorg-rb impact` to identify Ruby calls affected by dependency upgrades, following inheritance, mixins and aliases, and to report each gap in the analysis.
- `smorg-rb impact` types a receiver through what methods return and what constructors are given. A method whose body ends in `Const.new(...)` (also memoized as `@x ||= Const.new(...)`) returns a `Const`, so `client.auth_code.get_token` resolves when `client` and `auth_code` are such methods. An instance variable set from an `initialize` parameter holds the class every construction passes (`Strategy.new(self)`). Anything that could put another object there (an early `return`, a `rescue`, an attribute writer, a reassigned parameter, a subclass `initialize`, a construction with another or unknown argument) leaves the receiver untyped, as before.
- `smorg-rb impact` matches a bare call inside a block to a dependency method when exactly one has that name and the consumer defines none, as with `skip_for` or `raise_error` in an RSpec example. The finding is marked `likely: matched by name only`, has `matched_by: "name"`, and never reads as BREAKING.
- `smorg-rb impact` follows `require` and `require_relative` of literal paths: changed load-time code in a file the consumer loads is reported under `load_time_required`, apart from code it does not load.
- `smorg-rb impact` reports a Ruby dependency file that starts or stops requiring a library outside the dependency, under the new check `requires_changed`.
- `smorg-rb impact` reads the block of a Ruby `Class.new` or `Module.new` as the body of a class or module: what it extends, includes and inherits is followed, so a macro called in the block and the methods it defines resolve to the dependency. Outside a method only; inside one the block is read as before.

- smorg-rb impact: add lockfile diff (`--lockfile-before` / `--lockfile-after`) and `bundle outdated` (`--lockfile` / `--outdated`) modes to analyze every gem upgrade in a `Gemfile.lock` (#250)
- `smorg-rb impact` resolves RSpec's `described_class` to the class its example group describes, and follows a Ruby local that holds a class (`klass = Dep::Base`, `sub = Class.new(Dep::Base)`), so calls on them and on `.new` of them are checked against the dependency where they were only matched by name.

- smorg-rb impact: add pinned 20-gem upgrade corpus manifest (SHA-256 verified) and `Smorg::RB::Impact::Corpus` tally harness (#250)

- smorg-rb impact: wire `--corpus` / `--cache-dir` CLI mode and use `raw_require_paths` when resolving gemspecs on RubyGems 4 (#250)
- `smorg-rb impact` follows a literal `autoload` to its file when the consumer or a loaded file uses the constant. `autoload` was not read before.
- `smorg-rb impact --api --before PATH --after PATH [--internal NAMESPACE]...` reports what changed in a Ruby library's public API between two versions, with no consumer. Each fact has a kind: `removed`, `added`, `kind_changed` (a class became a module, for one), `visibility_restricted`, `visibility_loosened`, `signature_narrowed`, `signature_widened`, `signature_changed` (compatibility cannot be shown), `default_changed`, `value_changed`, `body_changed`, `load_time_changed`, `ancestor_added`, `ancestor_removed`, `deprecated`, `dynamic_definition_changed`, `file_added`, `file_removed`. Public means visible in Ruby and not hidden by `private_constant`, `@api private`, `@private`, `:nodoc:` or `--internal`. What a class inherits counts as its own, so moving a method to a parent is not a removal, and a change to the arguments of `new` is reported on `#initialize`. The facts are neutral: which kind calls for which version bump is the caller's policy.

- tree_haver: `TreeHaver::Base::Node#canonical_ast_sexp` and `#canonical_ast_fingerprint` describe a node and its subtree without comments or positions, so two sources that differ only in formatting or comments compare as equal. The Prism backend also takes in what Prism keeps outside child nodes (names, operators, flags).

### Changed

- `smorg-rb impact` reports findings in four levels: what breaks, what changed, what could not be checked and what was ruled out. The verdict now comes from the calls the model resolved; what could not be checked is listed and no longer makes the verdict UNKNOWN. `--strict` and the new `strict_verdict` JSON field keep the old rule. The JSON report gains `strict_verdict` and `findings`.
- `smorg-rb impact` follows methods, classes and constants declared inside class-body and top-level conditionals as declarations. A change to one no longer counts as changed load-time code.
- `smorg-rb impact` names load-time code only for classes the consumer reaches, counts the rest in one finding, and names the file whose load-time code changed.

- [kc] kettle-jem/template: updated 1 project file since the last release:
  - code and tests (1)
- `smorg-rb impact` reports calls on receivers of unknown type to operators and conversions (`==`, `<<`, `[]`, `to_s` and the like) as one unchecked finding, not one per name.
- `smorg-rb impact` reports each thing it cannot follow in a dependency once, naming up to three of the consumer's calls that lead to it, where it used to repeat the note for every such call. The note now starts with the dispatch site: `dynamic dispatch (send) at lib/dep.rb:2 may reach changed code: called through Dep.one, Dep.two`.
- `smorg-rb impact` reports a module that generates methods once for each name called on it, with a count of the call sites, where it used to repeat the note for every call site.
- The opt-in live run of the `smorg-rb impact` corpus (`SMORG_IMPACT_CORPUS=1`) holds the tally to loose bounds, and with `SMORG_IMPACT_CORPUS_RUST=<smorg binary>` holds the Rust analyzer to the same verdicts and uncertainty categories.
- `smorg-rb impact` reports load-time code the consumer runs as a change in behaviour, not as something unchecked: a changed class body or top-level statement in a class the consumer reaches or a file it requires now makes the verdict BEHAVIORAL, with and without `--strict`. An upgrade that was SAFE with such a note is now BEHAVIORAL.
- `smorg-rb impact` rules out a load-time change in a file the consumer does not load, when every load can be read. It stays unchecked when the consumer requires nothing of the dependency by name, calls `Bundler.require`, or loads a file that loads others by a computed name (a computed `require`, `load` or `autoload`, Zeitwerk, or a computed `const_get` beside an `autoload`). On the pinned corpus, `--strict` answers UNKNOWN for 5 of 20 upgrades, down from 16.
- `smorg-rb impact` rules out what a Ruby dependency could only do through another library: when the consumer neither requires nor names it, its load-time changes, changed requires, and name matches on untyped receivers no longer make `--strict` answer UNKNOWN. Each such finding says so. The doubt stays when the consumer calls `Bundler.require` or loads by a computed name, reads a global the dependency assigns, or when the dependency changed something at top level, in a class Ruby defines, or in a class the consumer declares.
- `smorg-rb impact` rules out more of what an untouched Ruby dependency cannot do: a changed method or constant at top level, in a class Ruby defines, or in a class the consumer declares keeps the doubt only when the consumer could meet it. That is when the consumer writes its name, computes a method name (`send`), or Ruby calls it itself (an operator, `to_s`, `each`, `initialize`, `require` and the like). A dependency that patches `String` with a method the consumer never calls no longer makes `--strict` answer UNKNOWN.

- tree_haver: Require `structuredmerge-core` `~> 0.6` (was `~> 0.5`). This is the core release the family is now tested with.

### Fixed

- `smorg-rb impact` reports BREAKING for `A.new` when a Ruby dependency turns the class `A` into a module or makes its `new` private. Both read as SAFE.
- `smorg-rb impact` reports a change in what `protected_method_defined?` and the like answer when a method moves between `private` and `protected`.
- `smorg-rb impact` reports a prebuilt native gem (`nokogiri` for Linux, for one) as UNKNOWN in the lockfile modes, as it does a gem that builds its extension. It analyzed only the Ruby files.
- `smorg-rb impact` refuses a gem name or version in a lockfile that is not a valid one, before using it in a path or a `gem fetch` command.
- `smorg-rb impact` follows the mixins a module applies from its `included`, `extended` or `prepended` hook (`base.extend(ClassMethods)`), the `ClassMethods` of an `ActiveSupport::Concern`, and mixins applied from outside a class body (`Const.extend(Mod)`, `Const.class_eval { extend Mod }`). A change to a method reached only this way was reported as SAFE.
- `smorg-rb impact` no longer treats `include`, `extend`, `prepend` and `class_eval` on a class as calls that might run its conversion methods.
- `smorg-rb impact` counts the top-level code of a file as reached only when that file declares something the consumer reaches. It was listed as reached whenever any file was.
- ruby-merge reads `# :nocov: reason` as a coverage directive, as SimpleCov does. A marker followed by a reason was taken for prose, which left its closing marker unpaired and printed an `unclosed coverage directive` warning.
- `smorg-rb impact` no longer reports BREAKING when a dependency stops reopening a class Ruby itself defines (`Date`, `String`, `Regexp` and the like). The methods it added there are still reported as removed.
- `smorg-rb impact` no longer reports that `send` may reach changed code when no method changed. A release that only bumps a version constant now reads SAFE with `--strict`.
- `smorg-rb impact` no longer reports a Ruby `method`, `public_method`, `instance_method` or `public_instance_method` lookup as possibly reaching changed code when no method changed.

- smorg-rb impact: the lockfile and corpus modes name each gem file relative to its own require path, as `require` names it, so a consumer's `require` finds the file whatever the gem's require path is (`lib/concurrent-ruby` in concurrent-ruby). This replaces the `lib/` prefix stripping in the ast-merge analyzer, which missed such gems and which the Rust analyzer did not have (#250)
- `smorg-rb impact` no longer counts the top-level code of a file as reached because the file reopens a namespace the consumer got from a file it requires. A file the consumer is not seen to load now counts only for what no loaded file declares.
- `smorg-rb impact` reads a load path anchored at `__dir__` (`load "#{__dir__}/lib/version.rb"`) as a file beside the one that loads it. It counted as a load by a computed name.
- `smorg-rb impact` no longer answers SAFE when a Ruby dependency changed, added or removed a `method_missing` that may answer a consumer call on a receiver of unknown type. Such calls are now one unchecked finding, UNKNOWN under `--strict`. A changed `respond_to_missing?` does the same for `respond_to?`.

- `rbs-merge` names a node of an anonymous class when a freeze block partly overlaps it, so the merge raises `InvalidStructureError`. It raised `NoMethodError`.

## [8.0.6] - 2026-12-22

- TAG: [v8.0.6][8.0.6t]
- COVERAGE: 85.60% -- 52526/61365 lines in 567 files
- BRANCH COVERAGE: 65.19% -- 18006/27620 branches in 567 files
- 72.96% documented

### Changed

- `ast-merge` / `json-merge`: Eliminate quadratic O(n²) scaling in `Ast::Merge::Layout::Augmenter#build!`, `Ast::Merge::FileAnalyzable#layout_attachment_for`, and `Json::Merge::NodeWrapper` (~4–8× faster and ~5.5× fewer allocations on large JSON and TOML merges) ([#240](https://github.com/structuredmerge/structuredmerge-ruby/issues/240))

## [8.0.5] - 2026-12-17

- TAG: [v8.0.5][8.0.5t]
- COVERAGE: 85.57% -- 52403/61239 lines in 567 files
- BRANCH COVERAGE: 65.15% -- 17945/27546 branches in 567 files
- 72.96% documented

### Added

- `ast-crispr`: Add `Ast::Crispr::ReplaceBatch` (and `:replace_batch` operation profile) to apply multiple non-overlapping structural replacements in a single parse pass, and memoize `DocumentContext#structural_owners` per owner scope ([structuredmerge-ruby#228](https://github.com/structuredmerge/structuredmerge-ruby/issues/228)).

### Changed

- `ast-merge`: Speed up `Ast::Merge::Comment::QuotedHashLineParser#parse` by replacing per-line Parslet parsing with a single-pass `StringScanner` (fast-pathing lines without `#`, ~170× faster on large YAML/dotenv/bash files), and optimize `Ast::Merge::StructuralEdit::PlanSet#merged_content` to splice multiple plans in-place on a single line array (accepting optional `line_chunks:` on `SplicePlan.new`) ([structuredmerge-ruby#228](https://github.com/structuredmerge/structuredmerge-ruby/issues/228)).

- [kc] kettle-jem/template: updated 7 project files since the last release:
  - code and tests (1)
  - dependencies (1)
  - other (3)
  - workflows (2)

## [8.0.4] - 2026-12-14

- TAG: [v8.0.4][8.0.4t]
- COVERAGE: 62.31% -- 37989/60966 lines in 567 files
- BRANCH COVERAGE: 49.81% -- 13646/27397 branches in 567 files
- 72.96% documented

### Changed

- [kc] kettle-jem/template: updated 4 project files since the last release:
  - code and tests (1)
  - dependencies (1)
  - other (2)

## [8.0.3] - 2026-12-12

- TAG: [v8.0.3][8.0.3t]
- COVERAGE: 62.30% -- 37971/60947 lines in 567 files
- BRANCH COVERAGE: 49.79% -- 13634/27383 branches in 567 files
- 72.96% documented

### Added

- ast-template: New Ast::Template::ToolConfig — shared loading for per-tool YAML config files (canonical + legacy paths, both-present conflict error, safe YAML permitting Date, root-must-be-a-mapping check, tool-specific validation via block); extracted from kettle-jem for reuse by other templating tools (kettle-fwd)

### Fixed

- Preserve native language-pack load errors in TreeHaver diagnostics after an earlier failed require.

## [8.0.2] - 2026-12-12

- TAG: [v8.0.2][8.0.2t]
- COVERAGE: 62.26% -- 37919/60907 lines in 566 files
- BRANCH COVERAGE: 49.71% -- 13607/27371 branches in 566 files
- 72.96% documented

### Changed

- Lock family root `Gemfile.lock` to `structuredmerge-core` `0.5.0`.
- Raise `structuredmerge-core` requirement to `~> 0.5` across `tree_haver` and `typed_core` gemfiles, and update remaining lockfiles to `0.5.0`.
- Update `tree_sitter_language_pack` lockfiles to `2.1.1`.

### Fixed

- Restore all Ruby-series modular gemfile buckets referenced by `gemfiles/modular/x_std_libs.gemfile` and `gemfiles/modular/rspec.gemfile` across all 34 gems, eliminating dangling static `eval_gemfile` references ([structuredmerge-ruby#185](https://github.com/structuredmerge/structuredmerge-ruby/issues/185)).
- psych-merge: accept both binary `String` (`structuredmerge-core` >= 0.5.0) and byte `Array` (`0.4.x`) from `SourceInput#bytes` in `Psych::Merge::CoreParserHost`.

## [8.0.1] - 2026-12-08

- TAG: [v8.0.1][8.0.1t]
- COVERAGE: 62.14% -- 37722/60709 lines in 566 files
- BRANCH COVERAGE: 49.57% -- 13497/27228 branches in 566 files
- 72.96% documented

### Changed

- prism-merge: cut over from `prism ~> 1.6` to `prism ~> 2.1`, parsing with `attach_comments: true`, indexing top-level leading and trailing comment ownership from `Node#comments` / `StatementsNode#comments` in `FileAnalysis`, and migrating `UnlessNode` / `RescueNode` traversal off the removed `consequent` accessor
- [kc] kettle-jem/template: updated 4 project files since the last release:
  - code and tests (1)
  - dependencies (1)
  - workflows (2)

### Fixed

- prism-merge: ignore empty-key Prism 2 magic comments so `# :nocov:` remains classified as a `coverage_directive`
- tree_haver: check descendants recursively in `TreeHaver::Backends::Prism::Node#has_error?` so Prism 2 `ErrorRecoveryNode` nodes are detected at any depth

## [8.0.0] - 2026-12-04

- TAG: [v8.0.0][8.0.0t]
- COVERAGE: 62.11% -- 37645/60614 lines in 566 files
- BRANCH COVERAGE: 49.49% -- 13445/27167 branches in 566 files
- 72.91% documented

### Changed

- [kc] kettle-jem/template: updated 15 project files since the last release:
  - code and tests (1)
  - dependencies (1)
  - documentation (1)
  - other (1)
  - workflows (11)

## [7.1.22] - 2026-12-01

- TAG: [v7.1.22][7.1.22t]
- COVERAGE: 62.05% -- 37504/60446 lines in 566 files
- BRANCH COVERAGE: 49.40% -- 13376/27078 branches in 566 files
- 72.91% documented

### Fixed

- prism-merge: repeated-merge comment duplication — destination comment blocks emitted as a matched node's external trailing comments are now tracked, and recursive node body merges dedup destination leading comments against already-emitted destination comments (previously only the template branch deduped), so a destination-side repeated comment block no longer gains one copy per merge (the kettle-jem spec/spec_helper.rb drift amplifier)

## [7.1.21] - 2026-11-29

- TAG: [v7.1.21][7.1.21t]
- COVERAGE: 61.89% -- 37268/60215 lines in 565 files
- BRANCH COVERAGE: 49.23% -- 13275/26966 branches in 565 files
- 72.91% documented

### Changed

- Raised the nomono floor to >= 1.1.19 in Appraisal gemfiles (ast-merge-git, tree_haver), and raised the kettle-changelog, kettle-dev, kettle-drift, and kettle-family dependency floors to the latest releases

### Fixed

- bash-merge, go-merge, html-merge, prism-merge, rbs-merge, rust-merge, markdown-merge: UTF-8 source range checks and slicing (`safe_range?`, line deletion range, class-body insertion byte, source-preserving provider) now operate on a binary view of the source so byte offsets stay byte-aligned; previously multibyte sources could mis-slice or mis-detect line boundaries

- tree_haver: `Node#text` (and `Base::Node#text`) fallback extraction now uses `byteslice` with the node's byte offsets instead of character-indexed `String#[]`, returning correct text for multibyte sources

- ast-merge-git, tree_haver: the generated `templating_local.gemfile` now resolves the nomono lockfile from `BUNDLE_GEMFILE`, uses the Bundler DSL Gemfile stack, and falls back to `GEM_PATH` for nomono bootstrap, fixing CI boot failures

## [7.1.20] - 2026-11-26

- TAG: [v7.1.20][7.1.20t]
- COVERAGE: 61.78% -- 37082/60021 lines in 565 files
- BRANCH COVERAGE: 49.11% -- 13188/26855 branches in 565 files
- 72.91% documented

### Added

- tree_haver: a release gate spec fails when the family root Gemfile.lock is behind the latest released tree_sitter_language_pack or structuredmerge-core

- family root coverage floor: add .github/workflows/coverage.yml, which enforces the aggregate root suite's measured coverage (61.78% lines, 49.10% branches) as a hard minimum in CI and is the file kettle-changelog reads for the release coverage gate, so coverage can only ratchet up

### Changed

- tree_haver: structuredmerge-core requirement raised to ~> 0.3 (first release with the native tree-sitter-rust node shape)

### Fixed

- family root coverage: add a root .simplecov that tracks gems/*/lib so release changelogs record the real aggregate coverage; every release since 7.1.6 recorded 0.00% (0/0 lines in 0 files) because the aggregate suite tracked no files

## [7.1.19] - 2026-11-23

- TAG: [v7.1.19][7.1.19t]
- COVERAGE: 61.76% -- 37041/59976 lines in 565 files
- BRANCH COVERAGE: 49.05% -- 13157/26822 branches in 565 files
- 72.91% documented

### Added

- kettle-jem: the `current.yml` workflow template now removes the eMudhra-related roots that Apple still ships in `/etc/ssl/cert.pem` as its first step (before checkout) on macOS runners, when `macos` is a declared platform. The inlined script, `lib/kettle/jem/ci/harden_macos_ca_bundle.sh`, matches by certificate subject, logs each removed fingerprint and fails if any remains; it is not emitted for destinations without macOS lanes (galadran/we-have-a-problem.com#157)

- ast-crispr-yaml-psych: `Selectors.mapping_entry` and `Selectors.sequence_item` can be used as `Insert` destinations (insert after the matched owner) (#105)

### Changed

- structuredmerge-core local wiring now uses nomono (`eval_nomono_gems` with `subdirs`, nomono >= 1.1.18) instead of hand-rolled `STRUCTUREDMERGE_CORE_DEV` parsing in every templating gemfile; the kettle-jem templates generate the same wiring. The nomono floor is bumped to >= 1.1.18 across the family.

- tree_haver: structuredmerge-core floor raised to the first released version, 0.2.2; registry resolution now works with STRUCTUREDMERGE_CORE_DEV unset, unblocking family releases

### Removed

- `STRUCTUREDMERGE_CORE_PUBLISHED` switch: an unset or false `STRUCTUREDMERGE_CORE_DEV` already resolves `structuredmerge-core` from the registry through the gemspec dependency, like every other `*_DEV` variable.

### Fixed

- ast-crispr-yaml-psych: mapping entry owners now span from the key line through the last value line, so `Replace`/`Delete` no longer leave an orphaned or duplicate key when the value starts on a following line (#105)

- dev benchmark CI job no longer races unpublished lockstep versions: the ast-merge-git appraisal root baseline now resolves lockstep siblings (ast-merge, tree_haver) from STRUCTUREDMERGE_DEV workspace paths, mirroring .github/typed_core.gemfile, so pre-publication aggregate validation runs resolve instead of failing registry-only

- ast-merge-git: LocalBenchmarkRunner#verify_environment! creates the tmp_root before realpath resolution; fresh checkouts without gems/ast-merge-git/tmp no longer crash the family suite with Errno::ENOENT (observed on CI runners)

- kettle-jem: Packaged modular ostruct r4 template now declares `~> 0.6`, `>= 0.6.1`, matching the floors destinations add on the Appraisals side; divergent duplicate ostruct declarations across a bundle's eval_gemfile chain are fatal under Bundler 4

- kettle-jem: Ruby and gemfile template merges now pass the configured freeze_token (default kettle-jem) through to Prism::Merge, so freeze blocks in templated Gemfiles and Ruby files are honored uniformly with YAML/JSON/dotenv merges; previously the gemfile path never forwarded the token and Prism::Merge's own default (prism-merge) silently decided ownership, letting template refreshes erase frozen gem declarations

## [7.1.18] - 2026-10-30

- TAG: [v7.1.18][7.1.18t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Changed

- kettle-family release: Remove kettle-jem from aggregate_validation exclude_members so it releases with the shared cohort (marked prep commit, no duplicate full-family CI run, no independent CI monitoring) instead of re-running the full workflow per release

### Fixed

- Restore per-Ruby-version modular Gemfile variants (x_std_libs r2/r3/r3.1 libs plus std-lib gem variant files across all members) deleted by the 7.1.41 template sweep but still referenced by the committed version-split loaders; CI's Ruby 3.3 probe and every sub-4.0 bundle evaluation hit Errno::ENOENT without them

## [7.1.17] - 2026-10-29

- TAG: [v7.1.17][7.1.17t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Fixed

- Adapt the opt-in typed-core Rust providers to the regenerated structuredmerge-core Ruby binding: OperationPolicy is now a sum-type module with OperationPolicyAnalyze, OperationPolicyDiff2, OperationPolicyMerge2, and OperationPolicyMerge3 variant wrappers, replacing the removed from_* factory methods and restoring the kernel artifact integration for the bash, git, go, json, rust, and typescript providers.

## [7.1.16] - 2026-10-23

- TAG: [v7.1.16][7.1.16t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Fixed

- json-merge: merge3 composites no longer fail with render_failure when both sides edit the same object — theirs-side pair splices now align trailing commas with the replaced ours pair, and non-whole-line-addressable (e.g. compact single-line) sources fall back to verified planned-value emission.

## [7.1.15] - 2026-10-21

- TAG: [v7.1.15][7.1.15t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Fixed

- Correct TruffleRuby CI template comments: cap workers at two to bound memory use, not to force serial execution.

## [7.1.14] - 2026-10-20

- TAG: [v7.1.14][7.1.14t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Added

- kettle-jem-template-20260720-005 - README Support & Community links now
  include RubyForum.
- kettle-jem-template-20260726-001 - Projects now include YARD lint
  configuration and documentation dependencies so documentation issues fail
  before generated docs are refreshed.
- kettle-jem-template-20260727-001 - Spec harness documentation now lists the
  RSpec helpers provided by `kettle-test`.
- kettle-jem-template-20260913-001 - Templating now also surfaces a review
  entry in `dependency_conflicts.resolve` when a direct development
  dependency doesn't support one or more of this project's declared
  `engines:` and has no template-managed modular home (e.g. `sqlite3` on
  `jruby`). Review each entry and pick a resolution per the project's own
  engine support needs.

### Changed

- kettle-jem-template-20260716-002 - Gemspecs now ship fewer repository-only
  files, reducing package noise for downstream packagers.
- kettle-jem-template-20260720-002 - Development Gemfiles now use the released
  `tree_sitter_language_pack` gem 1.13.3 or newer by default.
- kettle-jem-template-20260725-002 - Version specs now use `anonymous_loader` to
  cover `version.rb` without redefining constants, or are removed when version
  specs are not managed for the project.
- kettle-jem-template-20260801-001 - Generated README gem dashboard links now
  use ClickGems instead of BestGems.
- Generated Ruby workflows now use clearer setup-ruby-flash planning and can
  prepare appraisal-only jobs without installing the main Gemfile bundle.

## [7.1.13] - 2026-10-19

- TAG: [v7.1.13][7.1.13t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Added

- ast-merge: Add a shared error contract with concise summaries, structured context, and cause-chain diagnostics that preserve original backtraces.

- Add config-merge with validated YAML policies and base-aware option-file merging.

## [7.1.12] - 2026-10-17

- TAG: [v7.1.12][7.1.12t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Added

- [kc] ast-crispr-toml-adapter: ast-crispr-toml: new TOML adapter for ast-crispr — table blocks (including dotted sub-tables and array tables, ranges clamped to body end, leading comments selectable) and pairs addressed by dotted key paths, backed by toml-merge FileAnalysis; Selectors.table/Selectors.pair with ast-crispr Actor integration; templated and registered as a family member

## [7.1.11] - 2026-10-17

- TAG: [v7.1.11][7.1.11t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Added

- ast-template: New Ast::Template::TokenApplication — the slice-1041 token-application contract (stringified replacements, on-missing-keep resolution with canonical keys, namespace-scoped unresolved scan raising UnresolvedTokensError); conformance-verified against structuredmerge/fixtures templating/slice-1041-token-application; first extraction of generic templating machinery from kettle-jem (slice-1040)

- ast-template: New Ast::Template::Strategies — the slice-1042 strategy resolution/application contract (strategy vocabulary, per-path overrides, the keep/raw_copy/accept_template/merge decision table with the trivial-merge short-circuits), conformance-verified against structuredmerge/fixtures templating/slice-1042-strategy-application

- Ast::Template::FileTypes — destination-path file-type detection extracted from kettle-jem as the slice-1043 contract, fixture-driven conformance specs (structuredmerge/fixtures/templating/slice-1043-merge-dispatch)

- Ast::Template::MergeDispatch — merge dispatch routing file types to merger adapters (yaml/toml/markdown defaults via psych-merge/citrus-toml-merge/markdown-merge, lazily required); consumer policy types (gemspec, ruby family, json variants, dotenv, rbs, bash, gitignore) register adapters

### Changed

- Uncap the turbo_tests2 dependency (>= 3.1.12, no upper bound): turbo_tests2 4.0 dropped parallel_tests for runtime_groups, and kettle-test only shells out to the turbo_tests2 executable, which kept its CLI surface; family members could not resolve the templated turbo_tests2 ~> 4.0 floor against kettle-test's < 4 cap

- kettle-jem: token application (resolve_template_tokens, yaml_scalar_value_template_tokens, stringify_template_tokens) now delegates to Ast::Template::TokenApplication instead of an inline implementation; adds ast-template ~> 7.1 (>= 7.1.11) dependency, resolvable once the family publishes 7.1.11

- kettle-jem: the keep_destination early return and the empty/identical-destination merge short-circuits now delegate to Ast::Template::Strategies predicates instead of inline checks

- ast-merge-git: refresh pinned Git competitor to 2.56.0 (source revision a018953688f1b10bddf91bff8747068f5f4746a4); local benchmark spec now derives competitor expectations from the corpus pin instead of duplicating literals

## [7.1.10] - 2026-10-11

- TAG: [v7.1.10][7.1.10t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 72.95% documented

### Added

- Add opt-in Rust host provider adapters for Go and Rust merge operations.

- Add an opt-in RustHostProvider for TypeScript analyze, merge2, and merge3 operations.

- Add an opt-in Rust host provider for JSON, JSONC, and JSON5 analysis and source-preserving merge operations.

- Add an explicit Rust ast-merge-git JSON provider through the compiled host.

- Add an explicit Rust ast-crispr profile-report provider with Ruby-owned source projection.

- Add an explicit Rust ast-template session-report provider with Ruby-owned execution.

- Add explicit Rust-backed source-edit projection while keeping structural selection Ruby-owned.

- Add an opt-in Rust-backed ast-template plan report while keeping apply execution Ruby-owned.

- Add an opt-in Rust-backed Bash provider for top-level function merges.

- Add an explicitly registered typed ParserHost for the optional generated kernel integration, using Psych 5.5.x native facts while retaining Rust-owned YAML semantics and exact source bytes.

- Add Ast::Merge::StructuralEdit::BlankLineSupport, a shared blank-line invariant module covering trailing-separator preservation and junction blank-run capping for every structural splice and removal.

### Changed

- Require tree_sitter_language_pack 1.17.0 or later.

- Advertise ast-template Rust planning separately from Ruby-owned apply execution.

- Extend the opt-in Rust Bash provider to preserve top-level variable assignments.

- Correct the Rust Bash provider capability metadata to describe its top-level variable-assignment ownership.

- Extend the opt-in Rust Bash provider to preserve literal-title test_expect_success calls.

- markdown-merge: an unspecified (`:auto`) Markdown backend now prefers markly, then commonmarker, then kramdown, and uses kreuzberg-language-pack only as the last resort; optional backend gems are loaded markly first. The reported `available_markdown_backends` order is unchanged.

- Use the generated structuredmerge-core typed API for Rust profile reports and explicit source edits instead of the host-prototype gem, retaining Ruby structural selection and Hash result compatibility.

- Migrate the opt-in ast-template report and read-only planning adapter from the prototype facade to generated structuredmerge-core DTOs, retaining Ruby-owned template application.

- Migrate the explicit Rust TSLP backend from the host prototype to typed structuredmerge-core parsing, preserving native node flags and exact source bytes.

- Move the opt-in Rust JSON provider to structuredmerge-core typed operations, using Rust-owned diff classifications and native byte spans; retain complete portable core evidence and JSON Pointer owner identities without the prototype dependency.

- Migrate the opt-in Ruby Git JSON provider to typed structuredmerge-core operations, preserve canonical conflict/render evidence and Git write policies, and advertise only implemented operations through the shared provider contract.

- Migrate the opt-in Bash Rust provider from the prototype to typed structuredmerge-core operations, with Rust-owned analysis/diffs, current-preferred directional merge2, canonical conflicts, and source verification. Share family-aware transport projection with JSON and Git; native defaults remain unchanged.

- Migrate the opt-in Go Rust provider to typed structuredmerge-core operations with Rust-owned analysis/diffs, current-preferred source-preserving merge2, and canonical Go ownership-guard conflicts. Keep native Ruby defaults; document the intentional merge2 policy difference and test actual reordered declarations.

- Migrate opt-in rust.rust to typed structuredmerge-core operations without the host prototype; expose native identities and canonical guard evidence, with explicit current-preferred directional semantics and unchanged native defaults.

- Migrate opt-in rust.typescript and TSX to typed structuredmerge-core operations without the host prototype, retaining explicit grammar selection, native owner evidence and current-preferred directional semantics; native defaults remain unchanged.

- Replace prototype CI builds and publication switches with verified pre-publication structuredmerge-core artifacts for current, coverage, and dependency-HEAD jobs; verify installed payloads and retain per-gem test discovery.

- Replace obsolete prototype development switches with explicit typed-core source and registry switches in migrated consumers, and remove unused prototype dependencies from YAML, Markdown, and Kettle Jem.

- Require the independently packaged Psych provider to pass installed Ruby kernel gates before exporting the CI core artifact; retain evidence and clean disposable compiler output.

- Align typed Git integration coverage with source-backed absent-owner conflict review: write review markers with conflict status while preserving leave-ours and invalid-input behavior.

### Fixed

- Preserve native RBS semantics when the Rust TSLP fallback is selected.

- Route tree-sitter contract requests through the selected Rust TSLP fallback provider.

- Preserve public tree-sitter backend identity and syntax-error failures when using the Rust TSLP fallback.

- Propagate normalized Rust TSLP error nodes through TreeHaver and resolve public tree-sitter backend identities.

- Register TreeHaver Rust TSLP language hosts when the optional host registry is available.

- Wire the optional Rust host package into TypeScript merge development fallback bundles.

- Wire the optional Rust host package into YAML merge development fallback bundles.

- Wire the optional Rust host package into Bash merge development fallback bundles and preserve explicit parser-path failures.

- Wire the optional Rust host package into Markdown merge development fallback bundles.

- Make Rust host provider diff2 detect edits to unchanged declarations and preserve native owner identities.

- Correct Rust host merge2 transport ordering so incoming and current Ruby sources retain native winner semantics.

- Map Rust host diff2 results to native before/after presence and line-range records.

- Preserve Rust declaration kinds in the opt-in host provider analysis and diff contract.

- Expose conservative Rust-host merge3 support for one-sided top-level owner additions and deletions.

- Report both TypeScript and TSX dialects in the opt-in Rust host provider capability metadata.

- Calculate Rust host source-fragment line ranges with one-based start and end lines.

- Restore Rust host declaration line ranges to exclude terminating separator newlines.

- Require the release containing the Prism all-statements owner scope used by StructuredMerge templating.

- Markdown merging now deduplicates template link-reference definitions against destination labels.

- TreeHaver's TSLP backend now retries transient tree-sitter-language-pack grammar hot-load (on-demand download) failures up to a bounded budget instead of latching unavailability for the process lifetime, so one flaky grammar download no longer fails every later parse.

- TreeHaver's "No parser registered" errors now include the tree-sitter-language-pack unavailability reason, so a failed on-demand grammar download surfaces as an attributable download error instead of a misleading registration message.

- json-merge backend registration now only treats registration as complete when a JSON grammar actually registered, so a transient TSLP hot-load failure stays retryable instead of latching for the process lifetime.

- TreeHaver exposes prefetch_languages to pre-download and pre-load language-pack grammars through their hot-load API before parsing.
- Require conflict markers or a categorized conflict diagnostic before benchmark exit status 1 can count as a conflict; startup failures remain reliability errors.

- Accept established categorized conflict diagnostics without a separate code field while still rejecting empty diagnostics and unexplained exit-one failures.

- Pragmas (magic comments) are now merged by a dedicated resolver, `Prism::Merge::PragmaMerger`, instead of being handled as ordinary comments by the main node resolver. A magic comment is syntactically a comment but semantically a file-level directive, and the two axes of a merge resolve differently for it: whether it is KEPT is preference resolved exactly like any other content, governed by `preference`, `add_template_only_nodes`, and `remove_template_missing_nodes`, while its POSITION never follows merge placement rules, because Ruby honours a pragma only when it precedes the first statement, so the rendered block is pinned above the first statement and below any shebang. Modelling a pragma as a comment attached to a statement satisfied neither axis, so a pragma could be stranded below code and silently stop taking effect, and retention followed `preference` alone instead of the add/remove flags. Identity and position come from Prism's native `ParseResult#magic_comments`, so no comment text matching is involved. Only the five file-level pragma keys are in scope; block directives such as `# kettle-jem:freeze` and `# simplecov:disable` stay with the main resolver, because their position is meaningful and they legitimately appear mid-file.

- Templating no longer duplicates the `# frozen_string_literal: true` magic comment at the bottom of a generated file. When the destination was comment-only (a lone magic comment), the main resolver treated that pragma as an unmatched destination node and emitted it after the last template statement, producing a Rakefile with the pragma at both line 1 and line 188. The trailing copy is inert, because Ruby only honours a magic comment in the leading comment region, and it also confused later merges. The pragma now resolves in its own pass and is pinned to the header, so a comment-only destination cannot leak a duplicate at the end.

- Fix structural removal inventing blank lines. Deleting a line range no longer stacks the separators on either side of the removed owner into a double blank run, and no longer re-emits the removed owner's trailing separator as a leading blank when the removed range starts the file.

- kettle-jem: `rake docs` silently did nothing in standalone gems and monorepo subgems. A generated `docs/` directory makes Rake resolve the bare name `docs` as an implicit file task that is already up to date, so the command exited 0 without regenerating anything, and the only real task was `family:docs`, which loads solely at a monorepo root. Templated Rakefiles now declare a top-level `docs` task delegating to `yard` for those profiles.

## [7.1.9] - 2026-09-10

- TAG: [v7.1.9][7.1.9t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 73.06% documented

### Changed

- Make the family GitHub Actions pin task request major upgrades.

## [7.1.8] - 2026-09-07

- TAG: [v7.1.8][7.1.8t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 73.88% documented

### Added

- Raise the minimum supported `tree_sitter_language_pack` version to `1.16.2`,
  the first released TSLP version containing the Ruby platform-gem metadata fix.
- Add a repository-local benchmark report formatter that writes stable,
  idempotent Markdown tables from JSON reports or standard input.
- Add comprehensive `--help` output and usage examples to the repository-local
  benchmark launchers.
- Document all benchmark profiles and distinguish raw runs, aggregate reports,
  and performance evidence in the benchmark guide.
- Include benchmark selection mode, affected-path counts, neighbor counts, and
  selected case IDs in Markdown reports so profile differences are visible.
- Render configured competitor coverage and outcome summaries in competitive
  Markdown reports, and document that competitor executables must be supplied
  explicitly.
- Expose the existing Git competitor adapter through `--git` so local
  competitive runs can compare against the Git executable selected by PATH
  without requiring the currently broken Mergiraf build.
- Include competitor reported versions, executable paths, and binary digests in
  the Markdown competitive report for reproducibility.
- Make the repository-local benchmark launcher use the canonical reviewed sibling corpus by default while retaining explicit corpus selection.
- Add a repository-local benchmark launcher that forces all cold workers to use the current StructuredMerge monorepo providers.
- Preserve structured provider diagnostics in merge2 benchmark results so installed-stack and local-provider mismatches identify the actual unavailable provider.
- Make YAML recursive resolution handle normalized `MappingEntry` nodes without assuming parser-wrapper predicates are present, restoring Psych provider conformance.
- Make the local benchmark runner fail closed for non-Ruby corpus providers by recording them as unsupported coverage, support independently owned nested Markdown leaf sections while preserving ancestor framing, and compose independent direct-method edits inside Prism Ruby owners.
- Add the generic `ruby.ruby` workflow provider over the Ruby substrate, accepting TreeHaver tree-sitter runtimes while keeping Prism as a distinct native backend provider.
- Record the Ruby golden-master adapter identity, source revision and dirty state, executable digest, complete benchmark configuration, requested merge and parser providers, and allowlisted runtime environment in every local benchmark run and aggregate report.
- Add a binary-safe, persistent JSONL benchmark adapter and performance-only run mode that measures many Ruby golden-master operations in one process without changing correctness classification.
- Accept versioned adapter descriptors for cross-runtime benchmark runs, recording the candidate source state, executable digest, runtime environment, actual merge/parser providers, and declared support without mislabeling the candidate or treating out-of-scope neighbor cases as errors.
- Add bounded process-level parallelism for independent cold benchmark cases with deterministic result ordering and explicit worker-process evidence.
- Add explicit full-corpus `nightly` and competitor-enabled `competitive` benchmark profiles, and reject competitor sweeps from ordinary correctness profiles.
- Separate benchmark process-spawn, first-request startup/loading, adapter execution, JSONL/IPC harness overhead, and warm round-trip timing evidence.
- Add shared RSpec support for deterministic TreeHaver/provider contract snapshots, namespaced native-extension evidence, and serialization differential replay.
- Add provider-owned Prism, Psych, RBS, and Markly snapshot extensions, and share one native RBS semantic projection between merge verification and contract evidence.
- Add a clean-producer, one-process-per-replay capture driver for the seven representative Ruby golden-master provider snapshot targets.
- Record workflow package identity and complete request/result transport evidence in provider snapshot differential replays.
- Return unbalanced Ruby block directives as structured Prism provider parse failures instead of leaking exceptions.
- Move source-preserving YAML provider mechanics into `yaml-merge`, add its TSLP workflow provider, and make `psych-merge` supply only its native parser projection.
- Retain provider-owned native Psych AST extensions in production analysis results so coarse Alef workflow hosts can forward them without reparsing or flattening the native tree.
- Let cross-runtime benchmark descriptors declare operation and dialect support plus merge-provider identity per format family, avoiding false support claims from Cartesian-product capability lists.
- Load `ast-merge-git`'s optional benchmark providers from `STRUCTUREDMERGE_DEV` during local development so benchmarks exercise the current monorepo providers.
- Reuse YAML's recursive AST resolver in its workflow provider so nested template-only mapping leaves merge without sacrificing destination values or source-line provenance.
- Route structurally rich TOML `merge2` provider requests through the existing TreeHaver-backed TOML substrate merger, sharing table and dotted-key behavior across TSLP, Citrus, and Parslet providers.
- Add the reviewed nested-table TOML `merge2` sentinel to local benchmark profiles and recognize TOML provider identity in cross-runtime benchmark evidence.
- Promote the shared Ruby class/method `merge2` fixture into the local benchmark corpus and recognize the Rust Ruby substrate as a cross-runtime candidate.
- Promote source-preserving Markdown heading-section `merge2` into the mandatory benchmark profile and recognize the Rust Markdown substrate as a cross-runtime candidate.
- Promote source-preserving TypeScript independent-function `merge3` into the mandatory benchmark profile and map both Ruby and Rust TypeScript provider paths to affected-case selection.
- Promote source-preserving Go independent-function `merge3` into the mandatory benchmark profile and map both Ruby and Rust Go provider paths to affected-case selection.
- Promote source-preserving Rust independent-function `merge3` into the mandatory benchmark profile and map both Ruby and Rust-language provider paths to affected-case selection.
- Promote source-preserving Bash independent-function `merge3` into the mandatory benchmark profile and map both Ruby and Rust Bash provider paths to affected-case selection.
- Add a reviewed Python `merge3` gold case for the explicitly limited Rust
  generic TSLP provider, including deterministic changed-path selection without
  claiming a Ruby Python provider or adding it to the mandatory GM profile.
- Validate the expanded reviewed-history corpus, including pinned Alef Rust
  source and Markdown conflict resolutions, a clean JSON schema merge, and
  reviewed Cargo TOML, Kubernetes Go/YAML, and RBS histories.
- Record the Git baseline executable path, version, and digest in benchmark
  environment provenance.
- Add an opt-in competitive Git merge-file adapter with pinned corpus
  provenance and the same strict version and digest checks as other tools.
- Add per-competitor supported and eligible case counts with explicit coverage
  ratios so comparative outcomes are not read without their denominators.
- Add preservation-only line and lexeme agreement details to benchmark results;
  these metrics do not affect merge correctness or safety gates.

### Fixed

- Align generated modular development Gemfiles with the `nomono` 1.1.5
  bootstrap requirement used by the owning Gemfiles.
- Let TreeHaver's TSLP adapter parse valid UTF-8 filesystem bytes whose Ruby
  string is binary-labelled, without transcoding bytes or accepting invalid
  UTF-8 as text.
- Preserve destination-customized Markdown heading sections during provider `merge2`, insert parser-proven incoming-only sections according to shared ordering constraints, and reuse this source-preserving behavior across TSLP, Markly, Commonmarker, and Kramdown providers.
- Let the RBS workflow provider honor explicit native RBS or TSLP TreeHaver selection, including the canonical `kreuzberg-language-pack` selector, across analysis, diff, and two- or three-way merge operations; route two-way operations through the RBS substrate so destination customizations survive; and reject TSLP's embedded inline-RBS parse mode for document merges.
- Normalize object and hash tree-sitter points in shared line-range mechanics, and let RBS wrappers reuse that contract so TSLP merges do not fail on point shape.
- Preserve shared layout-owned leading blank lines before template-only Prism Ruby nodes that have no leading comments.
- Accept shared snake_case diagnostics from non-Ruby benchmark adapters so expected parser rejections are classified as successful fail-closed outcomes.
- Compare YAML `diff2` entries by semantic value and parser attributes rather than owned source fragments, so mapping order and formatting changes do not become semantic edits.
- Normalize Citrus TOML pair ranges to their parsed value extent so comments following arrays are not emitted both as pair content and as shared owned comments.

- Pin released StructuredMerge fixtures v7.1.8 for provider validation and benchmark profiles.

- Run the Git benchmark competitor probe through a shell so CI can resolve the Git executable.

- Make the default bup task commit CI-usable lockfiles against local StructuredMerge monorepo siblings while reserving deps-local for non-committing integration with unreleased Kettle sources.

- Keep the root orchestration bundle on released tooling while passing local dependency overrides only to member bundle updates, preventing deps-local from polluting the root lockfile.

- Run the default bupb task against local StructuredMerge siblings, matching the normal bup workflow.

## [7.1.7] - 2026-09-01

- TAG: [v7.1.7][7.1.7t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 73.88% documented

### Added

- Add executable `merge2` benchmark support through the shared provider contract, paired with an explicit naive template-overwrite baseline.

### Fixed

- Preserve destination blank-line gaps before retained matched and destination-only JSON object members, preventing whitespace churn during repeated templating.

- Report benchmark semantic correctness, source preservation, and expected parse rejections independently, and enforce source preservation as a hard gate.

- Pin released StructuredMerge fixtures v7.1.6 so CI validates the benchmark contracts exercised by the family suite.

## [7.1.6] - 2026-08-31

- TAG: [v7.1.6][7.1.6t]
- COVERAGE: 0.00% -- 0/0 lines in 0 files
- BRANCH COVERAGE: 0.00% -- 0/0 branches in 0 files
- 73.88% documented

### Changed

- Run one aggregate CI family suite for coordinated releases and skip redundant CI jobs for subsequent marked member release commits.

- [kc] kettle-jem/template: updated 1730 project files:
  - code and tests (86)
  - configuration (52)
  - dependencies (639)
  - documentation (39)
  - other (533)
  - workflows (381)

### Fixed

- Preserve GitHub workflow mappings without Ruby or appraisal keys while pruning unsupported matrix entries and projecting framework matrix environment values.

- Make transfer changelog parsing safe under threaded template execution and document intentional bounded worker threads for linting.

## [7.1.5] - 2026-08-30

- TAG: [v7.1.5][7.1.5t]
- COVERAGE: 47.32% -- 1582/3343 lines in 37 files
- BRANCH COVERAGE: 13.67% -- 188/1375 branches in 37 files
- 73.88% documented

### Changed

- Family lint now runs RuboCop Gradual read-only; use the explicit lint-fix task for intentional autocorrection.

- [kc] kettle-jem/template: updated 2592 project files:
  - code and tests (222)
  - dependencies (2316)
  - other (54)

## [7.1.4] - 2026-08-24

- TAG: [v7.1.4][7.1.4t]
- COVERAGE: 76.30% -- 351/460 lines in 3 files
- BRANCH COVERAGE: 61.70% -- 116/188 branches in 3 files
- 10.77% documented

### Added

- Local paired benchmarks now execute deterministic JSON and JSONC metamorphic no-semantic-edit probes against Git textual diff and selected StructuredMerge provider diff2 adapters.

- Local paired benchmarks can execute an explicitly pinned Mergiraf binary, record source and binary provenance, report unsupported coverage separately, and isolate competitor safety findings from the StructuredMerge candidate gate.

- Run the affected-capability StructuredMerge dev benchmark in Ruby family CI, retain its non-scalar report artifact, and gate only deterministic candidate safety.

### Changed

- Bash merge providers now recognize AST-proven literal-title test_expect_success owners while retaining full-file conflicts for test membership changes until insertion order can be preserved safely.

- [kc] kettle-jem/prepare: updated 1231 project files:
  - code and tests (29)
  - dependencies (1202)

- [kc] kettle-jem/template: updated 293 project files:
  - code and tests (232)
  - dependencies (30)
  - documentation (2)
  - other (29)

### Fixed

- Run every Ruby gem suite when the pinned StructuredMerge fixture release changes.

- Fix ast-merge-git integration test bundles so isolated Git-driver subprocesses resolve every StructuredMerge provider.

- Keep local StructuredMerge dependencies available to aggregate release coverage.

- Enable the complete local templating graph during aggregate release coverage.

- Keep runtime dependency release waves ordered so dependents resolve just-published sibling gems.

- Restore Ruby parser layering: ruby-merge remains the Tree-sitter-backed language layer, while prism-merge alone provides the native Prism provider and depends on ruby-merge; Tree-sitter capability gaps remain explicitly pending or unsupported.

## [7.1.3] - 2026-08-11

- TAG: [v7.1.3][7.1.3t]
- 100.00% documented

### Fixed

- Fix a stale README link in the contributing guidance.

## [7.1.2] - 2026-08-11

- TAG: [v7.1.2][7.1.2t]
- COVERAGE: 47.32% -- 1582/3343 lines in 37 files
- BRANCH COVERAGE: 13.75% -- 189/1375 branches in 37 files
- 73.88% documented

### Added

- Add a uniform merge-provider registry and dispatch contract for analyze, diff2, merge2, and base-aware merge3 operations.

- Add universal source render plans for exact revision fragments, explicit synthesis, localized conflicts, and line provenance.

- Add renderer-independent, base-aware JSON-family three-way semantic decisions and conflict classifications.

- Add an explicit json-merge provider for portable analyze, diff2, merge2, and base-aware merge3 dispatch across JSON, JSONC, and JSON5.

- Localize JSON-family three-way conflicts to structural owner lines when possible, with semantically verified synthesized context and explicit fallback provenance.

- Add executable provider conformance for advertised operations, request roles, parse diagnostics, adversarial base participation, source provenance, reparsing, and selector rejection.

- Add a coarse base-aware plain-text provider with exact-revision output, whole-document conflicts, shared conformance, and installed Git-driver coverage.

- Add safety-first base-aware providers for opaque binary and ZIP documents, including exact byte preservation, marker-free conflict reporting, ZIP input validation, and installed Git-driver coverage.

- Add a genuinely base-aware Prism Ruby provider with exact top-level owner fragments, conservative localized conflicts, semantic reparse verification, shared conformance, and installed Git-driver coverage.

- Add a source-preserving, base-aware dotenv provider with exact assignment composites, conservative ambiguity handling, localized conflicts, Git-driver coverage, and smorg-rb routing.

- Add a genuinely base-aware Psych YAML provider with source-preserving top-level mapping merges and conservative conflict handling.

- Add the ruby.yaml source-preserving workflow provider, delegate it to the Psych backend, and route smorg-rb YAML merges through it.

- Add the ruby.ruby workflow provider over ruby.ruby.prism and route smorg-rb Ruby merge3 operations through it with delegated backend provenance.

- Add the source-preserving ruby.toml.citrus backend provider with base-aware root-key merges and conservative structural conflicts.

- Add the source-preserving ruby.toml.parslet backend provider on the shared TOML provider base, with conservative parser limitation diagnostics and cross-backend parity coverage.

- Add the source-preserving ruby.toml workflow provider on kreuzberg-language-pack, route smorg-rb TOML merges through it, and promote its tested selector.

- Add the source-preserving ruby.rbs workflow provider with native RBS declaration analysis, conservative base-aware merges, exact source provenance, smorg-rb routing, and installed Git-driver coverage.

- Add the source-preserving ruby.go workflow provider with native Go AST ownership, conservative base-aware merges, exact source provenance, smorg-rb routing, and installed Git-driver coverage.

- Add and promote the ruby.typescript source-preserving provider for TypeScript/TSX, including smorg-rb and real Git-driver routing.

- Add and promote the ruby.rust source-preserving provider for Rust, including native AST ownership, promoted merge3 fixtures, smorg-rb routing, and real Git-driver coverage.

- Promote the ruby.bash provider with conservative native TreeHaver ownership, base-aware merges, and Git/smorg-rb routing.

- Implement the source-preserving, base-aware ruby.html provider and wire HTML Git/smorg dispatch.

- Add source-preserving Markdown workflow and Commonmarker, Kramdown, and Markly backend providers with base-aware three-way merge and Git-driver dispatch.

- Add a review-first, pinned Git-history corpus runner for installed ast-merge-git versus Git text-merge baselines, with deterministic raw evidence and claim-eligibility guards.

- Add an offline portable benchmark contract consumer and conformance gate with deterministic safety-focused summaries.

- Add an offline micro/dev paired benchmark runner and reviewed CC0 curated corpus contract with non-compensable false-auto-merge gating.

- Add reviewed real-history corpus execution with provider-backed equivalence, seven-outcome classification, and safely reaped timeouts.

- Support conservative TypeScript top-level named call ownership with literal string identities, including real test-suite conflict histories.

### Changed

- Release kettle-jem independently from the StructuredMerge lock-step family.

- Refactor ast-merge-git into a format-neutral provider adapter with explicit conflict-write policy, stable Git exit codes, and no runtime dependency on json-merge.

- Include kettle-jem in the structuredmerge-ruby family release graph after its structured merge dependencies and before smorg-rb.

### Fixed

- Route smorg-rb JSON, JSONC, and JSON5 merge-driver operations through the base-aware json-merge provider and preserve provider conflicts, fallbacks, verification, and metadata in reports.

- Route smorg-rb plain-text merge-driver operations through the base-aware text provider instead of a two-way merge that ignored the ancestor.

- Route smorg-rb Ruby merge-driver operations through the base-aware Prism provider and advertise the tested Ruby selector in generated attributes.

- Allow smorg-rb to use independent kettle-jem patch releases within the 7.1 series.

- Isolate nested Git-driver Bundler commands from the family test bundle.

- Make corpus timeout regression coverage deterministic under parallel execution.

- Remove the stale code coverage fragment link from tree_haver's README.

- Decouple member release bundles from the unpublished kettle-changelog during shared-family bootstrap releases.

## [7.1.1] - 2026-08-08

- TAG: [v7.1.1][7.1.1t]
- COVERAGE: 80.36% -- 397/494 lines in 3 files
- BRANCH COVERAGE: 62.39% -- 136/218 branches in 3 files
- 10.53% documented

### Changed

- Expose separate family-root test and lint tasks in mise configuration.

- Add a family-root mise task for refreshing member bundles against local sibling dependencies.

- Run the local family bup task without committing development-only path lockfiles.

- Add a wave-aware family release task that switches selected sibling dependencies from local paths to released gems as waves complete.

- Pin each release to a versioned StructuredMerge fixtures release and validate the paired fixture SHA before tests.

### Fixed

- Refresh the RuboCop Gradual baseline after template-driven source and configuration changes.

- Apply safe RuboCop autocorrections in ast-merge source and specs.

- Exclude source-shaped conformance fixture lines from generic line-length lint while retaining the remaining fixture lint checks.

- Restore module-level debug timing used by cross-language template parsing.

- Restore the full templated Rakefile scaffold for this monorepo subgem.

- Run family-root test and check tasks through kettle-family so each member uses its own bundle and test environment.

- Allow freeze-marker test registrations to use the intentionally mutable marker registry.

- Correct Ruby hash-rocket string key projection and reconcile equivalent nested and qualified namespace declarations.

- Repair JSON structural statement enumeration and Plain text exact/refined matching.

- Implement Ruby namespace-form declaration matching for equivalent qualified and nested declarations.

- Align Bash and RBS spec helpers with TreeHaver registry-driven backend availability tags.

- Register Bash grammar availability through TreeHaver so backend-tagged specs skip unavailable parser environments.

- Load merge providers before configuring shared backend availability filters across the family spec harnesses.

- Expose Bash analysis nodes through the statements API so parsed structures reach merge consumers.

- Reapply TreeHaver backend filters after late provider registration during shared spec discovery.

- Reapply backend availability filters after aggregate spec harness registration.

- Skip RBS backend examples when the selected parser backend is not registered.

- Register parser-backed merge gems before aggregate spec filters and preserve TOML root-level owners during analysis.

- Re-register YAML and TOML grammars after backend cache resets in parallel test workers.

- Honor false capability-check results when configuring backend availability tags.

- Report template application writes only for files actually created or updated, including unchanged and blocked reapplications.

- Keep aggregate RSpec dependency tags aligned with late parser-provider registration and backend availability.

- Restore per-member commits for family bundle refreshes so valid lockfile updates are recorded.

- Separate local non-committing bundle refreshes from release-mode bundle updates that validate and commit publishable lockfiles.

- Keep release-mode bundle refreshes independent of the released templating dependency set.

- Restore the release-profile template files and remove the legacy workflow from html-merge.

- Restore the Code Coverage section in html-merge README so its local anchor is valid.

- Declare the released adapter gems required by ast-template's default adapter registry test suite.

- Load ast-template's adapter dependencies explicitly in the fixture spec harness.

- Skip unresolved contrib.rocks template image placeholders during release validation.

- Preserve kettle-jem template tokens during release Markdown image URL normalization.

## [7.1.0] - 2026-08-07

- TAG: [v7.1.0][7.1.0t]
- COVERAGE: 47.23% -- 1579/3343 lines in 37 files
- BRANCH COVERAGE: 13.61% -- 188/1381 branches in 37 files
- 73.97% documented

### Added

- `ast-crispr` now provides `Ast::Crispr::DeleteBatch` for deleting matches from
  multiple structural selectors through one parsed document context.
- `zip-merge` now registers a Kaitai-backed `TreeHaver.parser_for(:zip)` path
  for ZIP inventory analysis.
- `plain-merge` now registers `TreeHaver.parser_for(:text)` and
  `TreeHaver.parser_for(:plain)` line-backed parser paths for normalized text
  block analysis.
- `dotenv-merge` now registers `TreeHaver.parser_for(:dotenv)` and
  `TreeHaver.parser_for(:env)` line-backed parser paths built on the
  `plain-merge` line substrate.
- `zip-merge` now depends on `binary-merge` for shared Kaitai/binary-family
  report and diagnostic construction.
- Added `html-merge` as a StructuredMerge Ruby family member with TreeHaver
  HTML parsing, feature profile reporting, and an initial ast-crispr-backed HTML
  structural edit adapter.
- TreeHaver RSpec dependency tags now support parser capability checks, and
  `ruby-merge` exposes TSLP Ruby capability tags for import records, top-level
  call records, and namespace-form equivalence.
- `kettle-jem` benchmark results now include README timing breakdowns for both
  the baseline and fastest non-baseline variant.

- json-merge now supports JSON5 parsing and structural merging.

- JSON5 files and fenced code blocks are routed through json-merge.

- kettle-jem recognizes and structurally merges JSON5 template files.

### Changed

- StructuredMerge Ruby gemspec manifests now exclude repository-only files from
  release packages, including local signing certificates, governance documents,
  recursive signatures, and `extra_rdoc_files`.
- `kettle-jem` monorepo subgem package profiles now merge gemspec template
  updates instead of preserving stale generated package manifests.
- Documented the StructuredMerge Ruby merge-gem family model, including
  substrate/provider behavior sharing and the requirement that partial document
  insertion, replacement, and removal flow through `ast-crispr` instead of
  parser-specific object round-trips.
- Clarified that `zip-merge` is a Kaitai-family binary AST integration and
  should not be categorized with byte or line oriented merge gems.
- Clarified that `binary-merge` is the Kaitai/binary-family substrate for
  concrete schema parser gems such as `zip-merge`.
- The `smorg-rb` executable now supports `-v` / `--version` and prints a
  standard startup header on normal runs.
- `kettle-jem` now migrates existing SimpleCov bootstrap files for packaged
  monorepo subgems even when the selected template profile does not otherwise
  manage per-gem harness files.
- `kettle-jem` RuboCop guidance now treats `.rubocop_gradual.lock` as a work
  list rather than a baseline, and documents explicit config and inline
  exceptions for intentional style deviations.
- Current CI now detects changed monorepo gems and runs each changed gem's own
  `kettle-test` suite instead of installing the root aggregate bundle.
- The monorepo root Gemfile now includes the same development tooling stack used
  by templated gem Gemfiles, so aggregate release coverage runs can load and
  collate SimpleCov output.
- The monorepo root spec configuration now excludes member `spec/tmp` fixture
  trees, preventing generated destination project specs from being loaded during
  aggregate release coverage runs.
- `kettle-jem` templating now defaults no-option runs to classified thread
  planning and file work with half of the available CPU cores.
- `kettle-jem` Ractor-backed file work now batches file units by worker count
  instead of spawning one Ractor per file.
- `kettle-jem` README processing now reuses structural owner scans and batches
  several Markdown deletions to reduce repeated parser passes.
- `kettle-jem` main Gemfile templating now removes repeated direct sibling
  execution blocks left behind by older `nomono` bootstrap output while applying
  the simplified `require "nomono/bundler"` loader.
- `html-merge` now follows the shared root changelog used by the other
  monorepo `*-merge` gems instead of carrying a member-local changelog.
- `smorg-rb` diff-driver output now appends a unified review hunk with exact
  removed and added source text after the semantic structured-diff summary.
- Retemplated generated project metadata, support documentation, CI workflows,
  binstubs, and development dependency floors across the StructuredMerge Ruby
  gem family with `kettle-jem` v7.0.0.
- StructuredMerge Ruby now configures `kettle-family` for its root changelog,
  release readiness, release env, and family changelog phase instead of relying
  on bespoke workspace scripts.
- `kettle-jem` gem templates now require `kettle-dev` 2.0.8 or newer.
- `ast-merge` now requires `token-resolver` 2.0.1 or newer.
- `ast-merge` now provides shared comment/layout emission helpers for root
  boundary text, leading segments, retained blank lines, and equivalent-region
  ownership checks, and RBS, Bash, dotenv, and Psych merges now use that common
  path where their semantics are format-neutral. Those helpers reuse shared
  line-range normalization instead of duplicating owner location handling.
- RBS, Bash, and dotenv removal-mode comment promotion now uses the shared
  `ast-merge` removed-owner preservation path for leading segments, trailing
  regions, and fallback layout gaps.
- `ast-merge` now provides shared source-region report helpers for comment-block
  attachment and blank interstitial ownership, and `ruby-merge` uses those
  helpers for its Ruby fixture/report APIs instead of carrying local copies of
  format-neutral ownership mechanics. The shared helpers now also cover
  interstitial region construction, public owner projection, source spans,
  source content slices, and attached leading comment regions.
- `kettle-jem` benchmark runs now support `--only` and
  `KETTLE_JEM_BENCHMARK_ONLY` selectors so combined worker variants can be
  measured without also running planning-only and file-only split variants.
- Root architecture specs now guard merge emission files against new ad hoc
  comment or blank-line ownership scans, keeping the remaining cleanup debt
  explicit while shared ast-merge attachment and layout helpers are adopted.
- Development Gemfiles for gems that use `tree_sitter_language_pack` now require
  the released `1.16.2` minimum containing the Ruby ABI platform-gem fix.
- Structured merge gems now fail closed when no registered TreeHaver backend is
  available instead of falling back to direct parser-library paths outside the
  TreeHaver and ast-merge stack.
- `TreeHaver.parser_for` now accepts backend-type and contract constraints so
  substrate gems can request normalized tree-sitter semantics without being
  hijacked by parser-specific provider gems registered for the same language.
- `yaml-merge` now routes merge emission through TreeHaver/TSLP-backed AST
  owners and ast-merge result mechanics instead of canonicalizing merged YAML
  through Ruby object rendering.

- Replace legacy byebug-named Gemfile dependencies with debug during templating.

### Removed

- Removed the bespoke StructuredMerge Ruby family workflow scripts and migrated
  generated family Rake tasks to `kettle-family`.

### Fixed

- `kettle-jem` bootstrap commits now stage with `git add -A -- .` from the
  project root instead of repository-global `git add -A`, preventing monorepo
  member bootstrap commits from sweeping unrelated sibling changes.
- StructuredMerge Ruby's aggregate release test bundle now includes
  `html-merge`, preventing root release checks from failing to load HTML merge
  specs.
- `kettle-jem` gemspec packaging now enumerates package files relative to the
  gemspec directory, so release packaging specs see shipped template assets even
  when the gemspec is loaded from the monorepo root.
- `kettle-jem` no longer packages local gem signing certificates, while
  configured extra package-file globs remain relative to the gemspec directory.
- TOML array-of-table fixture specs now assert that the losing template driver
  description is absent instead of rejecting the retained destination driver
  name they also require.
- `prism-merge` now preserves template-owned trailing comment lines attached to
  matched Ruby statements, including comments adjacent to generated `require`
  calls during template merges.
- `kettle-jem` local Gemfile templating now removes obsolete nomono activation
  ceremony from existing destination files while retaining the simple
  `require "nomono/bundler"` loader.
- `kettle-jem` bootstrap commits can now be serialized by monorepo family
  templating, preventing concurrent member template jobs from racing while
  updating the shared `HEAD`.
- TreeHaver now smoke-tests `tree_sitter_language_pack` parser execution for the
  requested language before registering the TSLP backend, so broken native gem
  artifacts fail closed with a useful reason instead of surfacing parser
  self-conversion `TypeError`s during JSON merges.
- `json-merge` file analysis now registers its TreeHaver JSON backend before
  direct parsing, preventing templating from failing with `No parser registered
  for json` when JSON smart merges instantiate file analysis directly.
- RBS recursive member merges no longer duplicate destination-owned comments
  before matched nested declarations across repeated templating runs.
- RBS merges now preserve retained declaration and nested member blank-line
  gaps, preventing templating from compacting existing `.rbs` whitespace.
- Bash merges now preserve floating first-owner and removed-node comment gaps,
  and avoid duplicating a comment block that was already promoted from a removed
  destination-only node.
- Bash and RBS removal-mode merges no longer duplicate a blank gap when a
  removed destination-only owner preserves the same gap later seen as a retained
  matched owner's leading gap.
- Bash, dotenv, and RBS merges now share a retained blank-gap compliance
  contract and preserve destination-owned blank gaps between retained matched
  owners, including template-preferred matched output.
- RBS recursive member merges now use a shared retained blank-gap contract and
  preserve destination-owned nested member separators when template-preferred
  member bodies are emitted.
- TOML template-preferred merges now preserve destination-owned retained blank
  gaps for matched top-level keys and keys inside matched tables.
- JSON template-preferred merges now preserve destination-owned retained blank
  gaps for matched top-level and nested object pairs.
- Ruby merges now preserve destination-owned retained blank gaps between matched
  top-level declarations when emitting TSLP-backed merge results.
- YAML merges now preserve comments, blank lines, anchors, aliases,
  multi-document separators, and scalar spelling for the shared formatting
  preservation fixture while retaining destination-owned sequence values.
- Markdown backend feature fixtures now account for optional provider backends
  that are only available after their provider gems register concrete TreeHaver
  integrations in the current process.
- Ast-merge changed-gem CI no longer times out or fails when exercising
  isolated fixture integrations that require Prism-backed Ruby merging.
- TreeHaver's Prism parser backend no longer depends on the removed upstream
  `Prism.available?` API, allowing Prism 1.9+ to parse during templating.
- Changed-gem CI suites now pass in isolated gem bundles by loading required
  adapter gems explicitly, avoiding Ruby 4 `Pathname#find` assumptions, and
  keeping Prism merge tests on the local TreeHaver capability registry.
- Ruby merges now fail closed for TSLP-backed namespace-form equivalence gaps
  instead of duplicating alternate namespace declarations, while preserving
  template-only direct methods during scoped intra-owner declaration merges.
- TreeHaver now normalizes nested object fields from tree-sitter-language-pack
  process results, including span objects, before building parser analysis.
- `bash-merge` now routes explicit `parser_path:` overrides through scoped
  TreeHaver language registration instead of passing parser library paths
  directly to parser construction.

- Byte-offset rewrites in `kettle-jem` and `prism-merge` now splice source with
  byte-aware slicing so non-ASCII content before an edited AST node does not
  corrupt Ruby output.
- Current CI now aligns the root Gemfile dependency floors with local path
  gemspec floors and uses an explicit setup-ruby Bundler cache version to avoid
  stale bundle restores after dependency floor changes.
- Root aggregate RSpec runs now load subgem support helpers consistently and
  skip Bash parser-dependent examples when no native TreeHaver Bash parser is
  available.
- Current CI now runs the root aggregate RSpec suite with progress output to
  avoid excessive documentation-format logs.
- Current CI bounds the root aggregate RSpec command so long-running shutdown
  or parser hangs produce actionable failure logs instead of indefinite jobs.
- `kettle-jem` JRuby 9.4 workflow templates now install RubyGems 3.6.9 and
  Bundler 2.6.9 instead of using the default JRuby toolchain.
- Local template stack reinstalls now uninstall the selected StructuredMerge Ruby
  gems before reinstalling them, and no longer install sibling `kettle-dev` or
  `galtzo-floss` gems by default.
- Ruby merges now place template-only top-level nodes at their template anchor by
  default instead of appending them to the destination tail.
- Ruby merges now defer template-only top-level groups behind later destination
  matches and skip crossed duplicate require aliases, preventing library
  requires from moving ahead of coverage bootstrap code.
- Shared layout handling now prunes blank-line gaps owned by removed or skipped
  nodes, so semantic Ruby merges do not leave duplicate interstitial blank lines
  after de-duplicating requires.
- `ast-merge` now declares its runtime `token-resolver` dependency explicitly.
- `tree_haver` now passes string language names to ruby_tree_sitter when loading
  MRI backend grammars, fixing Ruby 4 parser setup for local shared-library
  grammars.
- `json-merge` now accepts devcontainer-style JSONC files with comments and
  trailing commas through its synthetic parser fallback.
- `prism-merge` now treats empty Ruby block bodies as non-mergeable instead of
  raising during recursive merge policy checks.
- `kettle-jem` now normalizes GitHub Actions pins for all existing workflow
  files after templating, including workflows outside the active recipe set.
- `kettle-jem install` now completes raw `bundle gem` skeleton bootstrap by
  generating the modular Gemfiles required by the generated Gemfile before
  running setup, and skips RuboCop Gradual autocorrect when the destination does
  not define that task.

- TreeHaver normalizes JSON5 parser node names for portable JSON dialect consumers.

- json-merge supports JSONC comments and trailing commas while rejecting JSON5-only syntax.

- kettle-jem preserves explicit version_gem template dependencies and avoids introducing missing version requires.

- kettle-jem emits valid whitespace-free empty values for optional configuration tokens.

- kettle-jem loads runtime dependencies before generated version namespaces.

- kettle-jem preserves class-based outer namespaces in generated version files.

- kettle-jem preserves host token placeholders during configuration normalization.

- Prevent Ruby merges from duplicating identical leading comments when template and destination already contain the same comment.

- Version bootstrap repairs remove stale package-name requires when the discovered Ruby entrypoint uses a different require path.

- Restore VERSION loading through the public ast/merge entrypoint.

- Restore version constants through public namespace entrypoints across the merge gems.

- Restore version loading for AST Crispr adapter entrypoints.

- Make the TreeHaver documentation examples pass YARD lint.

- Ensure monorepo subgems receive JSON coverage formatter settings in mise.toml.

- Synchronize the RuboCop Gradual baseline with the parser implementation so releases pass lint validation.

- Updated monorepo CI templating bootstraps to install nomono 1.1.4, matching the generated Gemfile requirement.

- Installed the nomono templating bootstrap inside Bundler's isolated path so CI can load nomono/bundler.

- Use setup-ruby-flash pre-bundle gem support for the monorepo nomono bootstrap instead of pinning a CI install path or version.

- Point setup-ruby-flash at each monorepo gem before installing pre-bundle templating gems.

- Keep setup-ruby-flash preinstalled templating gems visible during monorepo Bundler evaluation.

## [7.0.0] - 2026-05-05

- TAG: [v7.0.0][7.0.0t]

### Added

- Released the initial StructuredMerge Ruby gem set at version 7.0.0.
- Published the parser-backed merge gems and kettle-jem templating tool from this monorepo.

[Unreleased]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.1.0...HEAD
[8.1.0]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.6...v8.1.0
[8.1.0t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.1.0
[8.0.6]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.5...v8.0.6
[8.0.6t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.6
[8.0.5]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.4...v8.0.5
[8.0.5t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.5
[8.0.4]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.3...v8.0.4
[8.0.4t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.4
[8.0.3]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.2...v8.0.3
[8.0.3t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.3
[8.0.2]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.1...v8.0.2
[8.0.2t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.2
[8.0.1]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v8.0.0...v8.0.1
[8.0.1t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.1
[8.0.0]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.22...v8.0.0
[8.0.0t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v8.0.0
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
[7.1.10]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.9...v7.1.10
[7.1.10t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.10
[7.1.9]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.8...v7.1.9
[7.1.9t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.9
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
[7.1.1]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.1.0...v7.1.1
[7.1.1t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.1
[7.1.0]: https://github.com/structuredmerge/structuredmerge-ruby/compare/v7.0.0...v7.1.0
[7.1.0t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.1.0
[7.0.0]: https://github.com/structuredmerge/structuredmerge-ruby/compare/0aae485e7ca20583b73f8c146f467a64e526ca41...v7.0.0
[7.0.0t]: https://github.com/structuredmerge/structuredmerge-ruby/releases/tag/v7.0.0
