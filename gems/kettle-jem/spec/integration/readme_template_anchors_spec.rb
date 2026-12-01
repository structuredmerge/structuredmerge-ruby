# frozen_string_literal: true

# The README pipeline rewrites the shipped template by matching prose, badge strings, labels and markers. When
# the template is reworded, a rule that no longer matches silently does nothing (the engine prose regressed this
# way in 43fbe3f08). Every rule below must still find its anchor in the template that actually ships.
RSpec.describe Kettle::Jem, "README template anchors" do
  let(:template) { File.read(File.expand_path("../../lib/kettle/jem/templates/README.md.example", __dir__)) }
  let(:labels) { template.scan(/^\[([^\]]+)\]:/).flatten.to_set }
  # Badges the template no longer ships on purpose (CodeQL: f93896fe8; license-eye and CodeTriage: 7ae0cb00e;
  # the old Tidelift badge text: 626e91ce2). Their rules remain only to clean destination READMEs that still carry
  # them, and the "legacy cleanup" examples below prove they still work.
  let(:legacy_integrations) { %w[codeql skywalking-eyes] }

  def anchored_labels(list)
    Array(list).select { |label| labels.include?(label) }
  end

  describe "integration badge pruning" do
    described_class::README_INTEGRATION_BADGE_PATTERNS.except("codeql", "skywalking-eyes").each do |integration, patterns|
      patterns.each_with_index do |pattern, index|
        it "matches the #{integration} badge pattern ##{index + 1} somewhere in the template" do
          expect(template).to match(pattern)
        end
      end
    end

    described_class::README_INTEGRATION_LINK_LABELS.except("codeql", "skywalking-eyes").each do |integration, link_labels|
      it "defines at least one #{integration} link label the pruner would delete" do
        expect(anchored_labels(link_labels)).not_to be_empty
      end
    end

    it "no longer ships the legacy integration badges the cleanup rules exist for" do
      legacy_patterns = legacy_integrations.flat_map { |integration| described_class::README_INTEGRATION_BADGE_PATTERNS.fetch(integration) }

      expect(legacy_patterns.none? { |pattern| template.match?(pattern) }).to be(true)
    end

    it "legacy cleanup: still removes a CodeQL badge and its links from an older destination README" do
      readme = "# Gem\n\n[![Ruby][r]] [![CodeQL][🖐codeQL-img]][🖐codeQL]\n\n[r]: https://x\n[🖐codeQL]: https://x/codeql\n[🖐codeQL-img]: https://x/codeql.svg\n"

      pruned = described_class.send(:prune_readme_integration_badges, readme, {missing_integrations: %w[codeql]})

      expect(pruned).not_to include("CodeQL", "codeQL")
    end
  end

  describe "funding badge policies" do
    described_class::README_FUNDING_BADGE_POLICIES.except("tidelift").each do |platform, policy|
      it "keeps the #{platform} badge text the policy removes" do
        expect(policy.fetch(:badges).any? { |badge| template.include?(badge) }).to be(true), "none of #{policy.fetch(:badges).inspect} found"
      end
    end
  end

  describe "single-badge rules" do
    # FOSSA and Duel are injected through tokens whose values are those badge constants.
    {"FOSSA" => "{KJ|README:FOSSA_BADGE}", "DUEL" => "{KJ|README:DUEL_BADGE}"}.each do |name, token|
      it "carries the #{name} token that resolves to the badge the post-processor removes or keeps" do
        expect(template).to include(token)
      end
    end

    it "legacy cleanup: still removes CodeTriage, license-eye and old Tidelift badges from older destination READMEs" do
      legacy = [described_class::README_CODETRIAGE_BADGE, described_class::README_LICENSE_EYE_WORKFLOW_BADGE, described_class::README_FUNDING_BADGE_POLICIES.fetch("tidelift").fetch(:badges).first]
      expect(legacy.none? { |badge| template.include?(badge) }).to be(true)

      removed = described_class.send(:remove_readme_badge_and_refs, "x #{described_class::README_CODETRIAGE_BADGE} y\n", described_class::README_CODETRIAGE_BADGE, described_class::README_CODETRIAGE_LINK_LABELS)
      expect(removed).not_to include("oss-help")
    end

    it "matches the KLOC badge pattern" do
      expect(template).to match(described_class::README_KLOC_BADGE_PATTERN)
    end
  end

  describe "conditional blocks" do
    %w[OPEN_COLLECTIVE NO_OPEN_COLLECTIVE].each do |name|
      it "has paired #{name} start and end markers" do
        expect(template).to include("KJ:#{name}:START").and include("KJ:#{name}:END")
      end
    end

    it "never emits the FUNDING_TIDELIFT block (tidelift shut down; cleanup only)" do
      expect(template).not_to include("KJ:FUNDING_TIDELIFT:START")
      expect(template).not_to include("KJ:FUNDING_TIDELIFT:END")
      expect(template).not_to include("tidelift")
    end
  end

  describe "engine compatibility rows" do
    described_class::ReadmePostProcessor::ENGINE_ROW_PATTERNS.each do |engine, config|
      it "contains the #{engine} row the engine pruner removes" do
        expect(template).to include(config.fetch(:row_prefix))
      end

      it "contains #{engine} badge definitions matching its pruning prefixes" do
        prefixes = config.fetch(:badge_prefixes)
        expect(labels.any? { |label| prefixes.any? { |prefix| label.start_with?(prefix) } }).to be(true)
      end

      it "contains #{engine} workflow references matching its pruning patterns" do
        expect(labels.any? { |label| config.fetch(:ref_prefixes).any? { |pattern| pattern.match?(label) } }).to be(true)
      end
    end

    described_class::ReadmePostProcessor::VERSIONED_ENGINE_COMPATIBILITY_BADGES.each do |badge|
      it "contains the inline #{badge.fetch(:inline)[/\[!\[([^\]]+)\]/, 1]} badge the versioned-engine adder inserts" do
        expect(template).to include(badge.fetch(:badge_definition).split(":", 2).first.strip)
      end
    end
  end

  describe "heading normalizers" do
    it "has the single H1 the project-heading normalizer rewrites, and a synopsis H2 for the logo row" do
      expect(template.scan(/^# /).size).to eq(1)
      expect(template).to match(/^## .*Synopsis\b.*\{KJ\|README:H2_SYNOPSIS_LOGO_ROW\}/)
    end
  end

  describe "monorepo member projection" do
    it "has a heading for every kept section the thin projection depends on" do
      headings = template.scan(/^\#{2,6}\s+(.*)$/).flatten.map { |text| described_class.send(:normalize_readme_heading, text.gsub(/\{KJ\|[^}]+\}/, "")) }
      missing = described_class::MONOREPO_SUBGEM_THIN_README_KEEP_HEADINGS - headings

      expect(missing).to be_empty
    end

    it "links the root documents through the GH_*_URL tokens that already resolve to the monorepo root for members" do
      %w[GH_CHANGELOG_URL GH_CODE_OF_CONDUCT_URL GH_CONTRIBUTING_URL GH_SECURITY_URL].each do |token|
        expect(template).to include("{KJ|README:#{token}}")
      end
    end
  end
end
