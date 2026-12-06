# Repository guidance

## TSLP specs on Ruby head

Tree-sitter Language Pack (TSLP) uses native gems with a released Ruby ABI. Ruby head is permanently unsupported by that policy. Every spec that would invoke a TSLP-backed grammar must skip on Ruby head with:

```ruby
skip_for(engine: "ruby", versions: "head", reason: "Ruby head is permanently unsupported by tree_sitter_language_pack's released-ABI-only native gem policy")
```

Apply this to every TSLP-backed grammar and backend across the entire StructuredMerge Ruby family, including specs that select TSLP indirectly through a provider's default backend.

The `kreuzberg-language-pack` backend is an alias for TSLP and follows this same rule.

## Local setup (bundler in a gem under `gems/`)

Sibling gems and `structuredmerge-core` are not on the registry at matching versions, so `bundle install` fails unless they are wired as local paths. Set both variables first:

```sh
export STRUCTUREDMERGE_DEV=/path/to/ruby/gems            # this repo's gems/ directory
git clone --depth 1 https://github.com/structuredmerge/structuredmerge.git /path/to/core
export STRUCTUREDMERGE_CORE_DEV=/path/to/core            # contains packages/ruby
cd gems/<gem> && gem install nomono && bundle install && bundle exec rspec
```

- Keep both checkouts current before testing: `git pull` on this repo and on the core clone (`git status` clean, no stray edits).
- Ruby version comes from `mise.toml` (`mise install`, then `mise trust`).
- `STRUCTUREDMERGE_CORE_DEV` is resolved relative to `$HOME` unless absolute.
- `bundle install` rewrites `Gemfile.lock`; do not commit those changes.
- Some `psych-merge` fixture specs read `/code/fixtures/...` from the core repo and fail without it; this is environmental.

## kettle-jem transferable changelog (`CHANGELOG.transfer.md`)

When changing `gems/kettle-jem/lib/kettle/jem/templates/` or `kettle-jem`'s generated output, decide whether the change affects downstream gems (behavior, configuration, compatibility, packaging, documentation, or developer workflow):

- **Downstream-visible change:** add a destination release-note entry to `gems/kettle-jem/lib/kettle/jem/templates/CHANGELOG.transfer.md` in addition to `gems/kettle-jem/CHANGELOG.md`. Replayed entries land in each downstream gem's `CHANGELOG.md` under `## [Unreleased]` (tracked via `changelog_replay` in `.structuredmerge/kettle-jem.lock`) and intentionally mark it pending for release.
- **Internal template/merge mechanics or opt-in-only changes without a matching filter:** put in `gems/kettle-jem/CHANGELOG.md` only; do **not** add to `CHANGELOG.transfer.md`.
- **Entry format:** under `## Added`, `## Changed`, `## Deprecated`, `## Removed`, `## Fixed`, or `## Security`:
  `- kettle-jem-template-YYYYMMDD-NNN [if <filter>] - <destination release note>`
- **Filter fields:** `profile` (`full`, `monorepo-root`, `monorepo-subgem-package`, `monorepo-subgem-release`, `monorepo-subgem-full`, `shim`), `topology` (`standalone`, `monorepo-subproject`), `version_gem.mode` (`inline`, `dedicated`, `disabled`), `ruby.min` (version comparisons), and booleans (`true`/`false`) `engine.jruby`, `engine.truffleruby`, `engine.alternates`, `feature.appraisals`, `feature.rubyforum`, `feature.rubyforum_project_tag`, `feature.corporate_sponsors`, `feature.organization_logo`, `feature.structuredmerge_driver`, `feature.dedicated_version_gem`, `workflow.dep_heads`, `workflow.jruby_94`, `workflow.duel`.
- **Validate:** `bundle exec rspec spec/integration/readme_changelog_template_spec.rb -e "transfer"` inside `gems/kettle-jem`.

## Monorepo architecture: kettle-jem is a subgem with declared exceptions

kettle-jem is the family's templating engine but a monorepo member like any other (`templates.profile: monorepo-subgem-package`). Its exceptionalism is **declared in config**, not emergent — extend these lists rather than special-casing in code:

- `.kettle/family.yml` → `release.version_series.independent_members: [kettle-jem]` — it keeps its own monotonic version series; lockstep shared-version raises skip it and the aggregate same-version invariant tolerates the divergence.
- `.kettle/family.yml` → `release.waves` — kettle-jem is its own wave (second to last, before smorg-rb). Template floors/pins are refreshed by `release.preflight_commands` before the wave validates.
- `.kettle/family.yml` → `forbidden_tracked_member_dirs_except: [kettle-jem]` — the only member allowed tracked `.github/` (its own workflows).
- `gems/kettle-jem/.structuredmerge/kettle-jem.yml` → `repository.ci: own` + `ci_prelude` — its CI runs its own workflows, borrowing the root's typed-core composite action and fixtures.

Contrast with the kettle-dev monorepo, where the engine gems (kettle-dev, kettle-family) use `profile: "full"`. SM-ruby's root provides shared CI substrate (typed core, fixtures), so the subgem profile + exceptions is the intended shape here; do not "fix" it to `full` without a ruling.

### The `templates.entries` sync mechanics (and the fossil trap)

`templates.profile` selects the **default file inventory** (`MONOREPO_SUBGEM_TEMPLATE_ENTRIES` in `lib/kettle/jem.rb`). Since 2026-05-31, every full `kettle-jem install` runs `monorepo_subgem_kettle_config_profile_sync_step`, which **replaces** a member's `templates.entries` with the running tool's generated list for that profile. Two consequences:

- **Manual entry edits are not durable** — the next install regenerates them. Durable per-member deviations need an explicit add/exclude layer ([structuredmerge-ruby#171](https://github.com/structuredmerge/structuredmerge-ruby/issues/171)); do not hand-edit entries and do not change the shared profile default to special-case one member (other families' subgems use the same profiles).
- **Fossils happen when the templating tool lags the default.** kettle-jem itself missed the rubocop trio for 4 months because the installs in that window ran a kettle-jem older than `a39530e69` (2026-12-02, which added the trio to the default). If a member's entries look stale relative to the default, check the *version of kettle-jem that last templated it*, not just the config.

### Lint: one root config, one root lock

Root `.rubocop.yml` + `.rubocop_rspec.yml` + `.rubocop_gradual.lock` lint all monorepo-subgem members with the house rules (`rubocop-lts` base, member plugins, `**/`-prefixed exclusions for member-depth fixtures/gemfiles/READMEs). kettle-jem is excluded (`gems/kettle-jem/**/*`) and lints itself — nothing lints twice. Members opt out of the rubocop trio durably via `templates.exclude` in their `.structuredmerge/kettle-jem.yml` (durable since kettle-jem 8.0.1, `fb86e5519`); their trio files and member gradual locks are deleted. Until the kettle-dev guard release (kettle-dev#82) ships, a member-local rake lint run cascades to the root config and passes with a throwaway first-time lock — harmless in CI, but don't commit a recreated member `.rubocop_gradual.lock`. Never let the root run without its config: factory defaults sweep the tree (65 files of quote churn per `rake` run).

### typed_core gemfiles (pre-publication lane)

`gems/*/gemfiles/typed_core.gemfile` bundles test members against the released structuredmerge-core artifact with local sibling wiring. They only resolve with `STRUCTUREDMERGE_DEV=<abs path to gems/>` (released env falls through to unpublished lockstep versions), and their nomono sibling lists must cover the member's full transitive 8.x closure or version solving fails on "could not be found" for a sibling.
