# frozen_string_literal: true

RSpec.describe Kettle::Jem, "default plugin pre-flight" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  def config_path(root)
    File.join(root, ".structuredmerge", "kettle-jem.yml")
  end

  it "adds kettle-sponsors to a destination plugins list before templating runs" do
    Dir.mktmpdir("kettle-jem-default-plugins") do |root|
      write_tree(root, ".structuredmerge/kettle-jem.yml" => "plugins:\n  - kettle-drift\n")

      added = described_class.send(:ensure_default_plugin_config!, root)

      expect(added).to eq(["kettle-sponsors"])
      expect(YAML.safe_load_file(config_path(root)).fetch("plugins")).to eq(%w[kettle-drift kettle-sponsors])
      expect(described_class.send(:ensure_default_plugin_config!, root)).to be_empty
    end
  end

  it "keeps a default plugin out that the project removed from an applied template" do
    Dir.mktmpdir("kettle-jem-default-plugins-removed") do |root|
      write_tree(root, {
        ".structuredmerge/kettle-jem.yml" => "plugins:\n  - kettle-drift\n",
        ".structuredmerge/kettle-jem.lock" => YAML.dump(
          "applied_templates" => {".structuredmerge/kettle-jem.yml" => ["plugins:", "  - kettle-drift", "  - kettle-sponsors", ""]}
        )
      })

      expect(described_class.send(:ensure_default_plugin_config!, root)).to be_empty
      expect(YAML.safe_load_file(config_path(root)).fetch("plugins")).to eq(%w[kettle-drift])
    end
  end

  it "creates the plugins list when the destination config has none" do
    Dir.mktmpdir("kettle-jem-default-plugins-none") do |root|
      write_tree(root, ".structuredmerge/kettle-jem.yml" => "defaults:\n  preference: template\n")

      described_class.send(:ensure_default_plugin_config!, root)

      expect(YAML.safe_load_file(config_path(root)).fetch("plugins")).to eq(%w[kettle-sponsors])
    end
  end

  it "leaves mapping-style plugin toggles and projects without a config alone" do
    Dir.mktmpdir("kettle-jem-default-plugins-skip") do |root|
      expect(described_class.send(:ensure_default_plugin_config!, root)).to be_empty

      write_tree(root, ".structuredmerge/kettle-jem.yml" => "plugins:\n  kettle-drift: true\n  kettle-sponsors: false\n")
      expect(described_class.send(:ensure_default_plugin_config!, root)).to be_empty
    end
  end
end

RSpec.describe Kettle::Jem, "README CI source for monorepo members" do
  include_context "with isolated kettle-jem environment"

  let(:subproject) { {topology: "monorepo-subproject", local_root: "/monorepo"} }

  it "judges a monorepo member by the monorepo root unless it declares repository.ci: own" do
    expect(described_class.send(:readme_integration_project_root, "/monorepo/gems/a", nil, subproject)).to eq("/monorepo")
    expect(described_class.send(:readme_integration_project_root, "/monorepo/gems/a", nil, subproject, own_ci: true)).to eq("/monorepo/gems/a")
  end

  it "reads the opt-in from repository.ci" do
    expect(described_class.send(:readme_owns_ci?, {"repository" => {"ci" => "own"}})).to be(true)
    expect(described_class.send(:readme_owns_ci?, {"repository" => {"ci" => "root"}})).to be(false)
    expect(described_class.send(:readme_owns_ci?, {})).to be(false)
  end
end

RSpec.describe Kettle::Jem, "obsolete workflow cleanup in monorepo members" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  it "plans deletion of scaffold workflows such as main.yml for the monorepo-subgem profile" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-monorepo-obsolete-workflow", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => "Gem::Specification.new { |spec| spec.name = \"example\"; spec.summary = \"x\"; spec.required_ruby_version = \">= 3.2\" }\n",
        ".github/workflows/main.yml" => "name: Ruby\n"
      })

      plan = described_class.plan_project(root, env: {"KETTLE_JEM_TEMPLATE_PROFILE" => "monorepo-subgem", "KJ_REPOSITORY_TOPOLOGY" => "monorepo-subproject"})

      names = plan.fetch(:recipe_reports).map { |report| report.fetch(:recipe_name) }
      expect(names).to include("github_actions_obsolete_workflow_cleanup_github_workflows_main_yml")
    end
  end
