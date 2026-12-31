<a href="https://github.com/structuredmerge"><img alt="structuredmerge Logo by GitHub" src="https://github.com/structuredmerge.png?size=192" width="12%" align="right"/></a> <a href="https://github.com/structuredmerge/structuredmerge-ruby/tree/main/gems/kettle-jem"><img alt="kettle-jem Logo by Aboling0, CC BY-SA 4.0" src="https://logos.galtzo.com/assets/images/structuredmerge/structuredmerge-ruby/kettle-jem/avatar-128px.svg" width="12%" align="right"/></a>

# 🔮 Kettle::Jem

[![Version][👽versioni]][👽version] [![Ruby Users Forum][✉️ruby-forum-top-img]][✉️ruby-forum] [![GitHub tag (latest SemVer)][⛳️tag-img]][⛳️tag] [![License: MIT][📄license-img]][📄license] [![Total downloads][👽dl-ranki]][👽dl-rank] [![CodeCov Test Coverage][🏀codecovi]][🏀codecov] [![Coveralls Test Coverage][🏀coveralls-img]][🏀coveralls] [![QLTY Test Coverage][🏀qlty-covi]][🏀qlty-cov] [![QLTY Maintainability][🏀qlty-mnti]][🏀qlty-mnt] [![CI Heads][🚎3-hd-wfi]][🚎3-hd-wf] [![CI Runtime Dependencies @ HEAD][🚎12-crh-wfi]][🚎12-crh-wf] [![CI Current][🚎11-c-wfi]][🚎11-c-wf] [![Deps Locked][🚎13-🔒️-wfi]][🚎13-🔒️-wf] [![Deps Unlocked][🚎14-🔓️-wfi]][🚎14-🔓️-wf] [![CI Test Coverage][🚎2-cov-wfi]][🚎2-cov-wf] [![CI Style][🚎5-st-wfi]][🚎5-st-wf] [![Duel][⚔️duel-img]][⚔️duel]

`if ci_badges.map(&:color).detect { it != "green"}` ☝️ [let me know on Discord][✉️discord-invite] or [RubyForum][✉️ruby-forum], as I may have missed the notification.

`if ci_badges.map(&:color).all? { it == "green"}` 👇️ send money so I can do more of this. FLOSS maintenance is now my full-time job.

[![OpenCollective Backers][🖇osc-backers-i]][🖇osc-backers] [![OpenCollective Sponsors][🖇osc-sponsors-i]][🖇osc-sponsors] [![Sponsor Me on Github][🖇sponsor-img]][🖇sponsor] [![Liberapay Goal Progress][⛳liberapay-img]][⛳liberapay] [![Donate on PayPal][🖇paypal-img]][🖇paypal] [![Buy me a coffee][🖇buyme-small-img]][🖇buyme] [![Donate at ko-fi.com][🖇kofi-img]][🖇kofi]

<!-- kettle-sponsors:shields:start -->
<a href="#corporate-sponsorship"><img src="https://logos.galtzo.com/assets/images/sponsors/shield/github.svg" alt="services: GitHub"></a> <a href="#corporate-sponsorship"><img src="https://logos.galtzo.com/assets/images/sponsors/shield/healthsherpa.svg" alt="sponsor: HealthSherpa"></a> <a href="#corporate-sponsorship"><img src="https://logos.galtzo.com/assets/images/sponsors/shield/microsoft.svg" alt="compute: Microsoft"></a>
<!-- kettle-sponsors:shields:end -->

## 🌻 Synopsis <a href="https://discord.gg/3qme4XHNKN"><img alt="Galtzo FLOSS Logo by Aboling0, CC BY-SA 4.0" src="https://logos.galtzo.com/assets/images/galtzo-floss/avatar-128px.svg" width="8%" align="right"/></a> <a href="https://ruby-toolbox.com"><img alt="ruby-lang Logo, Yukihiro Matsumoto, Ruby Visual Identity Team, CC BY-SA 2.5" src="https://logos.galtzo.com/assets/images/ruby-lang/avatar-128px.svg" width="8%" align="right"/></a>

Kettle::Jem is an AST-aware gem templating system that keeps hundreds of Ruby gems
in sync with a shared template while preserving each project's customizations.
Unlike line-based copy/merge tools, Kettle::Jem understands the *structure* of
every file it touches — Ruby via Prism, YAML via Psych, Markdown via Markly,
TOML via tree-sitter, and more — so template updates land precisely where they
belong, and project-specific additions are never clobbered.

Plugin authors can now use the dedicated [plugin authoring guide](KETTLE_JEM_PLUGINS.md)
to build `kettle-jem` extension gems against the supported plugin seam.

### Key Features

- **AST-aware merging** — 10 format-specific merge engines (prism, psych, markly, toml, json, jsonc, json5, bash, dotenv, rbs, text)
- **Token substitution** — `{KJ|TOKEN}` patterns resolved from config, ENV, or auto-derived from gemspec
- **Freeze blocks** — protect any section from template overwrites with `# kettle-jem:freeze` / `# kettle-jem:unfreeze`
- **Per-file strategies** — `merge`, `accept_template`, `keep_destination`, or `raw_copy`
- **Multi-phase pipeline** — 11 ordered phases (service_actor-based) from config sync through duplicate checking
- **SHA-pinned GitHub Actions** — template `uses:` always wins, propagating immutable SHAs
- **Convergence in one pass** — a single `kettle-jem install` applies all changes; a second run produces zero diff
- **Selftest divergence check** — CI verifies that project drift stays within a configurable threshold

## ✨ Installation

Install the gem and add to the application's Gemfile by executing:

```console
bundle add kettle-jem
```

If bundler is not being used to manage dependencies, install the gem by executing:

```console
gem install kettle-jem
```

## ⚙️ Configuration

Ruby-versioned modular Gemfile directories use the [kettle-rb RubySeriesBuckets rules](https://github.com/kettle-dev/kettle-rb/blob/main/lib/kettle/rb/ruby_series_buckets.rb) as their canonical definition. A named bucket such as `r3.2` ends at Ruby 3.2; it is an upper bound, not a minimum. A bare `r3` covers the remaining newer versions within Ruby 3. Buckets never cross major versions, and their ranges depend on the complete set of names: with `r3.2` and `r3`, the former covers Ruby 3.0 through 3.2 and the latter covers 3.3 onward within major 3. `r4` covers Ruby 4 separately.

Each gem that uses Kettle::Jem has a `.kettle-jem.yml` file at its root. This file controls
every aspect of how the template is applied.

### Minimal Configuration

```yaml
project_emoji: "🔮"
engines:
  - ruby
licenses:
  - MIT
tokens:
  forge:
    gh_user: "your-username"
  author:
    name: "Your Name"
    email: "you@example.com"
```

### Configuration Precedence

Each templated value resolves from the top of this stack down:

1. **Environment variable** (the `ENV override:` named on each key below).
2. The member's `.structuredmerge/kettle-jem.yml`.
3. The template default.

To change a value for every member of a family, set the environment variable in
the family's shared `mise.toml` and re-run templating. Values already written to
a member's `kettle-jem.yml` are fallbacks: retemplating keeps them (the config
merges with the destination preferred), so editing the template default does not
update existing members. A member's own `mise.toml` env sits above the family's.

### Full Configuration Reference

```yaml
# REQUIRED — unique emoji used in badges and gemspec summary
project_emoji: "🔮"               # ENV override: KJ_PROJECT_EMOJI

# Ruby engines to include in CI matrix (remove to skip)
engines:
  - ruby
  - jruby
  - truffleruby

# The generated direct dependency-heads workflow derives its Bundler lockfile
# platform from `engines`. JRuby gets an isolated temporary lockfile with the
# `universal-java` platform; MRI and TruffleRuby use the checked-in lock
# context. This avoids making one shared lockfile satisfy incompatible engine
# platforms.

# SPDX license identifiers
licenses:
  - MIT

# Logo layout in README header: org | project | org_and_project
readme:
  top_logo_mode: org

# Bot accounts to exclude from contributor lists
machine_users:
  - dependabot

# Map alternate Git author names or email addresses to one canonical name.
# The canonical names are used in generated LICENSE.md and gemspec metadata.
author_aliases:
  pboling: "Peter H. Boling"
  "|7eter l-|. l3oling": "Peter H. Boling"
  "Peter Boling": "Peter H. Boling"
  galtzo: "Peter H. Boling"
  Aboling0: "Annibelle Boling"

# Maximum allowed divergence (%) for selftest CI check
min_divergence_threshold: 5       # ENV override: KJ_MIN_DIVERGENCE_THRESHOLD

# Default merge behavior applied to all files
defaults:
  preference: "template"           # template | destination
  add_template_only_nodes: true    # add nodes that only exist in template
  freeze_token: "kettle-jem"       # marker for frozen sections

# Token values for {KJ|TOKEN} substitution
tokens:
  forge:
    gh_user: "github-username"    # ENV override: KJ_GH_USER
    gl_user: "gitlab-username"    # ENV override: KJ_GL_USER
    cb_user: "codeberg-username"  # ENV override: KJ_CB_USER
    sh_user: "sourcehut-user"     # ENV override: KJ_SH_USER
  author:
    name: "Full Name"             # ENV override: KJ_AUTHOR_NAME
    given_names: "Full"           # ENV override: KJ_AUTHOR_GIVEN_NAMES
    family_names: "Name"          # ENV override: KJ_AUTHOR_FAMILY_NAMES
    email: "you@example.com"      # ENV override: KJ_AUTHOR_EMAIL
    domain: "example.com"         # ENV override: KJ_AUTHOR_DOMAIN
    orcid: "0000-0000-0000-0000"  # ENV override: KJ_AUTHOR_ORCID
  funding:
    kofi: "username"              # ENV override: KJ_FUNDING_KOFI
    paypal: "username"            # ENV override: KJ_FUNDING_PAYPAL
    buymeacoffee: "username"      # ENV override: KJ_FUNDING_BUYMEACOFFEE
    liberapay: "username"         # ENV override: KJ_FUNDING_LIBERAPAY
    cloudroom_referral: "https://go.cloudroom.dev/..." # ENV override: KJ_FUNDING_CLOUDROOM_REFERRAL (opt-in; omitted when empty)
  social:
    mastodon: "username"          # ENV override: KJ_SOCIAL_MASTODON
    bluesky: "user.bsky.social"   # ENV override: KJ_SOCIAL_BLUESKY
    linktree: "username"          # ENV override: KJ_SOCIAL_LINKTREE
    devto: "username"             # ENV override: KJ_SOCIAL_DEVTO

# Glob-based overrides (first match wins)
patterns:
  - path: "certs/**"
    strategy: raw_copy

# Per-file overrides
files:
  Rakefile:
    strategy: merge
    preference: destination        # preserve local tasks
  AGENTS.md:
    strategy: accept_template      # always use template version
```

