# Typed-core development CI

`current.yml` builds the committed generated Ruby binding from
`structuredmerge/structuredmerge` main. It does not install a fork of Alef or
regenerate bindings. The kernel revision is recorded with the exported artifact.
The kernel's export and verifier scripts must be available on that branch before
this workflow can run hosted; local commits alone do not prove that integration.

Gem-suite, coverage and dependency-HEAD jobs consume the same pre-publication
platform gem. Producer and consumers use Ruby 4.0 on Ubuntu; this is not the full
supported-platform or Ruby-version matrix. The composite installer verifies the
archive and report before a local gem install. Bundler resolves its dependencies,
then an unconditional check compares installed payload bytes and loads the core.
No filename search of a consumer Gemfile can skip that check.

The shared bundle template is copied into the selected gem as `ci_core.gemfile`.
Its location matters: kettle-test discovers the project from the bundle path.
`KETTLE_FAMILY_BUNDLE_GEMFILE` propagates that same bundle to Git subprocess tests.
The `typed-core` action copies the template unless `copy-bundle-template: "false"` is passed; the monorepo
member workflow wrappers (`member-ci`) pass it, because they run the member's own bundle.
Dependency-HEAD mode replaces runtime dependency declarations as before, but the
core itself remains the exact verified artifact. The bundle rejects any prototype
dependency rather than resolving it as an alternative product.

These are installed-artifact development gates, **not registry-install gates**.
They do not establish publication readiness, upstream-only generation, a default
provider change or full language parity. Clean registry installation remains a
separate post-publication gate under the active plan. Do not publish the abandoned
prototype or reintroduce its publication switches to make these jobs pass.

Local workflow checks:

```sh
actionlint .github/workflows/current.yml
python3 -m unittest discover -s .github/tests -v
```

The structural tests complement, not replace, actual artifact installation,
consumer tests and hosted workflow validation. Generated CI bundle lockfiles and
development workspace locks are not release evidence and must not be committed
with local path dependencies.

## Local development and registry selection

Migrated consumers use `STRUCTUREDMERGE_CORE_DEV` for kernel source checkouts, wired through
nomono (`eval_nomono_gems` with `subdirs: {"structuredmerge-core" => "packages/ruby"}`, nomono >= 1.1.18):
false/unset, `0`, `no` or `off` adds no core dependency; true, `1`, `yes` or `on`
uses `$HOME/src/my/structuredmerge/structuredmerge`; another value selects that
kernel directory (relative paths are relative to the home directory). The binding
is under `packages/ruby` and must be compiled before runtime use. This source-path
mode is not installed-artifact validation.

When `STRUCTUREDMERGE_CORE_DEV` is false or unset, no local override is applied
and `structuredmerge-core` resolves from the registry through the gemspec
dependency, like every other `*_DEV` switch. There is no separate registry switch.
The obsolete `STRUCTUREDMERGE_RUST_DEV` and
`STRUCTUREDMERGE_RUST_HOST_PUBLISHED` switches no longer select any dependency.
Every family gem receives the same templated wiring: each depends on `tree_haver`, which
depends on `structuredmerge-core`, so a local core checkout must be selected for all of them
when core is not on the registry. There is no per-gem exception.

## Local family package gate

Run `mise run local-core-package-test` from a clean Ruby family checkout with
`STRUCTUREDMERGE_CORE_DEV` pointing at the core checkout. It builds a platform
gem, checks the installed family dependency graph and Rust parser provenance in
an isolated gem home, and runs the family suites sequentially against that
installed core. It creates disposable detached worktrees for both checkouts and a temporary gem home;
the run can take substantial time and requires the family development dependencies,
the Rust toolchain, a C compiler, and libclang.
Completed member suites are checkpointed under `tmp/core-family-gate`, keyed by
the committed family revision, core package checksum and Ruby runtime. The same
directory also contains a reusable Cargo build cache. Rerunning
the command resumes the remaining members. Use `--checkpoint-dir PATH` to select
a different location. For a focused rerun, pass `--only gem-name[,gem-name]` to
`ruby bin/test_installed_core_family.rb`; the result is explicitly partial and
does not count as a full-family pass. This checks the local package, not a
registry release.
