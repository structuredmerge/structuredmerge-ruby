# frozen_string_literal: true

RSpec.describe Kettle::Jem::MemberWorkflowWrappers do
  let(:workflow) do
    <<~YAML
      name: Heads
      on:
        push:
          branches: [main]
        pull_request:
          branches: ['*']
        workflow_dispatch:
      jobs:
        test:
          runs-on: ubuntu-latest
          env:
            BUNDLE_GEMFILE: ${{ github.workspace }}/Appraisal.root.gemfile
          steps:
            - uses: actions/checkout@v4
            - uses: appraisal-rb/setup-ruby-flash@v2
              with:
                bundler-cache: true
            - uses: actions/cache@v4
              with:
                path: .rspec_status
                key: k-${{hashFiles('**/Gemfile.lock','Appraisal.root.gemfile','gemfiles/**/*.gemfile')}}
            - uses: codecov/codecov-action@v7
              with:
                files: coverage/lcov.info,coverage/coverage.xml
            - run: bundle exec kettle-test
    YAML
  end

  let(:wrapped) { YAML.safe_load(described_class.wrap(workflow, member: "kettle-jem", member_dir: "gems/kettle-jem", wrapper: "kettle-jem--heads.yml"), aliases: false) }

  it "scopes triggers to the member's paths and keeps manual dispatch" do
    triggers = wrapped.fetch("on")
    expect(triggers.fetch("push").fetch("paths")).to eq(["gems/kettle-jem/**", ".github/workflows/kettle-jem--heads.yml"])
    expect(triggers.fetch("pull_request").fetch("paths")).to include("gems/kettle-jem/**")
    expect(triggers).to have_key("workflow_dispatch")
    expect(wrapped.fetch("name")).to eq("Heads [kettle-jem]")
  end

  it "points ruby/setup-ruby at the member directory too" do
    out = described_class.wrap("name: CI\non: push\njobs:\n  t:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: ruby/setup-ruby@v1\n        with:\n          bundler-cache: true\n", member: "kettle-jem", member_dir: "gems/kettle-jem", wrapper: "kettle-jem--ci.yml")
    step = YAML.safe_load(out).dig("jobs", "t", "steps", 0)
    expect(step.dig("with", "working-directory")).to eq("gems/kettle-jem")
  end

  it "keeps the version comment beside each SHA-pinned action" do
    source = <<~YAML
      name: CI
      on: push
      jobs:
        t:
          runs-on: ubuntu-latest
          steps:
            - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
            - uses: ruby/setup-ruby@13841a643d859a0b8166ebb0211afbf488121be4 # v1.346.0
    YAML

    out = described_class.wrap(source, member: "kettle-jem", member_dir: "gems/kettle-jem", wrapper: "kettle-jem--ci.yml")

    expect(out).to include("uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1")
    expect(out).to include("uses: ruby/setup-ruby@13841a643d859a0b8166ebb0211afbf488121be4 # v1.346.0")
    expect(YAML.safe_load(out).dig("jobs", "t", "steps", 0, "uses")).to eq("actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1")
  end

  describe "ci_prelude" do
    let(:prelude) do
      {
        "job" => "./.github/workflows/typed-core.yml",
        "step" => "./.github/actions/member-ci",
        "paths" => [".structuredmerge/core-revision"],
        "env" => {"STRUCTUREDMERGE_DEV" => "${{ github.workspace }}/gems"}
      }
    end
    let(:source) do
      "name: CI\non: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v4\n      - uses: ruby/setup-ruby@v1\n        with:\n          bundler-cache: true\n      - run: bundle exec rake\n  lint:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo no ruby\n"
    end
    let(:doc) { YAML.safe_load(described_class.wrap(source, member: "kettle-jem", member_dir: "gems/kettle-jem", wrapper: "kettle-jem--ci.yml", prelude: prelude)) }

    it "calls the core job once, needs it from Ruby jobs, and runs the member step right after Ruby setup" do
      expect(doc.dig("jobs", "ci-prelude")).to eq("uses" => "./.github/workflows/typed-core.yml")
      expect(doc.dig("jobs", "test", "needs")).to eq(["ci-prelude"])
      steps = doc.dig("jobs", "test", "steps")
      expect(steps[1].dig("with", "bundler-cache")).to be(false)
      expect(steps[2]).to eq("name" => "Monorepo member prelude", "uses" => "./.github/actions/member-ci")
      expect(doc.dig("jobs", "lint")).not_to have_key("needs")
    end

    it "re-runs the wrapper when the prelude's root files change" do
      expect(doc.dig("on", "push", "paths")).to include("gems/kettle-jem/**", ".github/workflows/typed-core.yml", ".github/actions/member-ci/**", ".structuredmerge/core-revision")
    end

    it "merges the prelude env into the jobs that get the prelude only" do
      expect(doc.dig("jobs", "test", "env")).to include("STRUCTUREDMERGE_DEV" => "${{ github.workspace }}/gems")
      expect(doc.dig("jobs", "lint")).not_to have_key("env")
      expect(doc.fetch("env", {})).not_to have_key("STRUCTUREDMERGE_DEV")
    end

    it "skips the core job, but keeps the env and a core-free member step, for workflows listed in except" do
      excepted = prelude.merge("except" => ["heads"])
      expect(described_class.prelude_for(excepted, "heads.yml")).to eq(
        "env" => prelude.fetch("env"),
        "step" => prelude.fetch("step"),
        "step_with" => {"fixtures" => "false", "typed-core" => "false"}
      )
      expect(described_class.prelude_for(excepted, "current.yml")).to eq(excepted)
      expect(described_class.prelude_for(excepted.merge("env" => {}, "step" => nil), "heads.yml")).to be_nil

      reduced = YAML.safe_load(described_class.wrap(source, member: "kettle-jem", member_dir: "gems/kettle-jem", wrapper: "kettle-jem--heads.yml", prelude: described_class.prelude_for(excepted, "heads.yml")))
      steps = reduced.dig("jobs", "test", "steps")
      expect(reduced.dig("jobs", "test", "env")).to include("STRUCTUREDMERGE_DEV" => "${{ github.workspace }}/gems")
      expect(steps[1].dig("with", "bundler-cache")).to be(false)
      expect(steps[2]).to eq("name" => "Monorepo member prelude", "uses" => "./.github/actions/member-ci", "with" => {"fixtures" => "false", "typed-core" => "false"})
      expect(reduced.dig("jobs", "test")).not_to have_key("needs")
      expect(reduced.fetch("jobs")).not_to have_key("ci-prelude")
      expect(reduced.dig("on", "push", "paths")).not_to include(".structuredmerge/core-revision")
    end

    it "skips JRuby and TruffleRuby jobs, which cannot install the native typed core" do
      multi = "name: X\non: push\njobs:\n  ruby:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: ruby/setup-ruby@v1\n  jruby:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: ruby/setup-ruby@v1\n"
      out = YAML.safe_load(described_class.wrap(multi, member: "m", member_dir: "gems/m", wrapper: "m--x.yml", prelude: prelude))
      expect(out.dig("jobs", "ruby", "needs")).to eq(["ci-prelude"])
      expect(out.dig("jobs", "jruby")).not_to have_key("needs")
    end

    it "leaves workflows without a Ruby setup untouched" do
      out = YAML.safe_load(described_class.wrap("name: X\non: push\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n", member: "m", member_dir: "gems/m", wrapper: "m--x.yml", prelude: prelude))
      expect(out.fetch("jobs").keys).to eq(["a"])
    end
  end

  it "scopes shorthand triggers (`on: pull_request`) and keeps a valid `on` key" do
    out = described_class.wrap("name: Review\non: pull_request\njobs:\n  r:\n    runs-on: ubuntu-latest\n    steps:\n      - run: true\n", member: "kettle-jem", member_dir: "gems/kettle-jem", wrapper: "kettle-jem--dependency-review.yml")
    expect(YAML.safe_load(out).fetch("on")).to eq("pull_request" => {"paths" => ["gems/kettle-jem/**", ".github/workflows/kettle-jem--dependency-review.yml"]})
  end

  it "runs from the member directory" do
    expect(wrapped.dig("defaults", "run", "working-directory")).to eq("gems/kettle-jem")
    steps = wrapped.dig("jobs", "test", "steps")
    expect(steps[1].dig("with", "working-directory")).to eq("gems/kettle-jem")
    expect(wrapped.dig("jobs", "test", "env", "BUNDLE_GEMFILE")).to eq("${{ github.workspace }}/gems/kettle-jem/Appraisal.root.gemfile")
  end

  it "prefixes workspace-relative cache, coverage and hashFiles paths but not recursive globs" do
    steps = wrapped.dig("jobs", "test", "steps")
    expect(steps[2].dig("with", "path")).to eq("gems/kettle-jem/.rspec_status")
    expect(steps[2].dig("with", "key")).to eq("k-${{hashFiles('**/Gemfile.lock','gems/kettle-jem/Appraisal.root.gemfile','gems/kettle-jem/gemfiles/**/*.gemfile')}}")
    expect(steps[3].dig("with", "files")).to eq("gems/kettle-jem/coverage/lcov.info,gems/kettle-jem/coverage/coverage.xml")
  end

  it "keeps the coverage summary action's workspace-root output path while scoping other comment files" do
    steps = [
      {"uses" => "irongut/CodeCoverageSummary@v1", "with" => {"filename" => "./coverage/coverage.xml"}},
      {"uses" => "marocchino/sticky-pull-request-comment@v3", "with" => {"path" => "code-coverage-results.md"}},
      {"uses" => "marocchino/sticky-pull-request-comment@v3", "with" => {"path" => "reports/other.md"}}
    ]

    described_class.rewrite!(steps, "gems/kettle-jem")
    expect(steps[0].dig("with", "filename")).to eq("gems/kettle-jem/./coverage/coverage.xml")
    expect(steps[1].dig("with", "path")).to eq("code-coverage-results.md")
    expect(steps[2].dig("with", "path")).to eq("gems/kettle-jem/reports/other.md")

    comment_only = [{"uses" => "marocchino/sticky-pull-request-comment@v3", "with" => {"path" => "code-coverage-results.md"}}]
    described_class.rewrite!(comment_only, "gems/kettle-jem")
    expect(comment_only[0].dig("with", "path")).to eq("gems/kettle-jem/code-coverage-results.md")
  end

  it "wraps every member workflow except repository-level ones, named <member>--<workflow>.yml" do
    expect(described_class.wrapped_workflow?("heads.yml")).to be(true)
    expect(described_class.wrapped_workflow?("ruby-3.4.yml")).to be(true)
    expect(described_class.wrapped_workflow?("templating.yml")).to be(true)
    expect(described_class.wrapped_workflow?("auto-assign.yml")).to be(false)
    expect(described_class.wrapped_workflow?("dependency-review.yml")).to be(false)
    expect(described_class.wrapper_name("kettle-jem", "heads.yml")).to eq("kettle-jem--heads.yml")
  end

  describe "applying to a monorepo checkout" do
    include_context "with isolated kettle-jem environment"

    it "writes root wrappers for member workflows, skips repository-level ones, removes stale ones, and points README badge URLs at them" do
      tmp_root = File.expand_path("../tmp", __dir__)
      FileUtils.mkdir_p(tmp_root)
      Dir.mktmpdir("kettle-jem-wrappers", tmp_root) do |root|
        member = File.join(root, "gems", "demo")
        FileUtils.mkdir_p(File.join(member, ".github", "workflows"))
        FileUtils.mkdir_p(File.join(member, ".structuredmerge"))
        File.write(File.join(member, ".github", "workflows", "heads.yml"), workflow)
        File.write(File.join(member, ".github", "workflows", "auto-assign.yml"), "name: x\non: push\njobs: {}\n")
        File.write(File.join(member, ".structuredmerge", "kettle-jem.yml"), "repository:\n  topology: monorepo-subproject\n  ci: own\n")
        FileUtils.mkdir_p(File.join(root, ".github", "workflows"))
        File.write(File.join(root, ".github", "workflows", "demo--gone.yml"), "stale\n")
        system("git", "init", "-q", root)

        changed = Kettle::Jem.send(:apply_member_workflow_wrappers!, member)

        expect(changed).to contain_exactly(".github/workflows/demo--heads.yml", ".github/workflows/demo--gone.yml")
        expect(File).to exist(File.join(root, ".github", "workflows", "demo--heads.yml"))
        expect(File).not_to exist(File.join(root, ".github", "workflows", "demo--gone.yml"))
        expect(File).not_to exist(File.join(root, ".github", "workflows", "demo--auto-assign.yml"))
        manifest = YAML.safe_load_file(File.join(member, ".kettle", "root_outputs.yml"))
        expect(manifest.fetch("paths")).to eq([".github/workflows/demo--heads.yml"])
        expect(manifest.fetch("removed")).to eq([".github/workflows/demo--gone.yml"])
        expect(Kettle::Jem.send(:apply_member_workflow_wrappers!, member)).to be_empty
        expect(YAML.safe_load_file(File.join(member, ".kettle", "root_outputs.yml")).fetch("removed")).to be_empty
      end
    end

    it "prefixes workflow URLs in README link definitions once" do
      content = "[a]: https://x/actions/workflows/heads.yml\n[b]: https://x/actions/workflows/heads.yml/badge.svg\n[c]: https://x/actions/workflows/auto-assign.yml\n[d]: https://x/actions/workflows/demo--heads.yml\n"
      result = Kettle::Jem.send(:rewrite_own_ci_workflow_urls, content, "demo")
      expect(result).to eq("[a]: https://x/actions/workflows/demo--heads.yml\n[b]: https://x/actions/workflows/demo--heads.yml/badge.svg\n[c]: https://x/actions/workflows/auto-assign.yml\n[d]: https://x/actions/workflows/demo--heads.yml\n")
    end
  end
end