### Framework Matrix vs. Appraisals

`workflows.preset: framework` and `workflows.framework_matrix` are meant for a
simple 2D matrix: **Ruby versions × one framework gem/version axis**. This is a
good fit when you want kettle-jem to generate framework-version modular gemfiles,
`Appraisals` entries, and CI matrix entries for a single framework dependency.

If you need a deeper or more complex matrix, prefer
**`kettle-jem-appraisals`**, which generates `Appraisals` entries and is the
better fit for Appraisals-style combinations. Its `appraisal_matrix` config is
the source of truth for the generated matrix: use `mode` (or per-gem `mode`),
`freshness_ttl`, `exec_cmd`, `appraisal_gemfiles`, `standard_appraisal_role`,
and `gems.tier1` / `gems.tier2` as documented in the
[`kettle-jem-appraisals` configuration reference](https://github.com/appraisal-rb/kettle-jem-appraisals#%EF%B8%8F-configuration).

Neither `appraisal_matrix` nor `framework_matrix` implicitly changes the root
local development bundle. Pair either policy with `test_bundle` when the
default local test command needs a specific framework or harness.

### Per-Engine Workflow Commands

Generated workflows use `workflows.exec_cmd` by default. When a legacy engine
needs a narrower test command but should still receive the normal generated
workflow maintenance, configure `workflows.engine_exec_cmds` with the exact
matrix `ruby` value. The override changes only that matrix entry's `exec_cmd`;
setup, retry, cache, and pin behavior remains template-managed.

```yaml
workflows:
  exec_cmd: kettle-test --example-status-log .rspec_status
  engine_exec_cmds:
    truffleruby-22.3: kettle-test --tag ~type:acceptance --example-status-log .rspec_status
```

### Branch-Stack CI

Generated GitHub Actions workflows run on the default branch, `*-stable`, and
branch-stack release names matching `r*_*-*-v*` (for example,
`r3_2-even-v24`). This keeps release CI active for every target that
`kettle-family` publishes from a branch stack. Existing project-specific push
branch patterns remain preserved during templating.

### Default Local Test Bundle

The root `Gemfile` is the default bundle for local commands such as
`bundle exec kettle-test`. It is intentionally separate from Appraisals and
CI, which run with their own generated Gemfiles. Declare its project-specific
test dependencies with `test_bundle`; kettle-jem will add them to the root
`Gemfile` on every template run.

Use `test_bundle.gemfiles` for a modular fragment. A mapping may name direct
dependencies that the fragment replaces, so kettle-jem removes stale root
declarations before adding the `eval_gemfile` call:

```yaml
test_bundle:
  gemfiles:
    - path: gemfiles/rails_7_2.gemfile
      replaces:
        - combustion
        - actionmailer
        - railties
```

Use `test_bundle.gems` for a small, explicit local test dependency that does
not warrant a modular fragment. Use either `requirement` or `requirements`; set
`require: false` only when the dependency must be available to Bundler but
should not be automatically required:

```yaml
test_bundle:
  gems:
    - name: activerecord
      requirement: "~> 7.2"
    - name: debug
      requirement: "~> 1.11"
      require: false
```

For a simple `workflows.framework_matrix`, mark exactly one version as
`default: true` to load that generated framework gemfile into the root
`Gemfile` as the local default. The matrix still controls Appraisals and CI;
the flag only selects the root local bundle. `appraisal_matrix` deliberately
has no implicit default selector: use `test_bundle` to name the stable local
Gemfile fragment or direct dependencies while the plugin continues to generate
the full appraisal matrix.

```yaml
workflows:
  preset: framework
  framework_matrix:
    dimension: rails
    gem: rails
    gemfile_pattern: "rails_{version}.gemfile"
    versions:
      - label: "7.2"
        slug: "7_2"
        requirement: "~> 7.2.2"
        default: true
```

Do not use freeze markers for any of these declarations. The configuration is
the source of truth, and templating keeps the root bundle synchronized with it.

### Duel Performance Regression Guards

[Duel](https://github.com/sferik/duel-ruby) runs a gem's benchmarks on the
baseline and on the change side by side, and fails if the change is slower.
It is **on by default** for `full`-profile gems. To opt out, set:

```yaml
workflows:
  duel: false
```

With Duel on, the full template generates:

| File | What it holds |
|------|---------------|
| `.github/workflows/perf.yml` | A read-only Duel job that compares each pull request with the main branch, each push to `main` with the commit before it, and, on a schedule, the last release. A separate Comment job, with only `pull-requests: write` and none of the branch's code, posts the report on the pull request as a new comment, when a benchmark fails by default (`c.comment` in `.duel.rb` chooses when), and again when a later run's outcome differs from its last comment's. When the baseline's version file names another Ruby, the workflow installs that Ruby too. |
| `gemfiles/modular/duel.gemfile` | Duel and StackProf, on Ruby 3.4 or later only, so older Rubies install neither. |
| `Appraisals` | A `perf` appraisal, whose generated `gemfiles/perf.gemfile` both the Perf workflow and local `BUNDLE_GEMFILE=gemfiles/perf.gemfile bundle exec rake duel` runs bundle (kept out of root `Gemfile` so Dependabot can resolve bundles on gems with `required_ruby_version` below Ruby 3.3). |
| `Rakefile` | `rake duel`, with a stub task that only warns where Duel isn't installed. |
| `.rubocop.yml` | `.duel.rb` in `AllCops/Include` (RuboCop skips dotfiles otherwise), merged with RuboCop's own patterns. |
| `README.md` | The Duel badge, at the end of the badge row. |
| `.duel.rb` | Duel's configuration, created only when it is missing. It runs each version on the Ruby that its own version file names, and watches the Perf workflow on top of what Duel watches already: `lib/`, `ext/`, the benchmarks, `.duel.rb`, and the version files. After that it is the project's own. |
| `duel/boot_duel.rb` | Starter boot-time benchmark (`duel_process "boot: require <entrypoint>", :code => %(require "<entrypoint>")`), seeded only when the project has no `duel/**/*_duel.rb` files yet. After that it is the project's own. |

Additional benchmarks in `duel/` are the project's to write: see
[Write a benchmark](https://github.com/sferik/duel-ruby#write-a-benchmark).
The template has already done what `duel init` would, so there is no need to
run it.

While Duel is off (`workflows.duel: false`), kettle-jem neither writes nor
removes `.duel.rb`, `duel/boot_duel.rb`, `.github/workflows/perf.yml`, or
`gemfiles/modular/duel.gemfile`, so a project that has its own keeps them as
they are.

### Strategies

| Strategy           | Behavior                                                              |
|--------------------|-----------------------------------------------------------------------|
| `merge`            | Resolve tokens, then AST-merge template + destination (default)       |
| `accept_template`  | Resolve tokens, overwrite destination with template result            |
| `keep_destination`  | Skip entirely — no merge, no creation                                |
| `raw_copy`         | Copy bytes as-is — no token resolution, no merge (for binary assets) |

`raw_copy` exists for bootstrap files that may be needed before the full
templating stack is available. Because it bypasses normal template processing,
do not use it for templates that contain `{KJ|...}` tokens or require
StructuredMerge normalization.

### Token Substitution

Tokens use `{KJ|TOKEN}` syntax and are resolved in priority order:

1. **ENV variables** (highest) — e.g., `KJ_AUTHOR_NAME`
2. **`.kettle-jem.yml` `tokens:` section** — explicit values
3. **Auto-derived from gemspec** (lowest) — author name, email, domain

Common tokens:

| Token                  | Source                            |
|------------------------|-----------------------------------|
| `{KJ\|GEM_NAME}`       | Gem name from gemspec             |
| `{KJ\|NAMESPACE}`      | Ruby module namespace             |
| `{KJ\|AUTHOR:NAME}`    | Author full name                  |
| `{KJ\|AUTHOR:NAMES}`   | Existing gemspec authors plus Git-derived copyright holders |
| `{KJ\|AUTHOR:EMAIL}`   | Author email                      |
| `{KJ\|GH:USER}`        | GitHub username                   |
| `{KJ\|PROJECT_EMOJI}`  | Project emoji from config         |
| `{KJ\|MIN_RUBY}`       | Minimum Ruby version              |
| `{KJ\|FREEZE_TOKEN}`   | Freeze marker name                |

`machine_users` excludes configured Git author names or email addresses from
Git-derived copyright output. Any identity containing `[bot]` is filtered
automatically. The built-in machine-account set includes `autobolt`,
`fossabot`, `StepSecurity Bot`, `dependabot[bot]`, and `depfu[bot]`; configured
entries extend this set rather than replacing it.

`author_aliases` consolidates alternate Git author names or email addresses to
canonical display names. The mapping is case-insensitive and applies to Git
copyright facts and existing gemspec author names; it does not rewrite Git
history. `AUTHOR:NAMES` preserves existing gemspec authors and appends any
copyright holders not already present.

### Freeze Blocks

Protect sections in any file from template overwrites:

```ruby
# kettle-jem:freeze
gem "my-local-fork", path: "../custom"
# kettle-jem:unfreeze
```

Content between freeze/unfreeze markers is always preserved from the destination,
regardless of what the template contains. Works in all supported formats (Ruby, YAML,
Markdown, TOML, JSON, Bash, etc.).

### Merge Engine Selection

Kettle::Jem selects the merge engine by file type:

| File Pattern                                             | Merge Engine  | Key Behaviors                              |
|----------------------------------------------------------|---------------|--------------------------------------------|
| `*.rb`, `Gemfile`, `*.gemspec`, `Rakefile`, `Appraisals` | Prism::Merge  | Three-phase matching, gemspec var renaming |
| `*.yml`, `*.yaml`                                        | Psych::Merge  | SHA-pinned `uses:`, per-key preferences    |
| `*.md`, `*.markdown`                                     | Markly::Merge | Heading/list matching, inner list merge    |
| `*.toml`                                                 | Toml::Merge   | Sort keys, table matching                  |
| `*.json`                                                 | Json::Merge   | Key-based matching                         |
| `*.jsonc`                                                | Json::Merge   | With comment preservation                  |
| `*.json5`                                                | Json::Merge   | JSON5 keys, strings, comments, and trailing commas |
| `*.sh`, `*.bash`, `.envrc`                               | Bash::Merge   | Block matching                             |
| `.env*`                                                  | Dotenv::Merge | KEY=value matching                         |
| `*.rbs`                                                  | RBS::Merge    | Type signature matching                    |
| `.gitignore`                                             | Text::Merge   | Intentional line-based merge               |

> **No silent fallback:** If a tree-sitter grammar is unavailable for a file
> type that requires AST merging, kettle-jem will **fail** (default) or
> **skip** the file — never silently degrade to text-based merging.
> See `PARSE_ERROR_MODE` below.

## 🔧 Basic Usage

### Initial Setup

```bash
gem install kettle-jem
cd my-gem
kettle-jem
```

The setup CLI runs a two-phase bootstrap:

1. **Bootstrap** — creates `.kettle-jem.yml`, installs modular gemfiles, ensures dev dependencies
2. **Bundled** — loads the full runtime and runs `kettle-jem install`

### Applying Template Updates

After initial setup, re-run the template process to pull in updates:

```bash
K_JEM_TEMPLATING=true bundle exec kettle-jem install
```

This applies all template phases, then runs the local finishing steps such as
`bin/setup`, curated binstub generation, hooks, and lockfile normalization.

| Phase | Description                          | Files Affected                        |
|-------|--------------------------------------|---------------------------------------|
| 0     | Config sync                          | `.kettle-jem.yml`                     |
| 1     | Dev container                        | `.devcontainer/`                      |
| 2     | GitHub workflows                     | `.github/workflows/`, `FUNDING.yml`   |
| 3     | Quality config                       | `.qlty/qlty.toml`                     |
| 4     | Modular gemfiles                     | `gemfiles/modular/`                   |
| 5     | Spec helper                          | `spec/spec_helper.rb`                 |
| 6     | Environment templates                | `.env.local.example`                  |
| 7     | Remaining files                      | gemspec, README, LICENSE, Rakefile, … |
| 8     | Git hooks                            | `.git-hooks/`                         |
| 9     | License files                        | `LICENSE*`                            |
| 10    | Duplicate check                      | _(validation only)_                   |

Each phase is implemented as a composable [service_actor](https://github.com/sunny/actor)
actor, enabling per-phase statistics (📄 templates, 🆕 created, 📋 pre-existing,
🟰 identical, ✏️ changed) and future slice-based workflows.

### Checking Divergence

CI can verify that a project hasn't drifted too far from the template:

```bash
bundle exec rake kettle:jem:selftest
```

This re-applies the template in a temporary checkout and measures the diff.
Output is condensed to two summary lines after the template run:

```
[selftest] 📄  Report - tmp/template_test/report/summary.md
[selftest] ✅  Score: 100.0% · Divergence: 0.0% · Threshold: fail when divergence reaches 5.0%
```

If divergence exceeds `min_divergence_threshold` (default 5%), the check fails.

### Workflow-Specific Options

For GitHub Actions workflows, the template always wins for `uses:` lines
(SHA-pinned action references) while destination wins for job configuration:

```yaml
# Template updates this SHA automatically:
uses: actions/checkout@9c091bb21b7c1c1d1991bb908d89e4e9dddfe3e0

# Your matrix customizations are preserved:
matrix:
  ruby: ["3.2", "3.3", "3.4"]
```

### Remembered Templates

Templating is meant to be repeated. For YAML, TOML, JSON, RBS
and Bash files with `strategy: merge`, kettle-jem saves the template it merged under
`applied_templates` in `.structuredmerge/kettle-jem.lock`. Commit that file.
The next run compares the new template with the saved one:

- New template content is added, and content the template dropped is removed.
- Your additions, changes and removals stay as they are.
- Running again with the same template changes nothing.

The first run has no saved template and cannot tell a missing list item from
one you removed. It leaves your lists alone and saves the template.

### Per-File Overrides

Override merge behavior for specific files in `.kettle-jem.yml`:

```yaml
files:
  Rakefile:
    strategy: merge
    preference: destination     # keep your custom tasks
    add_template_only_nodes: true
  certs/my.pem:
    strategy: raw_copy          # binary file, no merging
  generated/report.md:
    strategy: keep_destination  # never touch this file
```

### Alef-generated Ruby packages

For an Alef-generated monorepo subgem, generate the package first, then hand
the Rakefile over to Kettle Jem by adding its repository-relative path to
`[workspace.ownership].user_owned` in `alef.toml`. Keep any existing entries:

```toml
[workspace.ownership]
user_owned = [
  "packages/ruby/Rakefile",
  "packages/ruby/structuredmerge_core.gemspec",
]
```

Use the Rakefile override above in the package's Kettle Jem configuration.
The monorepo subgem profile seeds `accept_template` for a new configuration;
an explicit `merge` strategy survives subsequent profile synchronization.
Destination preference retains native build tasks and `rb_sys` configuration,
while template-only nodes add Kettle's tasks. Once handed off, Alef no longer
regenerates or verifies that file. Run `alef verify --exit-code` after the
handoff, and rerun Alef generation and Kettle templating to check convergence.
Configure the package as a member of `kettle-family` for its local-template
and release workflows.

### Environment Variables & CLI Options

Kettle::Jem behavior is controlled via environment variables (which double as
Rake task arguments) and CLI flags passed to `kettle-jem setup`.

#### Merge & Error Handling

| Variable | CLI Flag | Default | Description |
|----------|----------|---------|-------------|
| `FAILURE_MODE` | `--failure-mode=VAL` | `error` | How general merge failures are handled. `error` raises and halts; `rescue` logs a warning and uses unmerged content. |
| `PARSE_ERROR_MODE` | — | `fail` | How AST parser unavailability is handled. `fail` raises immediately (recommended); `skip` warns and preserves the destination file unchanged. **There is no text-merge fallback** — AST merge or nothing. |

#### Task Control

| Variable | CLI Flag | Default | Description |
|----------|----------|---------|-------------|
| `allowed` | `--allowed=VAL` | `true` | Set to `false`/`0`/`no` to require manual review of env file changes before continuing. |
| — | `--interactive` | _(off)_ | Enable interactive prompts (opt-in). Overrides the default non-interactive behavior. |
| `KETTLE_JEM_VERBOSE` | `--verbose` | `false` | Show detailed output including per-file messages and setup progress. Overrides the default quiet behavior. |
| `only` | `--only=VAL` | _(all)_ | Comma-separated glob patterns — only template files matching at least one pattern are processed. |
| `include` | `--include=VAL` | _(all)_ | Comma-separated glob patterns — additional files to include beyond the default set. |
| `hook_templates` | `--hook_templates=VAL` | _(prompt)_ | Git hook install location: `l`/`local`, `g`/`global`, or `n`/`none`. Also via `KETTLE_DEV_HOOK_TEMPLATES`. |
| `KETTLE_JEM_CHECKSUMS` | `--checksums=VAL` | `template,ignore-dest` | Checksum skip mode. See "Checksum Skip Modes" below. |
| — | `--ignore-checksums` | _(off)_ | Alias for `--checksums=off`; disables checksum-based skipping. |

#### Checksum Skip Modes

Kettle::Jem writes managed template state to
`.structuredmerge/kettle-jem.lock`. The legacy whole-template checksum
inventory now lives under `template_state.checksums`.
That inventory is useful for coarse template drift state, but it is not used to
skip individual files. File skipping uses `files.*.input_fingerprint`, a
per-destination digest that includes the selected template source SHA, recipe
identity/version, resolved token digest, and kettle-jem implementation SHA.
Token values are hashed into the fingerprint and are not written to the lockfile.

`--checksums` accepts comma-separated modes:

| Mode | Behavior |
|------|----------|
| `template` | Skip a destination file only when its `input_fingerprint` matches the lock. This is the default template-input check. |
| `ignore-dest` | Do not compare the destination file checksum. This is the default destination behavior. |
| `dest` | Also require the destination file checksum to match the lock before skipping. `dest` implies `template` unless `ignore-template` is present. |
| `ignore-template` | Do not compare `input_fingerprint`; useful only with `dest` when local destination state should be the only skip gate. |
| `off` | Disable checksum-based skipping. This cannot be combined with other modes. |

Common combinations:

| Value | Result |
|-------|--------|
| `template,ignore-dest` | Default. Retemplate when relevant template input changes; ignore local destination edits. |
| `dest,template` | Retemplate when relevant template input changes or the destination differs from the prior templated result. |
| `dest,ignore-template` | Skip only when the destination checksum matches; ignore template input changes. |
| `off` | Run normal templating without checksum skip shortcuts. |

#### Config & Identity (KJ_ prefix)

These map directly to `.kettle-jem.yml` keys, seed freshly created configs,
fill missing keys during config sync, and act as runtime overrides.

| Variable | Description |
|----------|-------------|
| `KJ_PROJECT_EMOJI` | Project identifying emoji (e.g. `🪙`). Required in config. |
| `KJ_MIN_DIVERGENCE_THRESHOLD` | Selftest divergence threshold for `min_divergence_threshold`. |
| `KJ_AUTHOR_NAME` | Gem author full name |
| `KJ_AUTHOR_EMAIL` | Gem author email |
| `KJ_AUTHOR_DOMAIN` | Author website domain (derived from email if unset) |
| `KJ_AUTHOR_GIVEN_NAMES` | First/given names |
| `KJ_AUTHOR_FAMILY_NAMES` | Last/family names |
| `KJ_AUTHOR_ORCID` | ORCID identifier |
| `FORGE_ORG` | Preferred forge organization or owner used for scaffolded repository URLs when no forge remote is available |
| `KJ_GH_ORG` | GitHub-specific organization or owner fallback for scaffolded repository URLs |
| `KJ_GH_USER` | GitHub username used for maintainer profile and sponsor links |
| `KJ_GL_USER` | GitLab username |
| `KJ_CB_USER` | Codeberg username |
| `KJ_SH_USER` | SourceHut username |

#### Workspace & Funding

| Variable | Description |
|----------|-------------|
| `KETTLE_DEV_DEV` | Workspace root for local sibling gems. `true` = `~/src/my`; a path = that path; unset/`false` = released gems. |
| `KETTLE_DEV_DEBUG` | Set to `true` for verbose debug output. |
| `FUNDING_ORG` | OpenCollective organization handle for FUNDING.yml. Auto-derived from git remote if unset. |
| `OPENCOLLECTIVE_HANDLE` | Alternative to `FUNDING_ORG` for personal OpenCollective pages. |
| `KJ_FUNDING_KOFI` | Ko-fi handle for FUNDING.yml |
| `KJ_FUNDING_PAYPAL` | PayPal handle for FUNDING.yml |
| `KJ_FUNDING_BUYMEACOFFEE` | Buy Me a Coffee handle for funding links |
| `KJ_FUNDING_LIBERAPAY` | Liberapay handle for funding links |
| `KJ_FUNDING_CLOUDROOM_REFERRAL` | Full Cloudroom referral URL; when set, README.md and FUNDING.md add a referral paragraph (omitted when empty) |
| `KJ_SOCIAL_MASTODON` | Mastodon handle for social/profile links |
| `KJ_SOCIAL_BLUESKY` | Bluesky handle for social/profile links |
| `KJ_SOCIAL_LINKTREE` | Linktree handle for social/profile links |
| `KJ_SOCIAL_DEVTO` | DEV Community handle for social/profile links |

#### Templating Examples

```bash
# Standard template update (quiet, non-interactive — the default)
K_JEM_TEMPLATING=true bundle exec kettle-jem install

# Verbose output
K_JEM_TEMPLATING=true KETTLE_JEM_VERBOSE=true bundle exec kettle-jem install

# Interactive mode (prompts before each change)
K_JEM_TEMPLATING=true bundle exec kettle-jem install --interactive

# Force re-evaluation of every selected template file
K_JEM_TEMPLATING=true bundle exec kettle-jem install --ignore-checksums

# Retemplate when either template inputs or destination checksums changed
K_JEM_TEMPLATING=true bundle exec kettle-jem install --checksums=dest,template

# Only workflow files, skip unparseable. Scoped template runs skip install
# finishing steps and are intended for surgical file updates.
K_JEM_TEMPLATING=true PARSE_ERROR_MODE=skip bundle exec kettle-jem template --only=".github/**"

# Rescue on merge failure (don't halt)
K_JEM_TEMPLATING=true FAILURE_MODE=rescue bundle exec kettle-jem install
```

The `kettle:jem:*` rake tasks are internal targets used by the executable after
it prepares the templating environment; call `kettle-jem` directly for normal
templating work.

### Template Dependency Transitions

Before Bundler prepares a destination, `kettle-jem` reconciles its managed
template-tool dependencies where they are already declared: the root Gemfile,
root `*.gemfile` files, gemspecs, and modular Gemfile fragments. It updates the
complete requirement set in place; it never moves a declaration, adds a missing
dependency, or uses a local path as a compatibility fallback. A managed
dependency with non-static version requirements is rejected before Bundler runs.

The managed dependency registry is owned by `kettle-jem`. Run
`kettle-jem-deps-floor --write` to raise its requirement floors together with
the template dependency floors. The registry may declare a Ruby-version
requirement, so a bootstrap only updates dependencies active for the current
Ruby.

`kettle-jem` itself is not a dependency floor. Generated templating Gemfiles
derive its pessimistic requirement from `Kettle::Jem::Version.major` and
`.minor`, and use the running full version as the minimum. This makes a major
release emit the matching major requirement without a second version to update.

### Transferable Changelogs (`CHANGELOG.transfer.md`)

Template changes that affect downstream gems (behavior, configuration,
compatibility, packaging, documentation, or developer workflow) are recorded as
destination release notes in
`lib/kettle/jem/templates/CHANGELOG.transfer.md`.

- **Replay:** When `kettle-jem` templates a destination project, any new
  applicable entries after the destination's recorded `changelog_replay`
  watermark in `.structuredmerge/kettle-jem.lock` are inserted into the
  destination's `CHANGELOG.md` under `## [Unreleased]` (stripped of their
  `[if ...]` applicability filter).
- **Format:** Under `## Added`, `## Changed`, `## Deprecated`, `## Removed`,
  `## Fixed`, or `## Security`:
  `- kettle-jem-template-YYYYMMDD-NNN [if <filter>] - <release note>`
- **Applicability filters:** Optional `[if field=value & ...]` guards restrict
  an entry to matching projects (`profile`, `topology`, `version_gem.mode`,
  `ruby.min`, `engine.*`, `feature.*`, `workflow.*`). See the header of
  `CHANGELOG.transfer.md` for the full list of allowed fields and values.
- **Scope:** Add entries only for genuine downstream impact; internal template
  refactors and merge-engine fixes belong only in `kettle-jem`'s own
  `CHANGELOG.md`.

## 🦷 FLOSS Funding

While structuredmerge tools are free software and will always be, the project would benefit immensely from some funding.
Raising a monthly budget of... "dollars" would make the project more sustainable.

We welcome both individual and corporate sponsors! We also offer a
wide array of funding channels to account for your preferences.
Currently, [Open Collective][🖇osc] is our preferred funding platform.

### Individual Support

You can support the development of structuredmerge tools via
[GitHub Sponsors][🖇sponsor],
[Liberapay][⛳liberapay],
[Open Collective][🖇osc],
and [PayPal][🖇paypal].

### Open Collective for Individuals

Support us with a monthly donation and help us continue our activities. [[Become a backer](https://opencollective.com/kettle-dev#backer)]

NOTE: [kettle-readme-backers][kettle-readme-backers] updates this list every day, automatically.

<!-- OPENCOLLECTIVE-INDIVIDUALS:START -->
No backers yet. Be the first!
<!-- OPENCOLLECTIVE-INDIVIDUALS:END -->

### Open Collective for Organizations

Become a sponsor and get your logo on our README on GitHub with a link to your site. [[Become a sponsor](https://opencollective.com/kettle-dev#sponsor)]

NOTE: [kettle-readme-backers][kettle-readme-backers] updates this list every day, automatically.

<!-- OPENCOLLECTIVE-ORGANIZATIONS:START -->
No sponsors yet. Be the first!
<!-- OPENCOLLECTIVE-ORGANIZATIONS:END -->

[kettle-readme-backers]: https://github.com/structuredmerge/structuredmerge-ruby/blob/main/bin/kettle-readme-backers

### Another way to support open-source

I’m driven by a passion to foster a thriving open-source community – a space where people can tackle complex problems, no matter how small. Revitalizing libraries that have fallen into disrepair, and building new libraries focused on solving real-world challenges, are my passions. Maintainers have teeth and need to pay their dentists; after getting laid off in an RIF, I began spending most of my time building open source tools full-time. Your support significantly aids my efforts to provide for my family (including health insurance) and my farm (11 🐔 chickens, 2 🐶 dogs, 3 🐰 rabbits, 8 🐈‍ cats).

If you work at a company that uses my work, please encourage them to support me as a corporate sponsor. My work on gems you use might show up in `bundle fund`.

I’m developing a new library, [floss_funding][🖇floss-funding-gem], designed to empower open-source developers like myself to get paid for the work we do, in a sustainable way. Please give it a look.

**[Floss-Funding.dev][🖇floss-funding.dev]: 👉️ No network calls. 👉️ No tracking. 👉️ No oversight. 👉️ Minimal crypto hashing. 💡 Easily disabled nags**

To join the community or get help, use the RubyForum or Discord. You can send support with the sponsor buttons at the end of this README.

[![Ruby Users Forum][✉️ruby-forum-img]][✉️ruby-forum] [![Live Chat on Discord][✉️discord-invite-img-ftb]][✉️discord-invite]

## 🏢 Corporate Sponsorship

<!-- kettle-sponsors:cards:start -->
<a href="https://github.com"><picture><source media="(max-width: 600px)" srcset="https://logos.galtzo.com/assets/images/sponsors/phone/github.svg"><img src="https://logos.galtzo.com/assets/images/sponsors/github.svg" align="top" alt="Sponsor: GitHub - Copilot Max"></picture></a> <a href="https://healthsherpa.com"><picture><source media="(max-width: 600px)" srcset="https://logos.galtzo.com/assets/images/sponsors/phone/healthsherpa.svg"><img src="https://logos.galtzo.com/assets/images/sponsors/healthsherpa.svg" align="top" alt="Sponsor: HealthSherpa - GitHub Sponsors =&gt; @pboling (maintainer)"></picture></a> <a href="https://opensource.microsoft.com"><picture><source media="(max-width: 600px)" srcset="https://logos.galtzo.com/assets/images/sponsors/phone/microsoft.svg"><img src="https://logos.galtzo.com/assets/images/sponsors/microsoft.svg" align="top" alt="Sponsor: Microsoft - Azure compute resources"></picture></a>

<sub>Create sponsorship badges for your project with [kettle-sponsors](https://github.com/kettle-dev/kettle-sponsors).</sub>
<!-- kettle-sponsors:cards:end -->

**If you're working in a company that's making significant use of structuredmerge tools we'd
appreciate it if you suggest to your company to become a structuredmerge sponsor.**

## 💡 Info you can shake a stick at

| Tokens to Remember | [![Gem name][⛳️name-img]][⛳️gem-name] [![Gem namespace][⛳️namespace-img]][⛳️gem-namespace] |
|-------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Works with MRI Ruby 4 | [![Ruby current Compat][💎ruby-c-i]][🚎11-c-wf] [![Ruby HEAD Compat][💎ruby-headi]][🚎3-hd-wf]|
| Support & Community | [![Join Me on Daily.dev's RubyFriends][✉️ruby-friends-img]][✉️ruby-friends] [![Get help from RubyForum][✉️ruby-forum-img]][✉️ruby-forum] [![Live Chat on Discord][✉️discord-invite-img-ftb]][✉️discord-invite] [![Get help from me on Upwork][👨🏼‍🏫expsup-upwork-img]][👨🏼‍🏫expsup-upwork] [![Get help from me on Codementor][👨🏼‍🏫expsup-codementor-img]][👨🏼‍🏫expsup-codementor] |
| Source | [![Source on GitLab.com][📜src-gl-img]][📜src-gl] [![Source on CodeBerg.org][📜src-cb-img]][📜src-cb] [![Source on GitHub.com][📜src-gh-img]][📜src-gh] [![The best SHA: dQw4w9WgXcQ!][🧮kloc-img]][🧮kloc] |
| Documentation | [![Current release on RubyDoc.info][📜docs-cr-rd-img]][🚎yard-current] [![YARD on Galtzo.com][📜docs-head-rd-img]][🚎yard-head] [![Maintainer Blog][🚂maint-blog-img]][🚂maint-blog] [![GitLab Wiki][📜gl-wiki-img]][📜gl-wiki] [![GitHub Wiki][📜gh-wiki-img]][📜gh-wiki] |
| Compliance | [![License: MIT][📄license-img]][📄license] [![Apache license compatibility: Category A][📄license-compat-img]][📄license-compat] [![📄ilo-declaration-img]][📄ilo-declaration] [![Security Policy][🔐security-img]][🔐security] [![Contributor Covenant 3.0][🪇conduct-img]][🪇conduct] [![SemVer 2.0.0][📌semver-img]][📌semver] |
| Style | [![Enforced Code Style Linter][💎rlts-img]][💎rlts] [![Keep-A-Changelog 1.0.0][📗keep-changelog-img]][📗keep-changelog] [![Gitmoji Commits][📌gitmoji-img]][📌gitmoji] [![Compatibility appraised by: appraisal2][💎appraisal2-img]][💎appraisal2] |
| Maintainer 🎖️ | [![Follow Me on LinkedIn][💖🖇linkedin-img]][💖🖇linkedin] [![Follow Me on Ruby.Social][💖🐘ruby-mast-img]][💖🐘ruby-mast] [![Follow Me on Bluesky][💖🦋bluesky-img]][💖🦋bluesky] [![Contact Maintainer][🚂maint-contact-img]][🚂maint-contact] [![My technical writing][💖💁🏼‍♂️devto-img]][💖💁🏼‍♂️devto] |
| `...` 💖 | [![Find Me on WellFound:][💖✌️wellfound-img]][💖✌️wellfound] [![Find Me on CrunchBase][💖💲crunchbase-img]][💖💲crunchbase] [![My LinkTree][💖🌳linktree-img]][💖🌳linktree] [![More About Me][💖💁🏼‍♂️aboutme-img]][💖💁🏼‍♂️aboutme] [🧊][💖🧊berg] [🐙][💖🐙hub] [🛖][💖🛖hut] [🧪][💖🧪lab] |

### Compatibility

The gem's declared runtime compatibility floor is MRI Ruby 4.0.0+.
CI workflows and Appraisals are generated for MRI Ruby 4.0.0+.
The current MRI CI lane runs on Linux.
The test floor is configured by `ruby.test_minimum` in `.structuredmerge/kettle-jem.yml`.
When it is higher than the runtime floor, older runtime-compatible Rubies are
not covered by the generated CI or Appraisal matrix.

<a href="https://github.com/kettle-dev"><img alt="kettle-dev Logo by Aboling0, CC BY-SA 4.0" src="https://logos.galtzo.com/assets/images/kettle-dev/avatar-128px.svg" width="14%" align="right"/></a>

The _amazing_ test matrix is powered by the kettle-dev stack.

<details markdown="1">
<summary>How kettle-dev manages complexity in tests</summary>

| Gem | Source | Role | Total downloads |
|-----|--------|------|---------------------|
| [appraisal2](https://clickgems.clickhouse.com/dashboard/appraisal2) | [GitHub](https://github.com/appraisal-rb/appraisal2) | multi-dependency Appraisal matrix generation | [![Total downloads for appraisal2](https://img.shields.io/gem/dt/appraisal2.svg?style=flat-square)](https://clickgems.clickhouse.com/dashboard/appraisal2) |
| [appraisal2-rubocop](https://clickgems.clickhouse.com/dashboard/appraisal2-rubocop) | [GitHub](https://github.com/appraisal-rb/appraisal2-rubocop) | RuboCop Appraisal generator integration | [![Total downloads for appraisal2-rubocop](https://img.shields.io/gem/dt/appraisal2-rubocop.svg?style=flat-square)](https://clickgems.clickhouse.com/dashboard/appraisal2-rubocop) |
| [kettle-dev](https://clickgems.clickhouse.com/dashboard/kettle-dev) | [GitHub](https://github.com/kettle-dev/kettle-dev) | development, release, and CI workflow tooling | [![Total downloads for kettle-dev](https://img.shields.io/gem/dt/kettle-dev.svg?style=flat-square)](https://clickgems.clickhouse.com/dashboard/kettle-dev) |
| [kettle-soup-cover](https://clickgems.clickhouse.com/dashboard/kettle-soup-cover) | [GitHub](https://github.com/kettle-dev/kettle-soup-cover) | SimpleCov coverage policy and reporting | [![Total downloads for kettle-soup-cover](https://img.shields.io/gem/dt/kettle-soup-cover.svg?style=flat-square)](https://clickgems.clickhouse.com/dashboard/kettle-soup-cover) |
| [kettle-test](https://clickgems.clickhouse.com/dashboard/kettle-test) | [GitHub](https://github.com/kettle-dev/kettle-test) | standard test runner and coverage harness | [![Total downloads for kettle-test](https://img.shields.io/gem/dt/kettle-test.svg?style=flat-square)](https://clickgems.clickhouse.com/dashboard/kettle-test) |
| [rubocop-lts](https://clickgems.clickhouse.com/dashboard/rubocop-lts) | [GitHub](https://github.com/rubocop-lts/rubocop-lts) | Ruby-version-aware linting | [![Total downloads for rubocop-lts](https://img.shields.io/gem/dt/rubocop-lts.svg?style=flat-square)](https://clickgems.clickhouse.com/dashboard/rubocop-lts) |
| [turbo_tests2](https://clickgems.clickhouse.com/dashboard/turbo_tests2) | [GitHub](https://github.com/galtzo-floss/turbo_tests2) | parallel test execution | [![Total downloads for turbo_tests2](https://img.shields.io/gem/dt/turbo_tests2.svg?style=flat-square)](https://clickgems.clickhouse.com/dashboard/turbo_tests2) |

</details>

<details markdown="1">
<summary>StructuredMerge package family</summary>

This gem is part of the StructuredMerge Ruby package family. The implementation inventory, layering model, and backend notes live in the [root package-family guide][sm-family-guide]. Shared behavior is defined by the [StructuredMerge fixtures][sm-family-fixtures] and implemented by the [Go][sm-family-go], [Ruby][sm-family-ruby], [Rust][sm-family-rust], and [TypeScript][sm-family-typescript] repositories.

Merge analysis must enter parsing through `tree_haver`. Parser-specific gems register concrete TreeHaver backends; substrate gems register grammar mappings and keep shared format or language merge behavior in one place. Missing backends fail closed instead of falling back to direct parser-library calls.

</details>

[sm-family-guide]: https://github.com/structuredmerge/structuredmerge-ruby#package-family
[sm-family-fixtures]: https://github.com/structuredmerge/structuredmerge-fixtures
[sm-family-go]: https://github.com/structuredmerge/structuredmerge-go
[sm-family-ruby]: https://github.com/structuredmerge/structuredmerge-ruby
[sm-family-rust]: https://github.com/structuredmerge/structuredmerge
[sm-family-typescript]: https://github.com/structuredmerge/structuredmerge-typescript

### Federated DVCS

<details markdown="1">
 <summary>Find this repo on federated forges (Coming soon!)</summary>

| Federated [DVCS][💎d-in-dvcs] Repository | Status | Issues | PRs | Wiki | CI |
|-------------------------------------------------|-------------------------------------------|-------------------|------------------|-----------------|----------------|
| 🧪 [structuredmerge/structuredmerge-ruby on GitLab][📜src-gl] | The Truth | [💚][🤝gl-issues] | [💚][🤝gl-pulls] | [💚][📜gl-wiki] | 🐭 Tiny Matrix |
| 🧊 [structuredmerge/structuredmerge-ruby on CodeBerg][📜src-cb] | An Ethical Mirror ([Donate][🤝cb-donate]) | [💚][🤝cb-issues] | [💚][🤝cb-pulls] | ➖ | ⭕️ No Matrix |
| 🐙 [structuredmerge/structuredmerge-ruby on GitHub][📜src-gh] | Another Mirror | [💚][🤝gh-issues] | [💚][🤝gh-pulls] | [💚][📜gh-wiki] | 💯 Full Matrix |

</details>

<details markdown="1">
 <summary>👣 How will this project approach the September 2025 hostile takeover of RubyGems? 🚑️</summary>

I've summarized my thoughts in [this blog post](https://dev.to/galtzo/hostile-takeover-of-rubygems-my-thoughts-5hlo).

</details>

### Enterprise Support

For enterprise support from the maintainer, use [Upwork][👨🏼‍🏫expsup-upwork] or [CodeMentor][👨🏼‍🏫expsup-codementor].

Other support channels:

- [![Ruby Users Forum][✉️ruby-forum-img]][✉️ruby-forum]
- [![Live Chat on Discord][✉️discord-invite-img-ftb]][✉️discord-invite]

## 🔐 Security

See [SECURITY.md][🔐security].

## 🤝 Contributing

If you need some ideas of where to help, you could work on adding more code coverage,
check [issues][🤝gh-issues] or [PRs][🤝gh-pulls], or use the gem and think about how it could be better.

We [![Keep A Changelog][📗keep-changelog-img]][📗keep-changelog] so if you make changes, remember to update it.

See [CONTRIBUTING.md][🤝contributing] for more detailed instructions.

Want to contribute with AI coding agents? This project is developed with [Cloudroom][🖇cloudroom] and ships an `AGENTS.md` with repo conventions so agents can jump straight in. Signing up with [my referral link][🖇cloudroom] also supports ongoing maintenance at no extra cost to you.

### 🚀 Release Instructions

See [CONTRIBUTING.md][🤝contributing].

### Code Coverage

<details markdown="1">
<summary>Coverage service badges</summary>

[![Coverage Graph][🏀codecov-g]][🏀codecov]

[![Coveralls Test Coverage][🏀coveralls-img]][🏀coveralls]

[![QLTY Test Coverage][🏀qlty-covi]][🏀qlty-cov]

</details>

### 🪇 Code of Conduct

Everyone interacting with this project's codebases, issue trackers,
chat rooms and mailing lists agrees to follow the [![Contributor Covenant 3.0][🪇conduct-img]][🪇conduct].

## 🌈 Contributors

[![Contributors][🖐contributors-img]][🖐contributors]

Made with [contributors-img][🖐contrib-rocks].

Also see GitLab Contributors: [https://gitlab.com/structuredmerge/structuredmerge-ruby/-/graphs/main][🚎contributors-gl]

## 📌 Versioning

This library follows [![Semantic Versioning 2.0.0][📌semver-img]][📌semver] for its public API where practical.
For most applications, prefer the [Pessimistic Version Constraint][📌pvc] with two digits of precision.

For example:

```ruby
spec.add_dependency("kettle-jem", "~> 8.0")
```

<details markdown="1">
<summary>📌 Is "Platform Support" part of the public API? More details inside.</summary>

Dropping support for a platform can be a breaking change for affected users.
If a release changes supported platforms, it should be called out clearly in the changelog and versioned with that impact in mind.

To get a better understanding of how SemVer is intended to work over a project's lifetime,
read this article from the creator of SemVer:

- ["Major Version Numbers are Not Sacred"][📌major-versions-not-sacred]

</details>

See [CHANGELOG.md][📌changelog] for a list of releases.

## 📄 License

The gem is available as open source under the terms of
the [MIT](https://github.com/structuredmerge/structuredmerge-ruby/blob/main/MIT.md) [![License: MIT][📄license-img]][📄license-ref].

### © Copyright

See [LICENSE.md][📄license] for the official copyright notice.

<details markdown="1">
<summary>Copyright holders</summary>

- Copyright (c) 2026 Erik Berlin
- Copyright (c) 2026 Peter H. Boling

</details>

### Please give the project a star ⭐ ♥.

Many parts of this project are actively managed by a [kettle-jem](https://github.com/structuredmerge/structuredmerge-ruby/tree/main/gems/kettle-jem) smart template utilizing [StructuredMerge.org](https://structuredmerge.org) merge contracts.

If this project helps you, please consider supporting the maintainer. This is not gated on the project's license; it appears in every README:

[![Sponsor kettle-dev/kettle-jem on Open Source Collective][🖇osc-all-bottom-img]][🖇osc] 💌 [![Sponsor me on GitHub Sponsors][🖇sponsor-bottom-img]][🖇sponsor] 💌 [![Sponsor me on Liberapay][⛳liberapay-bottom-img]][⛳liberapay] 💌 [![Donate on PayPal][🖇paypal-bottom-img]][🖇paypal] 💌 [![Buy me a coffee][🖇buyme-small-img]][🖇buyme] 💌 [![Donate at ko-fi.com][🖇kofi-img]][🖇kofi]

I use [Cloudroom][🖇cloudroom], an agentic AI coding environment, every day. It's the first AI product that made me say "shut up and take my money."
If you sign up with [my referral link][🖇cloudroom], I receive a share of your subscription for as long as you stay subscribed, at no extra cost to you.

[🖇cloudroom]: https://go.cloudroom.dev/u9f53f181a

Thanks for RTFM. ☺️

[⛳liberapay-img]: https://img.shields.io/liberapay/goal/pboling.svg?logo=liberapay&color=a51611&style=flat
[⛳liberapay-bottom-img]: https://img.shields.io/liberapay/goal/pboling.svg?style=for-the-badge&logo=liberapay&color=a51611
[⛳liberapay]: https://liberapay.com/pboling/donate
[🖇osc-all-img]: https://img.shields.io/opencollective/all/kettle-dev
[🖇osc-sponsors-img]: https://img.shields.io/opencollective/sponsors/kettle-dev
[🖇osc-backers-img]: https://img.shields.io/opencollective/backers/kettle-dev
[🖇osc-backers]: https://opencollective.com/kettle-dev#backer
[🖇osc-backers-i]: https://opencollective.com/kettle-dev/backers/badge.svg?style=flat
[🖇osc-sponsors]: https://opencollective.com/kettle-dev#sponsor
[🖇osc-sponsors-i]: https://opencollective.com/kettle-dev/sponsors/badge.svg?style=flat
[🖇osc-all-bottom-img]: https://img.shields.io/opencollective/all/kettle-dev?style=for-the-badge
[🖇osc-sponsors-bottom-img]: https://img.shields.io/opencollective/sponsors/kettle-dev?style=for-the-badge
[🖇osc-backers-bottom-img]: https://img.shields.io/opencollective/backers/kettle-dev?style=for-the-badge
[🖇osc]: https://opencollective.com/kettle-dev
[🖇sponsor-img]: https://img.shields.io/badge/Sponsor_Me!-pboling.svg?style=social&logo=github
[🖇sponsor-bottom-img]: https://img.shields.io/badge/Sponsor_Me!-pboling-blue?style=for-the-badge&logo=github
[🖇sponsor]: https://github.com/sponsors/pboling
[🖇kofi-img]: https://img.shields.io/badge/ko--fi-%E2%9C%93-a51611.svg?style=flat
[🖇kofi]: https://ko-fi.com/pboling
[🖇buyme-small-img]: https://img.shields.io/badge/buy_me_a_coffee-%E2%9C%93-a51611.svg?style=flat
[🖇buyme-img]: https://img.buymeacoffee.com/button-api/?text=Buy%20me%20a%20latte&emoji=&slug=pboling&button_colour=FFDD00&font_colour=000000&font_family=Cookie&outline_colour=000000&coffee_colour=ffffff
[🖇buyme]: https://www.buymeacoffee.com/pboling
[🖇paypal-img]: https://img.shields.io/badge/donate-paypal-a51611.svg?style=flat&logo=paypal
[🖇paypal-bottom-img]: https://img.shields.io/badge/donate-paypal-a51611.svg?style=for-the-badge&logo=paypal&color=0A0A0A
[🖇paypal]: https://www.paypal.com/paypalme/peterboling
[🖇floss-funding.dev]: https://floss-funding.dev
[🖇floss-funding-gem]: https://github.com/galtzo-floss/floss_funding
[✉️discord-invite]: https://discord.gg/3qme4XHNKN
[✉️discord-invite-img-ftb]: https://img.shields.io/discord/1373797679469170758?style=for-the-badge&logo=discord
[✉️ruby-friends-img]: https://img.shields.io/badge/daily.dev-%F0%9F%92%8E_Ruby_Friends-0A0A0A?style=for-the-badge&logo=dailydotdev&logoColor=white
[✉️ruby-friends]: https://app.daily.dev/squads/rubyfriends
[✉️ruby-forum-top-img]: https://img.shields.io/discourse/topics?server=https%3A%2F%2Fwww.rubyforum.org&style=flat&logo=discourse&label=Ruby%20Users%20Forum
[✉️ruby-forum-img]: https://img.shields.io/discourse/topics?server=https%3A%2F%2Fwww.rubyforum.org&style=for-the-badge&logo=discourse&label=Ruby%20Users%20Forum
[✉️ruby-forum]: https://www.rubyforum.org/tag/structuredmerge

[✇bundle-group-pattern]: https://gist.github.com/pboling/4564780
[⛳️gem-namespace]: https://github.com/structuredmerge/structuredmerge-ruby/tree/main/gems/kettle-jem
[⛳️namespace-img]: https://img.shields.io/badge/namespace-Kettle::Jem-3C2D2D.svg?style=square&logo=ruby&logoColor=white
[⛳️gem-name]: https://clickgems.clickhouse.com/dashboard/kettle-jem
[⛳️name-img]: https://img.shields.io/badge/name-kettle--jem-3C2D2D.svg?style=square&logo=rubygems&logoColor=red
[⛳️tag-img]: https://img.shields.io/github/tag/structuredmerge/structuredmerge-ruby.svg
[⛳️tag]: https://github.com/structuredmerge/structuredmerge-ruby/releases
[🚂maint-blog]: http://www.railsbling.com/tags/kettle-jem
[🚂maint-blog-img]: https://img.shields.io/badge/blog-railsbling-0093D0.svg?style=for-the-badge&logo=rubyonrails&logoColor=orange
[🚂maint-contact]: http://www.railsbling.com/contact
[🚂maint-contact-img]: https://img.shields.io/badge/Contact-Maintainer-0093D0.svg?style=flat&logo=rubyonrails&logoColor=red
[💖🖇linkedin]: http://www.linkedin.com/in/peterboling
[💖🖇linkedin-img]: https://img.shields.io/badge/LinkedIn-Profile-0B66C2?style=flat&logo=newjapanprowrestling
[💖✌️wellfound]: https://wellfound.com/u/peter-boling
[💖✌️wellfound-img]: https://img.shields.io/badge/peter--boling-orange?style=flat&logo=wellfound
[💖💲crunchbase]: https://www.crunchbase.com/person/peter-boling
[💖💲crunchbase-img]: https://img.shields.io/badge/peter--boling-purple?style=flat&logo=crunchbase
[💖🐘ruby-mast]: https://ruby.social/@galtzo
[💖🐘ruby-mast-img]: https://img.shields.io/mastodon/follow/109447111526622197?domain=https://ruby.social&style=flat&logo=mastodon&label=Ruby%20@galtzo
[💖🦋bluesky]: https://bsky.app/profile/galtzo.com
[💖🦋bluesky-img]: https://img.shields.io/badge/@galtzo.com-0285FF?style=flat&logo=bluesky&logoColor=white
[💖🌳linktree]: https://linktr.ee/galtzo
[💖🌳linktree-img]: https://img.shields.io/badge/galtzo-purple?style=flat&logo=linktree
[💖💁🏼‍♂️devto]: https://dev.to/galtzo
[💖💁🏼‍♂️devto-img]: https://img.shields.io/badge/dev.to-0A0A0A?style=flat&logo=devdotto&logoColor=white
[💖💁🏼‍♂️aboutme]: https://about.me/peter.boling
[💖💁🏼‍♂️aboutme-img]: https://img.shields.io/badge/about.me-0A0A0A?style=flat&logo=aboutme&logoColor=white
[💖🧊berg]: https://codeberg.org/pboling
[💖🐙hub]: https://github.org/pboling
[💖🛖hut]: https://sr.ht/~galtzo/
[💖🧪lab]: https://gitlab.com/pboling
[👨🏼‍🏫expsup-upwork]: https://www.upwork.com/freelancers/~014942e9b056abdf86?mp_source=share
[👨🏼‍🏫expsup-upwork-img]: https://img.shields.io/badge/UpWork-13544E?style=for-the-badge&logo=Upwork&logoColor=white
[👨🏼‍🏫expsup-codementor]: https://www.codementor.io/peterboling?utm_source=github&utm_medium=button&utm_term=peterboling&utm_campaign=github
[👨🏼‍🏫expsup-codementor-img]: https://img.shields.io/badge/CodeMentor-Get_Help-1abc9c?style=for-the-badge&logo=CodeMentor&logoColor=white
[💁🏼‍♂️peterboling]: http://www.peterboling.com
[🚂railsbling]: http://www.railsbling.com
[📜src-gl-img]: https://img.shields.io/badge/GitLab-FBA326?style=for-the-badge&logo=Gitlab&logoColor=orange
[📜src-gl]: https://gitlab.com/structuredmerge/structuredmerge-ruby/-/tree/main/gems/kettle-jem
[📜src-cb-img]: https://img.shields.io/badge/CodeBerg-4893CC?style=for-the-badge&logo=CodeBerg&logoColor=blue
[📜src-cb]: https://codeberg.org/structuredmerge/structuredmerge-ruby/src/branch/main/gems/kettle-jem
[📜src-gh-img]: https://img.shields.io/badge/GitHub-238636?style=for-the-badge&logo=GitHub&logoColor=green
[📜src-gh]: https://github.com/structuredmerge/structuredmerge-ruby/tree/main/gems/kettle-jem
[📜docs-cr-rd-img]: https://img.shields.io/badge/RubyDoc-Current_Release-943CD2?style=for-the-badge&logo=readthedocs&logoColor=white
[📜docs-head-rd-img]: https://img.shields.io/badge/YARD_on_Galtzo.com-HEAD-943CD2?style=for-the-badge&logo=readthedocs&logoColor=white
[📜gl-wiki]: https://gitlab.com/structuredmerge/structuredmerge-ruby/-/wikis/home
[📜gh-wiki]: https://github.com/structuredmerge/structuredmerge-ruby/wiki
[📜gl-wiki-img]: https://img.shields.io/badge/wiki-gitlab-943CD2.svg?style=for-the-badge&logo=gitlab&logoColor=white
[📜gh-wiki-img]: https://img.shields.io/badge/wiki-github-943CD2.svg?style=for-the-badge&logo=github&logoColor=white
[👽dl-rank]: https://clickgems.clickhouse.com/dashboard/kettle-jem
[👽dl-ranki]: https://img.shields.io/gem/dt/kettle-jem.svg
[👽version]: https://clickgems.clickhouse.com/dashboard/kettle-jem
[👽versioni]: https://img.shields.io/gem/v/kettle-jem.svg
[🏀qlty-mnt]: https://qlty.sh/gh/structuredmerge/projects/structuredmerge-ruby
[🏀qlty-mnti]: https://qlty.sh/gh/structuredmerge/projects/structuredmerge-ruby/maintainability.svg
[🏀qlty-cov]: https://qlty.sh/gh/structuredmerge/projects/structuredmerge-ruby/metrics/code?sort=coverageRating
[🏀qlty-covi]: https://qlty.sh/gh/structuredmerge/projects/structuredmerge-ruby/coverage.svg
[🏀codecov]: https://codecov.io/gh/structuredmerge/structuredmerge-ruby
[🏀codecovi]: https://codecov.io/gh/structuredmerge/structuredmerge-ruby/graph/badge.svg
[🏀coveralls]: https://coveralls.io/github/structuredmerge/structuredmerge-ruby?branch=main
[🏀coveralls-img]: https://coveralls.io/repos/github/structuredmerge/structuredmerge-ruby/badge.svg?branch=main
[🚎2-cov-wf]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--coverage.yml
[🚎2-cov-wfi]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--coverage.yml/badge.svg
[🚎3-hd-wf]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--heads.yml
[🚎3-hd-wfi]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--heads.yml/badge.svg
[🚎5-st-wf]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--style.yml
[🚎5-st-wfi]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--style.yml/badge.svg
[🚎11-c-wf]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--current.yml
[🚎11-c-wfi]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--current.yml/badge.svg
[🚎12-crh-wf]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--dep-heads.yml
[🚎12-crh-wfi]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--dep-heads.yml/badge.svg
[🚎13-🔒️-wf]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--locked_deps.yml
[🚎13-🔒️-wfi]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--locked_deps.yml/badge.svg
[🚎14-🔓️-wf]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--unlocked_deps.yml
[🚎14-🔓️-wfi]: https://github.com/structuredmerge/structuredmerge-ruby/actions/workflows/kettle-jem--unlocked_deps.yml/badge.svg
[💎ruby-c-i]: https://img.shields.io/badge/Ruby-current-CC342D?style=for-the-badge&logo=ruby&logoColor=green
[💎ruby-headi]: https://img.shields.io/badge/Ruby-HEAD-CC342D?style=for-the-badge&logo=ruby&logoColor=blue
[🤝gh-issues]: https://github.com/structuredmerge/structuredmerge-ruby/issues
[🤝gh-pulls]: https://github.com/structuredmerge/structuredmerge-ruby/pulls
[🤝gl-issues]: https://gitlab.com/structuredmerge/structuredmerge-ruby/-/issues
[🤝gl-pulls]: https://gitlab.com/structuredmerge/structuredmerge-ruby/-/merge_requests
[🤝cb-issues]: https://codeberg.org/structuredmerge/structuredmerge-ruby/issues
[🤝cb-pulls]: https://codeberg.org/structuredmerge/structuredmerge-ruby/pulls
[🤝cb-donate]: https://donate.codeberg.org/
[🤝contributing]: https://github.com/structuredmerge/structuredmerge-ruby/blob/main/CONTRIBUTING.md
[🏀codecov-g]: https://codecov.io/gh/structuredmerge/structuredmerge-ruby/graph/badge.svg
[🖐contrib-rocks]: https://contrib.rocks
[🖐contributors]: https://github.com/structuredmerge/structuredmerge-ruby/graphs/contributors
[🖐contributors-img]: https://contrib.rocks/image?repo=structuredmerge/structuredmerge-ruby
[🚎contributors-gl]: https://gitlab.com/structuredmerge/structuredmerge-ruby/-/graphs/main
[🪇conduct]: https://github.com/structuredmerge/structuredmerge-ruby/blob/main/CODE_OF_CONDUCT.md
[🪇conduct-img]: https://img.shields.io/badge/Contributor_Covenant-3.0-259D6C.svg
[📌pvc]: http://guides.rubygems.org/patterns/#pessimistic-version-constraint
[📌semver]: https://semver.org/spec/v2.0.0.html
[📌semver-img]: https://img.shields.io/badge/semver-2.0.0-259D6C.svg?style=flat
[📌semver-breaking]: https://github.com/semver/semver/issues/716#issuecomment-869336139
[📌major-versions-not-sacred]: https://tom.preston-werner.com/2022/05/23/major-version-numbers-are-not-sacred.html
[📌changelog]: https://github.com/structuredmerge/structuredmerge-ruby/blob/main/CHANGELOG.md
[📗keep-changelog]: https://keepachangelog.com/en/1.0.0/
[📗keep-changelog-img]: https://img.shields.io/badge/keep--a--changelog-1.0.0-34495e.svg?style=flat
[📌gitmoji]: https://gitmoji.dev
[📌gitmoji-img]: https://img.shields.io/badge/gitmoji_commits-%20%F0%9F%98%9C%20%F0%9F%98%8D-34495e.svg?style=flat-square
[🧮kloc]: https://www.youtube.com/watch?v=dQw4w9WgXcQ
[🧮kloc-img]: https://img.shields.io/badge/KLOC-13.788-FFDD67.svg?style=for-the-badge&logo=YouTube&logoColor=blue
[🔐security]: https://github.com/structuredmerge/structuredmerge-ruby/blob/main/SECURITY.md
[🔐security-img]: https://img.shields.io/badge/security-policy-259D6C.svg?style=flat
[📄copyright-notice-explainer]: https://opensource.stackexchange.com/questions/5778/why-do-licenses-such-as-the-mit-license-specify-a-single-year
[📄license]: LICENSE.md
[📄license-ref]: https://github.com/structuredmerge/structuredmerge-ruby/blob/main/MIT.md
[📄license-img]: https://img.shields.io/badge/License-MIT-259D6C.svg
[📄license-compat]: https://www.apache.org/legal/resolved.html#category-a
[📄license-compat-img]: https://img.shields.io/badge/Apache_Compatible:_Category_A-%E2%9C%93-259D6C.svg?style=flat&logo=Apache

[⚔️duel]: https://github.com/sferik/duel-ruby
[⚔️duel-img]: https://raw.githubusercontent.com/sferik/duel-ruby/main/assets/badge.svg
[📄ilo-declaration]: https://www.ilo.org/declaration/lang--en/index.htm
[📄ilo-declaration-img]: https://img.shields.io/badge/ILO_Fundamental_Principles-✓-259D6C.svg?style=flat
[🚎yard-current]: http://rubydoc.info/gems/kettle-jem
[🚎yard-head]: https://kettle-jem.galtzo.com
[💎stone_checksums]: https://github.com/galtzo-floss/stone_checksums
[💎SHA_checksums]: https://gitlab.com/structuredmerge/structuredmerge-ruby/-/tree/main/checksums
[💎rlts]: https://github.com/rubocop-lts/rubocop-lts
[💎rlts-img]: https://img.shields.io/badge/code_style_&_linting-rubocop--lts-34495e.svg?plastic&logo=ruby&logoColor=white
[💎appraisal2]: https://github.com/appraisal-rb/appraisal2
[💎appraisal2-img]: https://img.shields.io/badge/appraised_by-appraisal2-34495e.svg?plastic&logo=ruby&logoColor=white
[💎d-in-dvcs]: https://railsbling.com/posts/dvcs/put_the_d_in_dvcs/

<!-- kettle-jem:metadata:start -->

| Field | Value |
|---|---|
| Package | kettle-jem |
| Description | 🔮 Kettle::Jem provides gem scaffolding, templating, and setup automation using the *-merge gem family for AST-based file merging and token-resolver for template token resolution. Includes MergerConfig presets, YAML recipes, and a complete gem template scaffold. |
| Homepage | https://github.com/structuredmerge/structuredmerge-ruby |
| Source | https://github.com/structuredmerge/structuredmerge-ruby |
| License | `MIT` |
| Funding | https://github.com/sponsors/pboling, https://ko-fi.com/pboling, https://liberapay.com/pboling/donate, https://opencollective.com/kettle-dev, https://thanks.dev/u/gh/pboling, https://www.buymeacoffee.com/pboling |

<!-- kettle-jem:metadata:end -->
