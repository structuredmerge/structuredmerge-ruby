# frozen_string_literal: true

require "gem_mine"
require "tmpdir"
require "kettle/jem"

setup do
  @tmpdir = Dir.mktmpdir("kettle-jem-duel")
  @project_root = File.join(@tmpdir, "duel-sample")
  GemMine.scaffold("duel-sample", root: @project_root, build: false, install: false, git: true)
  File.write(File.join(@project_root, "README.md"), "# Duel Sample\n")
  File.write(File.join(@project_root, "CHANGELOG.md"), "# Changelog\n\n## [Unreleased]\n")
  @only = %w[
    README.md
    Rakefile
    .gitignore
    .rspec
    .rubocop.yml
    .github/workflows/current.yml
    .github/workflows/platforms.yml
  ].freeze
  # Bootstrap config and apply once so the benchmark measures steady-state
  # planning and the warm checksum-hit fast-path.
  Kettle::Jem.setup_project(@project_root)
  Kettle::Jem.apply_project(@project_root, run_options: {skip_changelog: true, accept: true, only: @only})
end

teardown { GemMine.clean(@tmpdir) }

duel "plan_project: steady-state templated gem" do
  Kettle::Jem.plan_project(@project_root, run_options: {only: @only})
end

duel "apply_project: warm no-op checksum fast-path" do
  Kettle::Jem.apply_project(@project_root, run_options: {skip_changelog: true, accept: true, only: @only})
end
