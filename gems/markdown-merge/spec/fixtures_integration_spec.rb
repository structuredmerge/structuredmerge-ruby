# frozen_string_literal: true

RSpec.describe Markdown::Merge do
  let(:markdown_merge) { ::Markdown::Merge }

  def fixtures_root
    Pathname(__dir__).join("..", "..", "..", "..", "fixtures").expand_path
  end

  def read_json(path)
    Ast::Merge.normalize_value(JSON.parse(path.read))
  end

  def json_ready(value)
    Ast::Merge.json_ready(value)
  end

  it "conforms to the slice-194 Markdown feature profile fixture" do
    fixture = read_json(
      fixtures_root.join(
        "diagnostics",
        "slice-194-markdown-family-feature-profile",
        "markdown-feature-profile.json"
      )
    )

    expect(json_ready(markdown_merge.markdown_feature_profile)).to eq(json_ready(fixture[:feature_profile]))
  end

  it "conforms to the slice-195 Markdown backend feature profile fixture" do
    fixture = read_json(
      fixtures_root.join(
        "diagnostics",
        "slice-195-markdown-family-backend-feature-profiles",
        "ruby-markdown-backend-feature-profiles.json"
      )
    )

    expected_available_backends = fixture[:available_backends].select do |backend|
      markdown_merge.markdown_backend_available_for_analysis?(backend[:id])
    end
    expect(json_ready(markdown_merge.available_markdown_backends.map(&:to_h))).to eq(json_ready(expected_available_backends))
    expect(json_ready(TreeHaver::BackendRegistry.fetch("kreuzberg-language-pack")&.to_h)).to eq(
      json_ready({id: "kreuzberg-language-pack", family: "tree-sitter"})
    )
    expect(json_ready(markdown_merge.markdown_backend_feature_profile(backend: "kreuzberg-language-pack"))).to eq(
      json_ready(fixture[:tree_sitter].merge(family: "markdown", supported_dialects: ["markdown"]))
    )
  end

  it "conforms to the slice-196 Markdown plan-context fixture" do
    fixture = read_json(
      fixtures_root.join(
        "diagnostics",
        "slice-196-markdown-family-plan-contexts",
        "ruby-markdown-plan-contexts.json"
      )
    )

    expect(json_ready(markdown_merge.markdown_plan_context(backend: "kreuzberg-language-pack"))).to eq(
      json_ready(fixture[:tree_sitter])
    )
  end

  it "conforms to the slice-197 Markdown family manifest fixture" do
    manifest = read_json(
      fixtures_root.join("conformance", "slice-197-markdown-family-manifest", "markdown-family-manifest.json")
    )

    expect(Ast::Merge.conformance_family_feature_profile_path(manifest, "markdown")).to eq(
      %w[diagnostics slice-194-markdown-family-feature-profile markdown-feature-profile.json]
    )
    expect(Ast::Merge.conformance_fixture_path(manifest, "markdown", "analysis")).to eq(
      %w[markdown slice-198-analysis headings-and-code-fences.json]
    )
    expect(Ast::Merge.conformance_fixture_path(manifest, "markdown", "matching")).to eq(
      %w[markdown slice-199-matching path-equality.json]
    )
    expect(Ast::Merge.conformance_fixture_path(manifest, "markdown", "merge")).to eq(
      %w[markdown slice-286-merge section-merge.json]
    )
  end

  it "conforms to the slice-198 Markdown analysis fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(fixtures_root.join("markdown", "slice-198-analysis", "headings-and-code-fences.json"))

    result = markdown_merge.parse_markdown(fixture[:source], fixture[:dialect], backend: "kreuzberg-language-pack")
    expect(result[:ok]).to be(true)
    expect(result.dig(:analysis, :root_kind)).to eq(fixture.dig(:expected, :root_kind))
    expect(json_ready(result.dig(:analysis, :owners))).to eq(
      json_ready(
        fixture.dig(:expected, :owners).map do |owner|
          {
            path: owner[:path],
            owner_kind: owner[:owner_kind],
            match_key: owner[:match_key],
            **(owner[:level] ? {level: owner[:level]} : {}),
            **(owner[:info_string] ? {info_string: owner[:info_string]} : {})
          }
        end
      )
    )
  end

  it "exposes Markdown list items with source spans" do
    source = <<~MARKDOWN
      # Title

      ## Changed

      - First item
        continuation
        - Nested item
      - Second item
    MARKDOWN

    analysis = Markdown::Merge::FileAnalysis.new(source)
    owners = analysis.list_item_owners

    expect(owners.map(&:text)).to include(a_string_including("First item"), a_string_including("Nested item"))
    expect(owners.map(&:depth)).to include(1, 2)
    expect(owners.first.source).to include("- First item\n  continuation")
    expect(owners.first.location.start_line).to eq(5)
  end

  it "conforms to the slice-721 Markdown provider parity fixture for the TSLP backend" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-721-provider-parity",
        "headings-lists-tables-fences-links-frontmatter-comments.json"
      )
    )

    result = markdown_merge.parse_markdown(fixture[:source], fixture[:dialect], backend: "kreuzberg-language-pack")
    owners = result.dig(:analysis, :owners)
    expect(owners.map { |owner| owner[:owner_kind] }).to eq(fixture.dig(:expected, :parse_owner_kinds))
    expect(owners.map { |owner| owner[:match_key] }).to eq(fixture.dig(:expected, :parse_owner_match_keys))

    analysis = TreeHaver.with_backend("kreuzberg-language-pack") do
      Markdown::Merge::FileAnalysis.new(fixture[:source])
    end
    common = fixture.dig(:expected, :structured_owner_common)
    expect(analysis.link_definition_owners.map(&:label)).to eq(common[:link_definitions])
    expect(analysis.html_comment_owners.map(&:text)).to eq(common[:html_comments])
    expect(analysis.inline_reference_owners.map(&:label)).to eq(common[:inline_references])
    expect(analysis.table_row_owners.map(&:source)).to include(*common[:table_rows_include])
  end

  it "conforms to the slice-199 Markdown matching fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(fixtures_root.join("markdown", "slice-199-matching", "path-equality.json"))

    template = markdown_merge.parse_markdown(fixture[:template], fixture[:dialect], backend: "kreuzberg-language-pack")
    destination = markdown_merge.parse_markdown(fixture[:destination], fixture[:dialect],
      backend: "kreuzberg-language-pack")
    result = markdown_merge.match_markdown_owners(template[:analysis], destination[:analysis])

    expect(json_ready(result[:matched].map { |match| [match[:template_path], match[:destination_path]] })).to eq(
      json_ready(fixture.dig(:expected, :matched))
    )
    expect(json_ready(result[:unmatched_template])).to eq(json_ready(fixture.dig(:expected, :unmatched_template)))
    expect(json_ready(result[:unmatched_destination])).to eq(
      json_ready(fixture.dig(:expected, :unmatched_destination))
    )
  end

  it "conforms to the slice-286 Markdown merge fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(fixtures_root.join("markdown", "slice-286-merge", "section-merge.json"))

    result = markdown_merge.merge_markdown(
      fixture[:template],
      fixture[:destination],
      "markdown",
      backend: "kreuzberg-language-pack"
    )
    expect(result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(result[:output]).to eq(fixture.dig(:expected, :output))
  end

  it "keeps destination link definitions unique when the template adds later sections" do
    pending "The core walk matches link definitions per section, so a label defined in two sections stays twice"
    template = <<~MARKDOWN
      # Project

      ## Introduction

      Template introduction.

      ## Template-only section

      Template content.

      [shared]: https://template.example/shared
      [template-only]: https://template.example/only
    MARKDOWN
    destination = <<~MARKDOWN
      # Project

      [shared]: https://destination.example/shared

      ## Introduction

      Destination introduction.
    MARKDOWN

    result = markdown_merge.merge_markdown(template, destination, "markdown", backend: :markly)
    definitions = Markdown::Merge::FileAnalysis.new(result.fetch(:output), backend: :markly).link_definition_owners

    expect(result[:ok]).to be(true)
    expect(definitions.map(&:label)).to include("shared", "template-only")
    expect(definitions.map(&:label).count("shared")).to eq(1)
    expect(definitions.find { |owner| owner.label == "shared" }.url).to eq("https://destination.example/shared")
  end

  it "conforms to the slice-208 embedded-family fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(fixtures_root.join("markdown", "slice-208-embedded-families", "code-fence-families.json"))

    analysis = markdown_merge.parse_markdown(fixture[:source], "markdown", backend: "kreuzberg-language-pack")
    expect(analysis[:ok]).to be(true)
    expect(json_ready(markdown_merge.markdown_embedded_families(analysis[:analysis]))).to eq(
      json_ready(fixture[:expected])
    )
  end

  it "conforms to the slice-212 discovered-surfaces fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(fixtures_root.join("markdown", "slice-212-discovered-surfaces", "fenced-code-surfaces.json"))

    analysis = markdown_merge.parse_markdown(fixture[:source], "markdown", backend: "kreuzberg-language-pack")
    expect(analysis[:ok]).to be(true)
    expect(json_ready(markdown_merge.markdown_discovered_surfaces(analysis[:analysis]))).to eq(
      json_ready(fixture[:expected])
    )
  end

  it "conforms to the slice-213 delegated child-operations fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join("markdown", "slice-213-delegated-child-operations", "fenced-code-child-operations.json")
    )

    analysis = markdown_merge.parse_markdown(fixture[:source], "markdown", backend: "kreuzberg-language-pack")
    expect(analysis[:ok]).to be(true)
    expect(
      json_ready(
        markdown_merge.markdown_delegated_child_operations(
          analysis[:analysis],
          parent_operation_id: fixture[:parent_operation_id]
        )
      )
    ).to eq(json_ready(fixture[:expected]))
  end

  it "conforms to the slice-228 projected child-review groups fixture" do
    fixture = read_json(
      fixtures_root.join("markdown", "slice-228-projected-child-review-groups", "fenced-code-review-groups.json")
    )

    expect(json_ready(Ast::Merge.group_projected_child_review_cases(fixture[:cases]))).to eq(
      json_ready(fixture[:expected_groups])
    )
  end

  it "conforms to the slice-231 projected child-review group progress fixture" do
    fixture = read_json(
      fixtures_root.join("markdown", "slice-231-projected-child-review-group-progress",
        "fenced-code-review-progress.json")
    )

    expect(
      json_ready(
        Ast::Merge.summarize_projected_child_review_group_progress(
          fixture[:groups],
          fixture[:resolved_case_ids]
        )
      )
    ).to eq(json_ready(fixture[:expected_progress]))
  end

  it "conforms to the slice-234 projected child-review groups ready-for-apply fixture" do
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-234-projected-child-review-groups-ready-for-apply",
        "fenced-code-ready-groups.json"
      )
    )

    expect(
      json_ready(
        Ast::Merge.select_projected_child_review_groups_ready_for_apply(
          fixture[:groups],
          fixture[:resolved_case_ids]
        )
      )
    ).to eq(json_ready(fixture[:expected_ready_groups]))
  end

  it "conforms to the slice-238 delegated child review transport fixture" do
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-238-delegated-child-review-transport",
        "fenced-code-review-transport.json"
      )
    )

    expect(
      json_ready(
        Ast::Merge.projected_child_group_review_request(fixture[:group], fixture[:family])
      )
    ).to eq(json_ready(fixture[:expected_request]))
    expect(
      json_ready(
        Ast::Merge.select_projected_child_review_groups_accepted_for_apply(
          fixture[:groups],
          fixture[:family],
          fixture[:decisions]
        )
      )
    ).to eq(json_ready(fixture[:expected_accepted_groups]))
  end

  it "conforms to the slice-241 delegated child review-state fixture" do
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-241-delegated-child-review-state",
        "fenced-code-review-state.json"
      )
    )

    expect(
      json_ready(
        Ast::Merge.review_projected_child_groups(
          fixture[:groups],
          fixture[:family],
          fixture[:decisions]
        )
      )
    ).to eq(json_ready(fixture[:expected_state]))
  end

  it "conforms to the slice-244 delegated child apply-plan fixture" do
    fixture = read_json(
      fixtures_root.join("markdown", "slice-244-delegated-child-apply-plan", "fenced-code-apply-plan.json")
    )

    expect(
      json_ready(
        Ast::Merge.delegated_child_apply_plan(
          fixture[:review_state],
          fixture[:family]
        )
      )
    ).to eq(json_ready(fixture[:expected_plan]))
  end

  it "conforms to the slice-288 delegated child apply-output fixture" do
    fixture = read_json(
      fixtures_root.join("markdown", "slice-288-delegated-child-apply-output", "fenced-code-applied-output.json")
    )

    result = markdown_merge.apply_markdown_delegated_child_outputs(
      fixture[:source],
      fixture[:delegated_operations],
      fixture[:apply_plan],
      fixture[:applied_children]
    )
    expect(result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(result[:output]).to eq(fixture.dig(:expected, :output))
  end

  it "conforms to the slice-290 nested merge fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join("markdown", "slice-290-nested-merge", "fenced-code-nested-merge.json")
    )

    result = markdown_merge.merge_markdown_with_nested_outputs(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:nested_outputs],
      backend: "kreuzberg-language-pack"
    )
    expect(result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(result[:output]).to eq(fixture.dig(:expected, :output))
  end

  it "conforms to the slice-298 reviewed nested merge fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join("markdown", "slice-298-reviewed-nested-merge", "fenced-code-reviewed-nested-merge.json")
    )

    result = markdown_merge.merge_markdown_with_reviewed_nested_outputs(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:review_state],
      fixture[:applied_children],
      backend: "kreuzberg-language-pack"
    )
    expect(result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(result[:output]).to eq(fixture.dig(:expected, :output))
  end

  it "conforms to the slice-309 reviewed nested review artifact application fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-309-reviewed-nested-review-artifact-application",
        "fenced-code-reviewed-nested-review-artifact-application.json"
      )
    )

    replay_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_replay_bundle(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:replay_bundle],
      backend: "kreuzberg-language-pack"
    )
    expect(replay_result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(replay_result[:output]).to eq(fixture.dig(:expected, :output))

    review_state_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_review_state(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:review_state],
      backend: "kreuzberg-language-pack"
    )
    expect(review_state_result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(review_state_result[:output]).to eq(fixture.dig(:expected, :output))
  end

  it "conforms to the slice-311 reviewed nested review artifact rejection fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-311-reviewed-nested-review-artifact-rejection",
        "fenced-code-reviewed-nested-review-artifact-rejection.json"
      )
    )

    replay_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_replay_bundle(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:replay_bundle],
      backend: "kreuzberg-language-pack"
    )
    expect(json_ready(replay_result)).to eq(json_ready(fixture[:expected].merge(policies: [])))

    review_state_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_review_state(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:review_state],
      backend: "kreuzberg-language-pack"
    )
    expect(json_ready(review_state_result)).to eq(json_ready(fixture[:expected_review_state].merge(policies: [])))
  end

  it "conforms to the slice-313 reviewed nested review artifact envelope application fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-313-reviewed-nested-review-artifact-envelope-application",
        "fenced-code-reviewed-nested-review-artifact-envelope-application.json"
      )
    )

    replay_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_replay_bundle_envelope(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:replay_bundle_envelope],
      backend: "kreuzberg-language-pack"
    )
    expect(replay_result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(replay_result[:output]).to eq(fixture.dig(:expected, :output))

    review_state_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_review_state_envelope(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:review_state_envelope],
      backend: "kreuzberg-language-pack"
    )
    expect(review_state_result[:ok]).to eq(fixture.dig(:expected, :ok))
    expect(review_state_result[:output]).to eq(fixture.dig(:expected, :output))
  end

  it "conforms to the slice-315 reviewed nested review artifact envelope rejection fixture" do
    skip_for(
      engine: "ruby",
      versions: "head",
      reason: "Ruby head is permanently unsupported by " \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    fixture = read_json(
      fixtures_root.join(
        "markdown",
        "slice-315-reviewed-nested-review-artifact-envelope-rejection",
        "fenced-code-reviewed-nested-review-artifact-envelope-rejection.json"
      )
    )

    replay_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_replay_bundle_envelope(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:replay_bundle_envelope],
      backend: "kreuzberg-language-pack"
    )
    expect(json_ready(replay_result)).to eq(json_ready(fixture[:expected_replay_bundle].merge(policies: [])))

    review_state_result = markdown_merge.merge_markdown_with_reviewed_nested_outputs_from_review_state_envelope(
      fixture[:template],
      fixture[:destination],
      "markdown",
      fixture[:review_state_envelope],
      backend: "kreuzberg-language-pack"
    )
    expect(json_ready(review_state_result)).to eq(json_ready(fixture[:expected_review_state].merge(policies: [])))
  end
end