end

RSpec.describe Kettle::Jem, "sponsor buttons in monorepo member READMEs" do
  it "keeps the README-ending section that carries the sponsor-ask buttons when projecting thin member READMEs" do
    template = File.read(File.expand_path("../../lib/kettle/jem/templates/README.md.example", __dir__))
    heading = template[/^### (Please give the project a star.*)$/, 1]

    expect(heading).not_to be_nil
    expect(described_class::MONOREPO_SUBGEM_THIN_README_KEEP_HEADINGS).to include(heading.downcase)
    expect(template[/#{Regexp.escape(heading)}.*\z/m]).to include("💌")
  end
end

RSpec.describe Kettle::Jem, "disabled engine jobs in destination workflows" do
  let(:workflow) do
    <<~YAML
      name: Runtime Deps @ HEAD
      on: push
      jobs:
        ruby:
          runs-on: ubuntu-latest
          steps:
            - run: ruby
        truffleruby:
          runs-on: ubuntu-latest
          steps:
            - run: truffleruby
        jruby:
          runs-on: ubuntu-latest
          steps:
            - run: jruby
    YAML
  end

  it "removes jobs for engines that are no longer enabled, even when only the destination has them" do
    facts = {rubygems: {engines: %w[ruby jruby]}}

    finalized = described_class.send(:finalize_github_workflow_template, workflow, facts, workflow: "dep-heads.yml")

    expect(YAML.safe_load(finalized).fetch("jobs").keys).to eq(%w[ruby jruby])
  end

  it "keeps every job when the engines are not configured" do
    finalized = described_class.send(:finalize_github_workflow_template, workflow, {}, workflow: "dep-heads.yml")

    expect(YAML.safe_load(finalized).fetch("jobs").keys).to eq(%w[ruby truffleruby jruby])
  end
end

RSpec.describe Kettle::Jem, "README compatibility prose follows the enabled engines" do
  # The sentence is a token in the shipped template, resolved by token_resolver from the enabled engines, so
  # rewording the prose cannot disconnect it (a pattern-matching normalizer did, in 43fbe3f08).
  let(:template) { File.read(File.expand_path("../../lib/kettle/jem/templates/README.md.example", __dir__)) }

  it "has the engine clause as a token in the shipped template" do
    expect(template).to include("MRI Ruby {KJ|MIN_RUBY}+{KJ|README:CONCORDANT_ENGINES}.")
  end

  {
    %w[ruby] => "",
    %w[ruby jruby] => ", with concordant releases of JRuby",
    %w[ruby truffleruby] => ", with concordant releases of TruffleRuby",
    %w[ruby jruby truffleruby] => ", with concordant releases of JRuby and TruffleRuby",
    [] => ", with concordant releases of JRuby and TruffleRuby",
    nil => ", with concordant releases of JRuby and TruffleRuby"
  }.each do |engines, expected|
    it "resolves #{engines.inspect} to #{expected.inspect}" do
      expect(described_class.send(:readme_concordant_engines_token, engines)).to eq(expected)
    end
  end

  it "resolves through the real token pipeline to the full sentence" do
    tokens = {"KJ|MIN_RUBY" => "4.0.0", "KJ|README:CONCORDANT_ENGINES" => described_class.send(:readme_concordant_engines_token, %w[ruby])}
    sentence = template[/^The gem's declared runtime compatibility floor[^\n]*$/]

    resolved = described_class.send(:resolve_template_tokens, sentence, tokens, scan_unresolved: true)

    expect(resolved).to eq("The gem's declared runtime compatibility floor is MRI Ruby 4.0.0+.")
  end
end
