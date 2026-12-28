# frozen_string_literal: true

require_relative "spec_helper"

RUBY_MERGE = ::Ruby::Merge

# These structural value objects are shared by the examples below and must be
# defined outside the RSpec example-group block.
RubyMergeSpecSpan = Struct.new(:start_row, :start_col, :end_row, :end_col, keyword_init: true)
RubyMergeSpecStructureItem = Struct.new(:kind, :name, :span, keyword_init: true)
RubyMergeSpecImportItem = Struct.new(:source, :span, keyword_init: true)
RubyMergeSpecProcessAnalysis = Struct.new(:structure, :imports, keyword_init: true)

# This file is a single fixture-conformance contract by design. Keeping the
# examples together makes the fixture paths and backend expectations auditable.
# rubocop:disable Metrics/BlockLength
RSpec.describe "Ruby::Merge" do
  def fixtures_root
    Pathname(__dir__).join("..", "..", "..", "..", "fixtures").expand_path
  end

  def read_json(path)
    Ast::Merge.normalize_value(JSON.parse(path.read))
  end

  def json_ready(value)
    Ast::Merge.json_ready(value)
  end

  def process_item(kind:, name:, start_row:, end_row:)
    RubyMergeSpecStructureItem.new(
      kind: kind,
      name: name,
      span: RubyMergeSpecSpan.new(start_row: start_row, start_col: 0, end_row: end_row, end_col: 3)
    )
  end

  def import_item(source:, start_row:, end_row:)
    RubyMergeSpecImportItem.new(
      source: source,
      span: RubyMergeSpecSpan.new(start_row: start_row, start_col: 0, end_row: end_row, end_col: 14)
    )
  end

  def ruby_parse_result(source, process_analysis)
    {
      ok: true,
      diagnostics: [],
      analysis: RUBY_MERGE.analyze_ruby_document(source, process_analysis: process_analysis),
      policies: []
    }
  end

  it "detects Ruby coverage directive spans in the shared substrate detector" do
    spans = Ruby::Merge::BlockDirectiveDetector.new(
      [
        "# simplecov:disable\n",
        "puts 'hidden'\n",
        "# simplecov:enable\n",
        "# :nocov:\n",
        "puts 'legacy hidden'\n",
        "# :nocov:\n"
      ]
    ).detect_spans

    expect(spans.map { |span| [span.kind, span.start_line, span.end_line] }).to eq(
      [[:nocov, 1, 3], [:nocov, 4, 6]]
    )
  end

  it "filters Ruby directive comments through the shared substrate detector" do
    expect(Ruby::Merge::BlockDirectiveDetector.directive_content?("simplecov:disable")).to be(true)
    expect(Ruby::Merge::BlockDirectiveDetector.directive_content?(":nocov:")).to be(true)
    expect(Ruby::Merge::BlockDirectiveDetector.directive_content?("kettle-jem:freeze")).to be(true)
    expect(Ruby::Merge::BlockDirectiveDetector.directive_content?("@param name [String]")).to be(false)
  end

  it "parses Ruby doc-comment example blocks through shared substrate support" do
    entries = [
      {line: 10, raw: "# Performs work."},
      {line: 11, raw: "# @example [Ruby]"},
      {line: 12, raw: "#   worker.call"},
      {line: 13, raw: "# @param worker [Worker]"}
    ]

    expect(Ruby::Merge::DocCommentSupport.doc_comment_content?("# frozen_string_literal: true")).to be(false)
    expect(Ruby::Merge::DocCommentSupport.doc_comment_content?("# simplecov:disable")).to be(false)
    expect(Ruby::Merge::DocCommentSupport.example_blocks(entries)).to contain_exactly(
      hash_including(
        tag_index: 1,
        tag_line: 11,
        tag_text: "@example [Ruby]",
        body_start_index: 2,
        body_end_index: 3,
        body_entries: [{line: 12, raw: "#   worker.call"}],
        declared_language: "ruby"
      )
    )
  end

  it "detects Ruby magic comment header prefixes through shared substrate support" do
    lines = [
      "#!/usr/bin/env ruby\n",
      "# frozen_string_literal: true\n",
      "# warn_indent: true\n",
      "# warn_indent: false\n",
      "\n",
      "# body comment\n"
    ]

    prefix = Ruby::Merge::MagicCommentSupport.comment_only_prefix_info(lines)

    expect(Ruby::Merge::MagicCommentSupport.magic_comment_type_for_text("# coding: UTF-8")).to eq(:encoding)
    expect(prefix[:header_magic_comment_types]).to eq(
      2 => :frozen_string_literal,
      3 => :warn_indent,
      4 => :warn_indent
    )
    expect(prefix[:duplicate_magic_line_nums]).to contain_exactly(4)
    expect(prefix[:suppressed_line_nums]).to include(1, 2, 3, 4, 5)
  end

  it "does not mix legacy declaration discovery into parser-backed Ruby structure" do
    source = <<~RUBY
      class TemplateOwned
      end

      module LegacyOnly
      end
    RUBY
    process_analysis = RubyMergeSpecProcessAnalysis.new(
      structure: [
        process_item(kind: "class", name: "TemplateOwned", start_row: 0, end_row: 1)
      ]
    )

    expect(RUBY_MERGE.collect_ruby_declaration_entries(source, process_analysis: process_analysis)).to contain_exactly(
      hash_including(
        path: "/declarations/TemplateOwned",
        name: "TemplateOwned",
        kind: "class",
        merge_key: "class:TemplateOwned"
      )
    )
    expect(RUBY_MERGE.analyze_ruby_document(source,
      process_analysis: process_analysis).fetch(:owners)).to contain_exactly(
        {
          path: "/declarations/TemplateOwned",
          owner_kind: "declaration",
          match_key: "TemplateOwned"
        }
      )
  end

  it "uses TSLP import records for parser-backed Ruby require owners" do
    source = <<~RUBY
      require "json"
      require "set"
    RUBY
    process_analysis = RubyMergeSpecProcessAnalysis.new(
      structure: [],
      imports: [
        import_item(source: "json", start_row: 0, end_row: 0),
        import_item(source: "set", start_row: 1, end_row: 1)
      ]
    )

    expect(RUBY_MERGE.analyze_ruby_document(source,
      process_analysis: process_analysis).fetch(:owners)).to contain_exactly(
        {
          path: "/requires/0",
          owner_kind: "require",
          match_key: "json"
        },
        {
          path: "/requires/1",
          owner_kind: "require",
          match_key: "set"
        }
      )
  end

  it "conforms to the Ruby family substrate fixtures" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    feature_fixture = read_json(
      fixtures_root.join("diagnostics", "slice-214-ruby-family-feature-profile", "ruby-feature-profile.json")
    )
    backend_fixture = read_json(
      fixtures_root.join(
        "diagnostics",
        "slice-215-ruby-family-backend-feature-profiles",
        "ruby-ruby-backend-feature-profiles.json"
      )
    )
    plan_fixture = read_json(
      fixtures_root.join("diagnostics", "slice-216-ruby-family-plan-contexts", "ruby-ruby-plan-contexts.json")
    )
    manifest_fixture = read_json(
      fixtures_root.join("conformance", "slice-217-ruby-family-manifest", "ruby-family-manifest.json")
    )
    analysis_fixture = read_json(fixtures_root.join("ruby", "slice-218-analysis", "module-owners.json"))
    matching_fixture = read_json(fixtures_root.join("ruby", "slice-219-matching", "path-equality.json"))
    surfaces_fixture = read_json(
      fixtures_root.join("ruby", "slice-220-discovered-surfaces", "doc-comment-surfaces.json")
    )
    child_fixture = read_json(
      fixtures_root.join("ruby", "slice-221-delegated-child-operations", "yard-example-child-operations.json")
    )

    expect(json_ready(RUBY_MERGE.ruby_feature_profile)).to eq(json_ready(feature_fixture[:feature_profile]))
    expect(json_ready(RUBY_MERGE.available_ruby_backends.map(&:to_h))).to eq(
      json_ready([{id: "kreuzberg-language-pack", family: "tree-sitter"}])
    )
    expect(json_ready(TreeHaver::BackendRegistry.fetch("kreuzberg-language-pack")&.to_h)).to eq(
      json_ready({id: "kreuzberg-language-pack", family: "tree-sitter"})
    )
    expect(json_ready(RUBY_MERGE.ruby_backend_feature_profile)).to eq(
      json_ready(backend_fixture[:tree_sitter].merge(family: "ruby", supported_dialects: ["ruby"]))
    )
    expect(json_ready(RUBY_MERGE.ruby_plan_context)).to eq(json_ready(plan_fixture[:tree_sitter]))
    expect(Ast::Merge.conformance_fixture_path(manifest_fixture, "ruby", "analysis")).to eq(
      %w[ruby slice-218-analysis module-owners.json]
    )
    expect(Ast::Merge.conformance_fixture_path(manifest_fixture, "ruby", "merge")).to eq(
      %w[ruby slice-287-merge module-merge.json]
    )

    analysis = RUBY_MERGE.parse_ruby(analysis_fixture[:source], analysis_fixture[:dialect])
    expect(analysis[:ok]).to be(true)
    expected_owners = analysis_fixture.dig(:expected, :owners)
    unless TreeHaver::BackendRegistry.tag_available?(:tslp_ruby_import_records)
      expected_owners = expected_owners.reject do |owner|
        owner[:owner_kind] == "require"
      end
    end
    expect(json_ready(analysis.dig(:analysis, :owners))).to eq(json_ready(expected_owners))

    source_region_fixture = read_json(
      fixtures_root.join("ruby", "slice-977-source-region-analysis", "class-method-source-regions.json")
    )
    source_regions = RUBY_MERGE.ruby_source_regions(source_region_fixture[:source])
    expect(json_ready(source_regions)).to eq(json_ready(source_region_fixture[:expected]))
    file_edge_region_fixture = read_json(
      fixtures_root.join("ruby", "slice-977-source-region-analysis", "file-header-footer-regions.json")
    )
    file_edge_regions = RUBY_MERGE.ruby_source_regions(file_edge_region_fixture[:source])
    expect(json_ready(file_edge_regions)).to eq(json_ready(file_edge_region_fixture[:expected]))

    owner_identity_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-981-source-owner-identity-profile",
        "class-method-identity-profile.json"
      )
    )
    owner_identities = RUBY_MERGE.ruby_source_owner_identity_profile(owner_identity_fixture[:source])
    expect(json_ready(owner_identities)).to eq(json_ready(owner_identity_fixture.dig(:expected, :identities)))

    owner_matching_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-982-duplicate-owner-ordered-matching",
        "duplicate-method-ordered-matching.json"
      )
    )
    owner_matches = RUBY_MERGE.ruby_source_owner_identity_matches(
      owner_matching_fixture[:template],
      owner_matching_fixture[:destination]
    )
    expect(json_ready(owner_matches)).to eq(json_ready(owner_matching_fixture[:expected]))
    ambiguous_identity_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-984-ambiguous-visibility-owner-identity",
        "visibility-duplicate-method-identity.json"
      )
    )
    ambiguous_identity = RUBY_MERGE.ruby_ambiguous_source_owner_identity_report(
      ambiguous_identity_fixture[:source]
    )
    expect(json_ready(ambiguous_identity)).to eq(json_ready(ambiguous_identity_fixture[:expected]))

    rename_detection_fixture = read_json(
      fixtures_root.join("ruby", "slice-985-clean-rename-detection", "clean-method-rename.json")
    )
    rename_detection = RUBY_MERGE.ruby_rename_detection(
      rename_detection_fixture[:template],
      rename_detection_fixture[:destination]
    )
    expect(json_ready(rename_detection)).to eq(json_ready(rename_detection_fixture[:expected]))
    rename_conflict_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-986-rename-plus-edit-conflict",
        "rename-plus-edit-conflict.json"
      )
    )
    rename_conflicts = RUBY_MERGE.ruby_rename_plus_edit_conflicts(
      rename_conflict_fixture[:base],
      rename_conflict_fixture[:template],
      rename_conflict_fixture[:destination]
    )
    expect(json_ready(rename_conflicts)).to eq(json_ready(rename_conflict_fixture[:expected]))
    cross_container_move_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-987-cross-container-method-move",
        "cross-container-method-move.json"
      )
    )
    cross_container_move = RUBY_MERGE.ruby_cross_container_method_move_detection(
      cross_container_move_fixture[:template],
      cross_container_move_fixture[:destination]
    )
    expect(json_ready(cross_container_move)).to eq(json_ready(cross_container_move_fixture[:expected]))

    interstitial_require_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-988-interstitial-require-merge",
        "require-ordering-interstitial-merge.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_interstitial_merge_policy_profile)).to eq(
      json_ready(interstitial_require_fixture.dig(:expected, :policy))
    )
    interstitial_comment_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-989-interstitial-comment-attachment",
        "interstitial-comment-attachment.json"
      )
    )
    interstitial_comments = RUBY_MERGE.ruby_interstitial_comment_attachment_report(
      interstitial_comment_fixture[:source]
    )
    expect(json_ready(interstitial_comments)).to eq(json_ready(interstitial_comment_fixture[:expected]))
    blank_line_fixture = read_json(
      fixtures_root.join("ruby", "slice-990-blank-line-ownership", "blank-line-ownership.json")
    )
    blank_line_ownership = RUBY_MERGE.ruby_blank_line_ownership_report(blank_line_fixture[:source])
    expect(json_ready(blank_line_ownership)).to eq(json_ready(blank_line_fixture[:expected]))
    child_group_profile_fixture = read_json(
      fixtures_root.join("ruby", "slice-992-child-group-profile", "ruby-child-group-profile.json")
    )
    expect(json_ready(RUBY_MERGE.ruby_child_group_profile)).to eq(
      json_ready(child_group_profile_fixture[:expected])
    )

    fallback_policy_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-983-fallback-policy-profile",
        "ruby-fallback-policy-profile.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_fallback_policy_profile)).to eq(
      json_ready(fallback_policy_fixture[:expected])
    )
    fallback_activation_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-993-fallback-activation-report",
        "ruby-fallback-activation-report.json"
      )
    )
    fallback_activation = RUBY_MERGE.ruby_fallback_activation_report(
      reason: fallback_activation_fixture.dig(:expected, :reason),
      scope: fallback_activation_fixture.dig(:expected, :scope)
    )
    expect(json_ready(fallback_activation)).to eq(json_ready(fallback_activation_fixture[:expected]))
    never_worse_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-994-never-worse-fallback-mode",
        "ruby-never-worse-fallback-mode.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_never_worse_fallback_mode)).to eq(
      json_ready(never_worse_fixture[:expected])
    )
    fallback_scope_guard_fixture = read_json(
      fixtures_root.join("ruby", "slice-995-fallback-scope-guard", "ruby-fallback-scope-guard.json")
    )
    fallback_scope_guard = RUBY_MERGE.ruby_fallback_scope_guard_report(
      requested_scope: fallback_scope_guard_fixture.dig(:expected, :requested_scope),
      declared_scope: fallback_scope_guard_fixture.dig(:expected, :declared_scope)
    )
    expect(json_ready(fallback_scope_guard)).to eq(json_ready(fallback_scope_guard_fixture[:expected]))
    validation_profile_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-996-post-merge-validation-profile",
        "ruby-post-merge-validation-profile.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_post_merge_validation_profile)).to eq(
      json_ready(validation_profile_fixture[:expected])
    )
    data_loss_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-997-silent-data-loss-validation",
        "silent-data-loss-validation.json"
      )
    )
    data_loss_validation = RUBY_MERGE.ruby_silent_data_loss_validation_report(
      template_source: data_loss_fixture[:template],
      destination_source: data_loss_fixture[:destination],
      output: data_loss_fixture[:output]
    )
    expect(json_ready(data_loss_validation)).to eq(json_ready(data_loss_fixture[:expected]))
    conflict_diagnostics_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-998-conflict-diagnostics-profile",
        "ruby-conflict-diagnostics-profile.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_conflict_diagnostics_profile)).to eq(
      json_ready(conflict_diagnostics_fixture[:expected])
    )
    formatter_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-999-formatter-adapter-policy",
        "ruby-formatter-adapter-policy.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_formatter_policy_profile)).to eq(
      json_ready(formatter_fixture.dig(:expected, :policy))
    )
    formatter_report = RUBY_MERGE.ruby_formatter_adapter_report(
      pre_format_output: formatter_fixture[:pre_format_output],
      formatted_output: formatter_fixture[:formatted_output],
      policy: formatter_fixture.dig(:expected, :adapter_report, :policy),
      conflict_scope: formatter_fixture.dig(:expected, :adapter_report, :conflict_scope)
    )
    expect(json_ready(formatter_report)).to eq(json_ready(formatter_fixture.dig(:expected, :adapter_report)))
    ast_node_merge_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-1000-ast-node-merge-strategy",
        "ruby-ast-node-merge-strategy.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_ast_node_merge_strategy_profile)).to eq(
      json_ready(ast_node_merge_fixture.dig(:expected, :profile))
    )
    expression_candidate = ast_node_merge_fixture[:expression_level_candidate]
    expression_report = RUBY_MERGE.ruby_ast_node_merge_candidate_report(
      surface: expression_candidate[:surface],
      base: expression_candidate[:base],
      template: expression_candidate[:template],
      destination: expression_candidate[:destination]
    )
    expect(json_ready(expression_report)).to eq(
      json_ready(ast_node_merge_fixture.dig(:expected, :expression_level_report))
    )
    risky_candidate = ast_node_merge_fixture[:risky_reconstruction_candidate]
    risky_report = RUBY_MERGE.ruby_ast_node_merge_candidate_report(
      surface: risky_candidate[:surface],
      base: risky_candidate[:base],
      template: risky_candidate[:template],
      destination: risky_candidate[:destination],
      reconstruction_risk: true
    )
    expect(json_ready(risky_report)).to eq(
      json_ready(ast_node_merge_fixture.dig(:expected, :risky_reconstruction_report))
    )
    vcs_tool_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-1001-vcs-tool-integration",
        "ruby-vcs-tool-integration.json"
      )
    )
    expect(json_ready(RUBY_MERGE.ruby_vcs_tool_integration_profile)).to eq(
      json_ready(vcs_tool_fixture.dig(:expected, :profile))
    )
    invocation = vcs_tool_fixture[:sample_invocation]
    invocation_report = RUBY_MERGE.ruby_vcs_tool_invocation_report(
      host: invocation[:host],
      event: invocation[:event],
      path: invocation[:path],
      timeout_ms: invocation[:timeout_ms]
    )
    expect(json_ready(invocation_report)).to eq(
      json_ready(vcs_tool_fixture.dig(:expected, :invocation_report))
    )

    shadowing_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-960-duplicate-method-shadowing-projection",
        "duplicate-method-shadowing.json"
      )
    )
    shadowing_analysis = RUBY_MERGE.parse_ruby(shadowing_fixture[:source], shadowing_fixture[:dialect])
    expect(shadowing_analysis[:ok]).to be(true)
    expect(json_ready(shadowing_analysis.dig(:analysis, :method_shadowing))).to eq(
      json_ready(shadowing_fixture.dig(:expected, :method_shadowing))
    )
    expect(json_ready(shadowing_analysis.dig(:analysis, :diagnostics))).to eq(
      json_ready(shadowing_fixture.dig(:expected, :diagnostics))
    )

    method_move_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-961-method-move-detection-projection",
        "method-move-detection-projection.json"
      )
    )
    method_move_report = RUBY_MERGE.ruby_method_move_detection(
      method_move_fixture[:template],
      method_move_fixture[:destination],
      method_move_fixture[:dialect]
    )
    method_move_count = method_move_report[:matches].count { |entry| entry[:moved] }
    expect(method_move_report[:strategy]).to eq(method_move_fixture.dig(:expected, :strategy))
    expect(method_move_report.dig(:capability, :name)).to eq(method_move_fixture.dig(:expected, :capability))
    expect(method_move_report.dig(:capability, :enabled)).to eq(method_move_fixture.dig(:expected, :enabled))
    expect(method_move_report.dig(:capability,
      :default_enabled)).to eq(method_move_fixture.dig(:expected, :default_enabled))
    expect(method_move_report.dig(:capability, :requires_stable_node_identity)).to eq(
      method_move_fixture.dig(:expected, :requires_stable_node_identity)
    )
    expect(method_move_report[:matches].length).to eq(method_move_fixture.dig(:expected, :match_count))
    expect(method_move_count).to eq(method_move_fixture.dig(:expected, :move_count))
    expect(method_move_report.dig(:matches, 0,
      :signature)).to eq(method_move_fixture.dig(:expected, :first_moved_signature))
    expect(method_move_report.dig(:matches, 0,
      :from_index)).to eq(method_move_fixture.dig(:expected, :first_moved_from_index))
    expect(method_move_report.dig(:matches, 0,
      :to_index)).to eq(method_move_fixture.dig(:expected, :first_moved_to_index))

    template = RUBY_MERGE.parse_ruby(matching_fixture[:template], matching_fixture[:dialect])
    destination = RUBY_MERGE.parse_ruby(matching_fixture[:destination], matching_fixture[:dialect])
    matching = RUBY_MERGE.match_ruby_owners(template[:analysis], destination[:analysis])
    expected_matches = matching_fixture.dig(:expected, :matched)
    unless TreeHaver::BackendRegistry.tag_available?(:tslp_ruby_import_records)
      expected_matches = expected_matches.reject do |template_path, _destination_path|
        template_path.start_with?("/requires/")
      end
    end
    expect(json_ready(matching[:matched].map { |match| [match[:template_path], match[:destination_path]] })).to eq(
      json_ready(expected_matches)
    )
    expect(json_ready(matching[:unmatched_template])).to eq(json_ready(matching_fixture.dig(:expected,
      :unmatched_template)))
    expect(json_ready(matching[:unmatched_destination])).to eq(
      json_ready(matching_fixture.dig(:expected, :unmatched_destination))
    )

    surfaces_analysis = RUBY_MERGE.parse_ruby(surfaces_fixture[:source], "ruby")
    expect(surfaces_analysis[:ok]).to be(true)
    expect(json_ready(RUBY_MERGE.ruby_discovered_surfaces(surfaces_analysis[:analysis]))).to eq(
      json_ready(surfaces_fixture[:expected])
    )

    child_analysis = RUBY_MERGE.parse_ruby(child_fixture[:source], "ruby")
    expect(child_analysis[:ok]).to be(true)
    expect(
      json_ready(
        RUBY_MERGE.ruby_delegated_child_operations(
          child_analysis[:analysis],
          parent_operation_id: child_fixture[:parent_operation_id]
        )
      )
    ).to eq(json_ready(child_fixture[:expected]))

    grouped_fixture = read_json(
      fixtures_root.join("ruby", "slice-229-projected-child-review-groups", "yard-example-review-groups.json")
    )
    expect(json_ready(Ast::Merge.group_projected_child_review_cases(grouped_fixture[:cases]))).to eq(
      json_ready(grouped_fixture[:expected_groups])
    )

    progress_fixture = read_json(
      fixtures_root.join("ruby", "slice-232-projected-child-review-group-progress", "yard-example-review-progress.json")
    )
    expect(
      json_ready(
        Ast::Merge.summarize_projected_child_review_group_progress(
          progress_fixture[:groups],
          progress_fixture[:resolved_case_ids]
        )
      )
    ).to eq(json_ready(progress_fixture[:expected_progress]))

    ready_fixture = read_json(
      fixtures_root.join("ruby", "slice-235-projected-child-review-groups-ready-for-apply",
        "yard-example-ready-groups.json")
    )
    expect(
      json_ready(
        Ast::Merge.select_projected_child_review_groups_ready_for_apply(
          ready_fixture[:groups],
          ready_fixture[:resolved_case_ids]
        )
      )
    ).to eq(json_ready(ready_fixture[:expected_ready_groups]))

    transport_fixture = read_json(
      fixtures_root.join("ruby", "slice-239-delegated-child-review-transport", "yard-example-review-transport.json")
    )
    expect(
      json_ready(
        Ast::Merge.projected_child_group_review_request(transport_fixture[:group], transport_fixture[:family])
      )
    ).to eq(json_ready(transport_fixture[:expected_request]))
    expect(
      json_ready(
        Ast::Merge.select_projected_child_review_groups_accepted_for_apply(
          transport_fixture[:groups],
          transport_fixture[:family],
          transport_fixture[:decisions]
        )
      )
    ).to eq(json_ready(transport_fixture[:expected_accepted_groups]))

    state_fixture = read_json(
      fixtures_root.join("ruby", "slice-242-delegated-child-review-state", "yard-example-review-state.json")
    )
    expect(
      json_ready(
        Ast::Merge.review_projected_child_groups(
          state_fixture[:groups],
          state_fixture[:family],
          state_fixture[:decisions]
        )
      )
    ).to eq(json_ready(state_fixture[:expected_state]))

    apply_plan_fixture = read_json(
      fixtures_root.join("ruby", "slice-245-delegated-child-apply-plan", "yard-example-apply-plan.json")
    )
    expect(
      json_ready(
        Ast::Merge.delegated_child_apply_plan(
          apply_plan_fixture[:review_state],
          apply_plan_fixture[:family]
        )
      )
    ).to eq(json_ready(apply_plan_fixture[:expected_plan]))

    apply_output_fixture = read_json(
      fixtures_root.join("ruby", "slice-289-delegated-child-apply-output", "yard-example-applied-output.json")
    )
    apply_output_result = RUBY_MERGE.apply_ruby_delegated_child_outputs(
      apply_output_fixture[:source],
      apply_output_fixture[:delegated_operations],
      apply_output_fixture[:apply_plan],
      apply_output_fixture[:applied_children]
    )
    expect(apply_output_result[:ok]).to eq(apply_output_fixture.dig(:expected, :ok))
    expect(apply_output_result[:output]).to eq(apply_output_fixture.dig(:expected, :output))

    nested_merge_fixture = read_json(
      fixtures_root.join("ruby", "slice-291-nested-merge", "yard-example-nested-merge.json")
    )
    nested_merge_result = RUBY_MERGE.merge_ruby_with_nested_outputs(
      nested_merge_fixture[:template],
      nested_merge_fixture[:destination],
      "ruby",
      nested_merge_fixture[:nested_outputs]
    )
    expect(nested_merge_result[:ok]).to eq(nested_merge_fixture.dig(:expected, :ok))
    expect(nested_merge_result[:output]).to eq(nested_merge_fixture.dig(:expected, :output))

    reviewed_nested_merge_fixture = read_json(
      fixtures_root.join("ruby", "slice-299-reviewed-nested-merge", "yard-example-reviewed-nested-merge.json")
    )
    reviewed_nested_merge_result = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs(
      reviewed_nested_merge_fixture[:template],
      reviewed_nested_merge_fixture[:destination],
      "ruby",
      reviewed_nested_merge_fixture[:review_state],
      reviewed_nested_merge_fixture[:applied_children]
    )
    expect(reviewed_nested_merge_result[:ok]).to eq(reviewed_nested_merge_fixture.dig(:expected, :ok))
    expect(reviewed_nested_merge_result[:output]).to eq(reviewed_nested_merge_fixture.dig(:expected, :output))

    review_artifact_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-310-reviewed-nested-review-artifact-application",
        "yard-example-reviewed-nested-review-artifact-application.json"
      )
    )
    replay_result = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_replay_bundle(
      review_artifact_fixture[:template],
      review_artifact_fixture[:destination],
      "ruby",
      review_artifact_fixture[:replay_bundle]
    )
    expect(replay_result[:ok]).to eq(review_artifact_fixture.dig(:expected, :ok))
    expect(replay_result[:output]).to eq(review_artifact_fixture.dig(:expected, :output))
    state_result = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_review_state(
      review_artifact_fixture[:template],
      review_artifact_fixture[:destination],
      "ruby",
      review_artifact_fixture[:review_state]
    )
    expect(state_result[:ok]).to eq(review_artifact_fixture.dig(:expected, :ok))
    expect(state_result[:output]).to eq(review_artifact_fixture.dig(:expected, :output))

    rejection_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-312-reviewed-nested-review-artifact-rejection",
        "yard-example-reviewed-nested-review-artifact-rejection.json"
      )
    )
    replay_rejection = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_replay_bundle(
      rejection_fixture[:template],
      rejection_fixture[:destination],
      "ruby",
      rejection_fixture[:replay_bundle]
    )
    expect(json_ready(replay_rejection)).to eq(json_ready(rejection_fixture[:expected].merge(policies: [])))
    state_rejection = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_review_state(
      rejection_fixture[:template],
      rejection_fixture[:destination],
      "ruby",
      rejection_fixture[:review_state]
    )
    expect(json_ready(state_rejection)).to eq(json_ready(rejection_fixture[:expected_review_state].merge(policies: [])))

    envelope_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-314-reviewed-nested-review-artifact-envelope-application",
        "yard-example-reviewed-nested-review-artifact-envelope-application.json"
      )
    )
    replay_envelope_result = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_replay_bundle_envelope(
      envelope_fixture[:template],
      envelope_fixture[:destination],
      "ruby",
      envelope_fixture[:replay_bundle_envelope]
    )
    expect(replay_envelope_result[:ok]).to eq(envelope_fixture.dig(:expected, :ok))
    expect(replay_envelope_result[:output]).to eq(envelope_fixture.dig(:expected, :output))
    state_envelope_result = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_review_state_envelope(
      envelope_fixture[:template],
      envelope_fixture[:destination],
      "ruby",
      envelope_fixture[:review_state_envelope]
    )
    expect(state_envelope_result[:ok]).to eq(envelope_fixture.dig(:expected, :ok))
    expect(state_envelope_result[:output]).to eq(envelope_fixture.dig(:expected, :output))

    envelope_rejection_fixture = read_json(
      fixtures_root.join(
        "ruby",
        "slice-316-reviewed-nested-review-artifact-envelope-rejection",
        "yard-example-reviewed-nested-review-artifact-envelope-rejection.json"
      )
    )
    replay_envelope_rejection = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_replay_bundle_envelope(
      envelope_rejection_fixture[:template],
      envelope_rejection_fixture[:destination],
      "ruby",
      envelope_rejection_fixture[:replay_bundle_envelope]
    )
    expect(json_ready(replay_envelope_rejection)).to eq(
      json_ready(envelope_rejection_fixture[:expected_replay_bundle].merge(policies: []))
    )
    state_envelope_rejection = RUBY_MERGE.merge_ruby_with_reviewed_nested_outputs_from_review_state_envelope(
      envelope_rejection_fixture[:template],
      envelope_rejection_fixture[:destination],
      "ruby",
      envelope_rejection_fixture[:review_state_envelope]
    )
    expect(json_ready(state_envelope_rejection)).to eq(
      json_ready(envelope_rejection_fixture[:expected_review_state].merge(policies: []))
    )
  end
end
# rubocop:enable Metrics/BlockLength
