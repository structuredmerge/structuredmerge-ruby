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
