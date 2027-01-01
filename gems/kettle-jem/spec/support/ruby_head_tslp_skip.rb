# frozen_string_literal: true

# Ruby head is permanently unsupported by tree_sitter_language_pack's released-ABI-only native gem policy
# (see the repository AGENTS.md). Templating parses YAML, TOML, Markdown and Ruby through the merge gems, whose
# default backend is tree_sitter_language_pack, so every spec that drives templating selects TSLP indirectly and
# must skip on Ruby head. These are the spec files that failed on Ruby head for that reason.
RUBY_HEAD_TSLP_SPEC_FILES = %w[
  spec/cli_spec.rb
  spec/e2e/rubygems_thin_vertical_slice_spec.rb
  spec/integration/appraisal_helper_and_token_spec.rb
  spec/integration/appraisals_and_gemfile_template_spec.rb
  spec/integration/config_metadata_template_spec.rb
  spec/integration/coverage_template_spec.rb
  spec/integration/duel_template_spec.rb
  spec/integration/gemspec_template_spec.rb
  spec/integration/github_workflow_template_spec.rb
  spec/integration/kettle_dir_and_readme_sponsors_flow_spec.rb
  spec/integration/native_manifest_spec.rb
  spec/integration/readme_changelog_template_spec.rb
  spec/integration/recipe_planning_spec.rb
  spec/integration/remembered_template_spec.rb
  spec/integration/shim_profile_spec.rb
  spec/integration/structural_merge_template_spec.rb
  spec/integration/template_bootstrap_spec.rb
  spec/kettle/jem_template_markdown_merge_spec.rb
  spec/release_packaging_spec.rb
  spec/require_boundary_spec.rb
  spec/self_test_task_spec.rb
  spec/system/bundle_gem_scaffold_spec.rb
  spec/system/install_orchestration_spec.rb
  spec/template_version_gem_bootstrap_spec.rb
].freeze

RSpec.configure do |config|
  config.define_derived_metadata(file_path: %r{/(?:#{RUBY_HEAD_TSLP_SPEC_FILES.map { |path| Regexp.escape(path) }.join("|")})\z}) do |metadata|
    metadata[:tslp_backed] = true
  end

  config.before(:each, :tslp_backed) do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by tree_sitter_language_pack's released-ABI-only native gem policy"
    )
  end
end
