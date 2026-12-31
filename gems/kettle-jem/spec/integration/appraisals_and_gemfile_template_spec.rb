# frozen_string_literal: true

RSpec.describe Kettle::Jem, "Appraisals and Gemfile templating" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  it "migrates legacy formatter references even when older Ruby remains supported" do
    content = <<~RUBY
      appraise "current" do
        eval_gemfile "modular/rspec_junit_formatter/r3.3/v0.8.gemfile"
        eval_gemfile "modular/custom/r3.3/custom.gemfile"
      end
    RUBY

    result = described_class.send(:migrate_and_prune_appraisal_buckets, content, "3.0")
    expect(result).to include('eval_gemfile "modular/rspec.gemfile"', 'eval_gemfile "modular/custom/r3.3/custom.gemfile"')
    expect(result).not_to include("rspec_junit_formatter/r3.3")
    expect(described_class.send(:migrate_and_prune_appraisal_buckets, result, "3.0")).to eq(result)
  end

  it "prunes only obsolete managed bucket references when the Ruby floor rises" do
    content = <<~RUBY
      appraise "current" do
        eval_gemfile "modular/rspec.gemfile"
        eval_gemfile "modular/rspec_junit_formatter/r3.3/v0.8.gemfile"
        eval_gemfile "modular/rspec_junit_formatter/r3/v0.8.gemfile"
        eval_gemfile "modular/rspec_junit_formatter/r4/v0.8.gemfile"
        eval_gemfile "modular/custom/r3/example.gemfile"
      end
    RUBY

    result = described_class.send(:migrate_and_prune_appraisal_buckets, content, "4.0")
    expect(result.scan('eval_gemfile "modular/rspec.gemfile"').length).to eq(1)
    expect(result).to include('eval_gemfile "modular/rspec_junit_formatter/r4/v0.8.gemfile"', 'eval_gemfile "modular/custom/r3/example.gemfile"')
    expect(result).not_to include("rspec_junit_formatter/r3/")
    expect(result).not_to include("rspec_junit_formatter/r3.3/")
  end

  it "keeps the Ruby 2.x recording templates on floors every Ruby in the lane can resolve" do
    base = project_root.join("lib/kettle/jem/templates/gemfiles/modular/recording")

    expect(File.read(base.join("r2.4/recording.gemfile.example"))).to include('gem "webmock"')
    expect(File.read(base.join("r2.5/recording.gemfile.example"))).to include('gem "vcr"', 'gem "webmock"')
  end

  it "uses canonical formatter buckets for each Ruby series" do
    content = File.read(File.join(described_class::PACKAGED_TEMPLATE_ROOT, "Appraisals.example"))
    blocks = content.scan(/^appraise "([^"]+)" do\n(.*?)^end$/m).to_h
    %w[ruby-2-3 ruby-2-4 ruby-2-5 ruby-2-6 ruby-2-7].each do |name|
      expect(blocks.fetch(name)).to include("rspec_junit_formatter/r2/v0.6.gemfile")
    end
    %w[ruby-3-0 ruby-3-1 ruby-3-2].each do |name|
      expect(blocks.fetch(name)).to include("rspec_junit_formatter/r3.2/v0.6.gemfile")
    end
    %w[ruby-3-3 ruby-3-4].each do |name|
      expect(blocks.fetch(name)).to include("rspec_junit_formatter/r3/v0.8.gemfile")
    end
    %w[head current].each { |name| expect(blocks.fetch(name)).to include("modular/rspec.gemfile") }
  end

  it "retains the formatter bucket containing the floor and prunes older majors" do
    config = {"ruby" => {"test_minimum" => "4.0.0"}, "rubygems" => {"min_ruby" => "4.0.0"}}
    %w[r2/v0.6 r3.2/v0.6 r3/v0.8].each do |variant|
      expect(described_class.send(:skip_packaged_gemfile_template?, "gemfiles/modular/rspec_junit_formatter/#{variant}.gemfile", config)).to be(true)
    end
    expect(described_class.send(:skip_packaged_gemfile_template?, "gemfiles/modular/rspec_junit_formatter/r4/v0.8.gemfile", config)).to be(false)
  end

  it "materializes every formatter bucket referenced by rspec.gemfile and prunes unreferenced older buckets" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    [false, true].each do |existing|
      Dir.mktmpdir("formatter-floor", tmp_root) do |root|
        config = <<~YAML
          rubygems:
            min_ruby: "4.0.0"
          ruby:
            test_minimum: "4.0.0"
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/rspec.gemfile
              - gemfiles/modular/rspec_junit_formatter/r2/v0.6.gemfile
              - gemfiles/modular/rspec_junit_formatter/r3.2/v0.6.gemfile
              - gemfiles/modular/rspec_junit_formatter/r3/v0.8.gemfile
              - gemfiles/modular/rspec_junit_formatter/r4/v0.8.gemfile
        YAML
        files = {".kettle-jem.yml" => config, "example.gemspec" => "Gem::Specification.new { |s| s.name = 'example'; s.version = '1.0' }\n"}
        if existing
          files["gemfiles/modular/rspec_junit_formatter/r2/v0.6.gemfile"] = "# old fork\n"
        end
        write_tree(root, files)
        described_class.apply_project(root, env: {}, run_options: {accept: true})
        expect(File.read(File.join(root, "gemfiles/modular/rspec.gemfile"))).to include("rspec_junit_formatter/r4/v0.8.gemfile")
        %w[r2/v0.6 r3.2/v0.6 r3/v0.8 r4/v0.8].each do |variant|
          path = File.join(root, "gemfiles/modular/rspec_junit_formatter/#{variant}.gemfile")
          expect(File).to exist(path)
          expect(File.read(path)).to include("rspec_junit_formatter")
        end
      end
    end

    Dir.mktmpdir("formatter-floor-unreferenced", tmp_root) do |root|
      config = <<~YAML
        rubygems:
          min_ruby: "4.0.0"
        ruby:
          test_minimum: "4.0.0"
        templates:
          root: packaged
          apply: true
          entries:
            - gemfiles/modular/rspec_junit_formatter/r2/v0.6.gemfile
            - gemfiles/modular/rspec_junit_formatter/r4/v0.8.gemfile
      YAML
      write_tree(root, {
        ".kettle-jem.yml" => config,
        "example.gemspec" => "Gem::Specification.new { |s| s.name = 'example'; s.version = '1.0' }\n",
        "gemfiles/modular/rspec_junit_formatter/r2/v0.6.gemfile" => "# old fork\n"
      })
      described_class.apply_project(root, env: {}, run_options: {accept: true})
      expect(File).to exist(File.join(root, "gemfiles/modular/rspec_junit_formatter/r4/v0.8.gemfile"))
      expect(File).not_to exist(File.join(root, "gemfiles/modular/rspec_junit_formatter/r2/v0.6.gemfile"))
    end
  end

  it "selects the matching standard library bucket for each Ruby series" do
    loader = File.read(File.join(described_class::PACKAGED_TEMPLATE_ROOT, "gemfiles/modular/x_std_libs.gemfile.example"))
    {
      "2.3.8" => "r2.3", "2.4.10" => "r2.4", "2.5.9" => "r2.6",
      "2.6.10" => "r2.6", "2.7.8" => "r2", "3.0.7" => "r3.1",
      "3.1.7" => "r3.1", "3.2.9" => "r3", "3.4.1" => "r3", "4.0.0" => "r4"
    }.each do |version, bucket|
      stub_const("RUBY_VERSION", version)
      receiver = Object.new
      selected = []
      receiver.define_singleton_method(:eval_gemfile) { |path| selected << path }
      receiver.instance_eval(loader)
      expect(selected).to eq(["x_std_libs/#{bucket}/libs.gemfile"]), "Ruby #{version}"
    end
  end

  it "keeps the Ruby 2.x StringIO templates on compatible releases" do
    ruby_24_template = File.read(project_root.join("lib/kettle/jem/templates/gemfiles/modular/stringio/r2.4/v0.0.2.gemfile.example"))
    ruby_25_template = File.read(project_root.join("lib/kettle/jem/templates/gemfiles/modular/stringio/r2/v3.0.gemfile.example"))

    expect(ruby_24_template).to include('gem "stringio"', '"< 3.0"')
    expect(ruby_25_template).to include('gem "stringio"', '"< 3.0.7"')
  end

  it "removes duplicate runtime HEADs from head when dep-heads tests them separately" do
    content = <<~RUBY
      # frozen_string_literal: true

      appraise "head" do
        eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
        # Runtime dependency HEADs
        eval_gemfile "gemfiles/modular/runtime_heads.gemfile"
      end

      appraise "dep-heads" do
        eval_gemfile "gemfiles/modular/runtime_heads.gemfile"
      end
    RUBY

    result = described_class.send(:remove_duplicate_runtime_heads_from_head_appraisal, content)
    blocks = described_class.send(:appraisal_blocks, result).fetch(:blocks)
    head = blocks.fetch("head")
    dep_heads = blocks.fetch("dep-heads")

    expect(head).to include("modular/x_std_libs/r3/libs.gemfile")
    expect(head).not_to include("modular/runtime_heads.gemfile", "Runtime dependency HEADs")
    expect(dep_heads).to include("modular/runtime_heads.gemfile")
  end

  it "applies Appraisals template policy with self-dependency and minimum Ruby pruning" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-appraisals-policy-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "Appraisals" => <<~RUBY,
          # frozen_string_literal: true

          appraise "ruby-2-7" do
            gem "example"
            eval_gemfile "gemfiles/modular/x_std_libs/r2/libs.gemfile"
          end

          appraise "ruby-3-2" do
            gem "example", path: "../example"
            eval_gemfile "gemfiles/modular/x_std_libs/r3/libs.gemfile"
          end

          appraise "coverage" do
            gem "simplecov"
          end
        RUBY
        "template/Appraisals.example" => <<~RUBY
          # frozen_string_literal: true

          appraise "ruby-3-2" do
            eval_gemfile "gemfiles/modular/x_std_libs/r3/libs.gemfile"
          end

          appraise "head" do
            eval_gemfile "gemfiles/modular/recording/r4/recording.gemfile"
          end

          appraise "path-gems" do
            %w[
              example
              support-gem
            ].each do |gem_name|
              gem gem_name, path: "../\#{gem_name}"
            end
          end

          appraise "style" do
            eval_gemfile "gemfiles/modular/style.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      appraisals_report = apply.fetch(:recipe_reports).find do |report|
        report.fetch(:recipe_name) == "template_source_application_Appraisals"
      end
      appraisals_content = appraisals_report.fetch(:final_content)
      fingerprint_payload = described_class.template_input_fingerprint_payload(root, appraisals_report)

      expect(appraisals_content).not_to include('appraise "ruby-2-7"')
      expect(appraisals_content).not_to include('gem "example"')
      expect(appraisals_content).to include('appraise "ruby-3-2"')
      expect(appraisals_content).to include('eval_gemfile "gemfiles/modular/x_std_libs/r3/libs.gemfile"')
      expect(appraisals_content).to include('appraise "head"')
      expect(appraisals_content).not_to include('gem "cgi"')
      expect(appraisals_content).not_to include("modular/recording/")
      expect(appraisals_content).to include('appraise "coverage"')
      expect(appraisals_content).to include('gem "simplecov"')
      expect(appraisals_content).to include('appraise "path-gems"')
      expect(appraisals_content).to include("support-gem")
      expect(appraisals_content).not_to match(/^\s+example$/)
      expect(appraisals_content).to include('appraise "style"')
      expect(fingerprint_payload).to include(appraisals_template_policy_fingerprint_version: 3)
      expect(appraisals_report.dig(:report_envelope, :report, :step_reports, 0, :metadata, :ruby_template_policy)).to include(
        file_type: "appraisals",
        operations: include(
          include(operation: "merge_appraisal_blocks", inserted_appraisals: include("style")),
          include(operation: "delete_self_dependency_declarations", deleted_dependency_count: 2),
          include(operation: "prune_minimum_ruby_appraisals", deleted_appraisals: include("ruby-2-7"))
        )
      )
      expect(File.read(File.join(root, "Appraisals"))).to eq(appraisals_content)
    end
  end

  it "keeps Appraisals recording gemfiles only when configured" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-appraisals-recording-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          workflows:
            recording: true
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "template/Appraisals.example" => <<~RUBY
          # frozen_string_literal: true

          appraise "head" do
            gem "cgi", ">= 0.5"
            eval_gemfile "gemfiles/modular/recording/r4/recording.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      appraisals_report = apply.fetch(:recipe_reports).find do |report|
        report.fetch(:recipe_name) == "template_source_application_Appraisals"
      end
      appraisals_content = appraisals_report.fetch(:final_content)

      expect(appraisals_content).not_to include('gem "cgi"')
      expect(appraisals_content).to include('eval_gemfile "gemfiles/modular/recording/r4/recording.gemfile"')
    end
  end

  it "ports old Appraisals template behavior without losing custom destination blocks" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    contract_case = old_spec_contract.fetch(:cases).fetch(:appraisals_custom_blocks)

    Dir.mktmpdir("kettle-jem-old-appraisals-policy", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 4.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "Appraisals" => <<~RUBY,
          appraise "#{contract_case.fetch(:destination_appraisal)}" do
            gem "local-only"
          end
        RUBY
        "template/Appraisals.example" => <<~RUBY
          appraise "#{contract_case.fetch(:template_appraisal)}" do
            gemfile "gemfiles/ruby_4.0.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Appraisals" }
      appraisals_content = report.fetch(:final_content)

      expect(appraisals_content).to include(%(appraise "#{contract_case.fetch(:template_appraisal)}"))
      expect(appraisals_content).to include(%(appraise "#{contract_case.fetch(:destination_appraisal)}"))
      expect(appraisals_content).to include('gem "local-only"')
      expect(report.dig(:report_envelope, :report, :step_reports, 0, :metadata, :ruby_template_policy, :operations)).to include(
        include(
          operation: "merge_appraisal_blocks",
          inserted_appraisals: include(contract_case.fetch(:template_appraisal)),
          preserved_destination_appraisals: include(contract_case.fetch(:destination_appraisal))
        )
      )
    end
  end

  it "preserves destination additions inside same-named Appraisal blocks" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-appraisals-same-name-merge", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "Appraisals" => <<~RUBY,
          appraise "ruby-3-2" do
            eval_gemfile "modular/activerecord/r3/v8.0.gemfile"
            eval_gemfile("modular/x_std_libs/r3/libs.gemfile")
          end
        RUBY
        "template/Appraisals.example" => <<~RUBY
          appraise "ruby-3-2" do
            eval_gemfile "modular/style.gemfile"
            eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Appraisals" }
      appraisals_content = report.fetch(:final_content)

      expect(appraisals_eval_gemfile_paths(appraisals_content, "ruby-3-2")).to contain_exactly(
        "modular/style.gemfile",
        "modular/activerecord/r3/v8.0.gemfile",
        "modular/x_std_libs/r3/libs.gemfile"
      )
    end
  end

  it "removes legacy standard library gem declarations when an appraisal uses the managed aggregate" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-appraisals-managed-stdlibs", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 4.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "Appraisals" => <<~RUBY,
          appraise "coverage" do
            # Legacy declarations conflict with modular/x_std_libs on Ruby 4.
            gem "mutex_m", "~> 0.2"
            gem "stringio", "~> 3.0"
            gem "benchmark", "~> 0.4", ">= 0.4.1"
            gem "simplecov"
          end
        RUBY
        "template/Appraisals.example" => <<~RUBY
          appraise "coverage" do
            eval_gemfile "modular/coverage.gemfile"
            eval_gemfile "modular/x_std_libs.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Appraisals" }
      appraisals_content = report.fetch(:final_content)

      expect(appraisals_content).to include('eval_gemfile "modular/x_std_libs.gemfile"')
      expect(appraisals_content).to include('gem "simplecov"')
      expect(appraisals_content).not_to include('gem "mutex_m"')
      expect(appraisals_content).not_to include('gem "stringio"')
      expect(appraisals_content).not_to include('gem "benchmark"')
    end
  end

  it "collapses framework appraisals onto standard appraisals without overwriting kept framework gemfiles" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-framework-collapse-kept-gemfiles", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          workflows:
            preset: framework
            framework_matrix:
              dimension: rails
              gem: rails
              gemfile_pattern: "rails_{version}.gemfile"
              workflow: false
              versions:
                - label: "7.2"
                  slug: "7_2"
                  requirement: "~> 7.2.2"
                  standard_appraisal: ruby-3-2
                  env:
                    RAILS_MAJOR_MINOR: "7.2"
          patterns:
            - path: "gemfiles/rails_*.gemfile"
              strategy: keep_destination
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
              - gemfiles/rails_7_2.gemfile
              - .github/workflows/framework-ci.yml
              - .github/workflows/ruby-3.2.yml
        YAML
        "Appraisals" => <<~RUBY,
          appraise "ruby-3-2" do
            eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
          end

          appraise "rails-7-2" do
            gem "combustion", "~> 1.5"
            gem "actionmailer", "~> 7.2.2"
            gem "railties", "~> 7.2.2"
          end
        RUBY
        "gemfiles/rails_7_2.gemfile" => <<~RUBY,
          # This file was generated by Appraisal
          gem "combustion", "~> 1.5"
          gem "actionmailer", "~> 7.2.2"
          gem "railties", "~> 7.2.2"
        RUBY
        "template/Appraisals.example" => <<~RUBY,
          appraise "ruby-3-2" do
            eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
          end
        RUBY
        "template/.github/workflows/framework-ci.yml.example" => "name: Framework CI\n",
        "template/.github/workflows/ruby-3.2.yml.example" => <<~YAML,
          name: Ruby 3.2

          jobs:
            test:
              env:
                BUNDLE_GEMFILE: ${{ github.workspace }}/Appraisal.root.gemfile
              strategy:
                matrix:
                  include:
                    - ruby: "ruby-3.2"
                      appraisal: "ruby-3-2"
                      exec_cmd: "kettle-test"
        YAML
        "template/gemfiles/rails_7_2.gemfile.example" => "gem \"rails\", \"~> 7.2.2\"\n"
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      appraisals_report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Appraisals" }
      appraisals_content = appraisals_report.fetch(:final_content)
      workflow_report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == ".github/workflows/ruby-3.2.yml" }
      workflow_content = workflow_report.fetch(:final_content)

      expect(appraisals_content).not_to include("ENV[")
      expect(appraisals_content).to include('eval_gemfile "rails_7_2.gemfile"')
      expect(appraisals_content).not_to include('appraise "rails-7-2"')
      expect(workflow_content).to include("KJ_FRAMEWORK_MATRIX_GEM: ${{ matrix.KJ_FRAMEWORK_MATRIX_GEM || '' }}")
      expect(workflow_content).to include("RAILS_MAJOR_MINOR: ${{ matrix.RAILS_MAJOR_MINOR || '' }}")
      expect(workflow_content).to include('KJ_FRAMEWORK_MATRIX_GEM: "rails"')
      expect(workflow_content.scan('KJ_FRAMEWORK_MATRIX_GEM: "rails"').size).to eq(1)
      expect(workflow_content).to include('RAILS_MAJOR_MINOR: "7.2"')
      expect(File.read(File.join(root, "gemfiles/rails_7_2.gemfile"))).to include('gem "combustion", "~> 1.5"')
      expect(File).not_to exist(File.join(root, ".github/workflows/framework-ci.yml"))
    end
  end

  it "replaces framework appraisal blocks when configured support gemfiles are removed" do
    content = <<~RUBY
      appraise "rdoc-6-11" do
        eval_gemfile "modular/rdoc/v6_11.gemfile"
        eval_gemfile "modular/documentation.gemfile"
        eval_gemfile "modular/x_std_libs.gemfile"
      end

      appraise "current" do
        eval_gemfile "modular/x_std_libs.gemfile"
      end
    RUBY
    facts = {
      ci: {
        framework_matrix: {
          appraisals: [{
            name: "rdoc-6-11",
            eval_gemfiles: ["modular/rdoc/v6_11.gemfile", "modular/x_std_libs.gemfile"]
          }]
        }
      }
    }

    output = described_class.send(:merge_framework_matrix_appraisals, content, facts)

    expect(appraisals_eval_gemfile_paths(output, "rdoc-6-11")).to contain_exactly(
      "modular/rdoc/v6_11.gemfile",
      "modular/x_std_libs.gemfile"
    )
    expect(appraisals_eval_gemfile_paths(output, "current")).to contain_exactly("modular/x_std_libs.gemfile")
  end

  it "adds configured support gemfiles to standard test Appraisal blocks" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-standard-appraisal-gemfiles", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          appraisal_matrix:
            appraisal_gemfiles:
              - gemfiles/modular/activerecord_support.gemfile
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "template/Appraisals.example" => <<~RUBY
          appraise "current" do
            eval_gemfile "modular/x_std_libs.gemfile"
          end

          appraise "ruby-3-2" do
            eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
          end

          appraise "style" do
            eval_gemfile "modular/style.gemfile"
            eval_gemfile "modular/x_std_libs.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Appraisals" }
      appraisals_content = report.fetch(:final_content)

      expect(appraisals_content).to include(<<~RUBY.strip)
        appraise "current" do
          eval_gemfile "modular/activerecord_support.gemfile"
          eval_gemfile "modular/x_std_libs.gemfile"
        end
      RUBY
      expect(appraisals_content).to include(<<~RUBY.strip)
        appraise "ruby-3-2" do
          eval_gemfile "modular/activerecord_support.gemfile"
          eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
        end
      RUBY
      expect(appraisals_content).not_to include(<<~RUBY.strip)
        appraise "style" do
          eval_gemfile "modular/style.gemfile"
          eval_gemfile "modular/activerecord_support.gemfile"
          eval_gemfile "modular/x_std_libs.gemfile"
        end
      RUBY
    end
  end

  it "manages the default local test bundle separately from Appraisals" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-default-test-bundle", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          test_bundle:
            gemfiles:
              - path: gemfiles/rails_7_2.gemfile
                replaces:
                  - combustion
                  - actionmailer
                  - railties
            gems:
              - name: activerecord
                requirement: "~> 7.2"
          templates:
            root: template
            apply: true
            entries:
              - Gemfile
        YAML
        "Gemfile" => <<~RUBY,
          source "https://gem.coop"

          gemspec

          gem "combustion", "~> 1.5"
          gem "actionmailer", "~> 7.2.2"
          gem "railties", "~> 7.2.2"
          gem "activerecord", "~> 7.1"

          eval_gemfile "gemfiles/modular/style.gemfile"
        RUBY
        "template/Gemfile.example" => <<~RUBY
          source "https://gem.coop"

          gemspec

          eval_gemfile "gemfiles/modular/style.gemfile"
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      content = apply.fetch(:recipe_reports).find { |report| report.fetch(:relative_path) == "Gemfile" }.fetch(:final_content)

      expect(content).to include("# Default local test bundle")
      expect(content).to include('eval_gemfile "gemfiles/rails_7_2.gemfile"')
      expect(content).to include('gem "activerecord", "~> 7.2"')
      expect(content).not_to include('gem "combustion"')
      expect(content).not_to include('gem "actionmailer"')
      expect(content).not_to include('gem "railties"')
      expect(content).not_to include('gem "activerecord", "~> 7.1"')
    end
  end

  it "adds kettle-rb security floors and unfixed advisories to tracked framework-matrix gemfiles" do
    config = {
      "workflows" => {
        "preset" => "framework",
        "framework_matrix" => {
          "dimension" => "activerecord",
          "gem" => "activerecord",
          "gemfile_pattern" => "ar_{version}.gemfile",
          "versions" => [
            "7.0",
            "7.1",
            {"label" => "7.2", "slug" => "7_2", "requirement" => "~> 7.2.3"},
            {"label" => "8.0+", "slug" => "8_0_plus", "requirement" => ">= 8.0"}
          ]
        }
      }
    }

    framework_matrix = described_class.send(:github_actions_framework_matrix, config)
    facts = {ci: {framework_matrix: framework_matrix}}
    contents = framework_matrix.fetch(:gemfiles).map do |entry|
      described_class.send(:synchronize_github_actions_framework_gemfile, entry.fetch(:path), facts)
    end
    unpatched = Kettle::Rb::GemFloors.unpatched_advisories("activerecord", "7.0")

    expect(unpatched).to include("CVE-2025-55193")
    expect(contents[0]).to include(
      "# kettle-rb: no activerecord 7.0 release fixes #{unpatched.join(", ")}\n",
      %(gem "activerecord", "~> 7.0.0")
    )
    expect(contents[1]).to include(%(gem "activerecord", "~> 7.1.0"))
    expect(contents[1]).not_to include("# kettle-rb:")
    expect(contents[2]).to include(%(gem "activerecord", "~> 7.2.3"\n))
    expect(contents[3]).to include(%(gem "activerecord", ">= 8.0"\n))
  end

  it "uses one framework-matrix default version for the default local test bundle" do
    config = {
      "workflows" => {
        "preset" => "framework",
        "framework_matrix" => {
          "dimension" => "rails",
          "gem" => "rails",
          "gemfile_pattern" => "rails_{version}.gemfile",
          "versions" => [
            {"label" => "7.2", "slug" => "7_2", "requirement" => "~> 7.2.2", "default" => true}
          ]
        }
      }
    }

    framework_matrix = described_class.send(:github_actions_framework_matrix, config)
    bundle = described_class.send(:default_test_bundle_config, config, framework_matrix)

    expect(bundle).to include(gemfiles: ["gemfiles/rails_7_2.gemfile"], gems: [], managed_gems: [])
  end

  it "does not add broad standard support gemfiles to collapsed framework appraisals" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-standard-appraisal-collapse-skip", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          workflows:
            standard_appraisal_gemfiles:
              - modular/activerecord_runtime.gemfile
              - modular/activerecord_support.gemfile
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "template/Appraisals.example" => <<~RUBY
          appraise "current" do
            eval_gemfile "modular/x_std_libs.gemfile"
          end

          appraise "ruby-3-2" do
            eval_gemfile "modular/activerecord/r3/v8.0.gemfile"
            eval_gemfile "modular/activerecord_support.gemfile"
            eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Appraisals" }
      appraisals_content = report.fetch(:final_content)

      expect(appraisals_content).to include(<<~RUBY.strip)
        appraise "current" do
          eval_gemfile "modular/activerecord_runtime.gemfile"
          eval_gemfile "modular/activerecord_support.gemfile"
          eval_gemfile "modular/x_std_libs.gemfile"
        end
      RUBY
      expect(appraisals_content).to include(<<~RUBY.strip)
        appraise "ruby-3-2" do
          eval_gemfile "modular/activerecord/r3/v8.0.gemfile"
          eval_gemfile "modular/activerecord_support.gemfile"
          eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
        end
      RUBY
      expect(appraisals_content).not_to include('eval_gemfile "modular/activerecord_runtime.gemfile"' \
        "\n  eval_gemfile \"modular/activerecord/r3/v8.0.gemfile\"")
    end
  end

  it "adds standard gemfiles beside ordinary support gemfiles while respecting framework fragments" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-standard-appraisal-framework-fragments", tmp_root) do |root|
      write_tree(root, {
        "demo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "demo"
            spec.version = "0.1.0"
            spec.summary = "test gem"
            spec.required_ruby_version = ">= 3.1"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          workflows:
            preset: framework
            standard_appraisal_gemfiles:
              - rails_7_2.gemfile
            framework_matrix:
              dimension: rails
              gem: rails
              gemfile_pattern: "rails_{version}.gemfile"
              versions:
                - label: "7.2"
                  slug: "7_2"
                  requirement: "~> 7.2.0"
                  standard_appraisal: "ruby-3-1"
                - label: "8.0"
                  slug: "8_0"
                  requirement: "~> 8.0.0"
                  standard_appraisal: "ruby-3-2"
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "template/Appraisals.example" => <<~RUBY
          appraise "coverage" do
            eval_gemfile "modular/coverage.gemfile"
            eval_gemfile "modular/x_std_libs.gemfile"
          end

          appraise "ruby-3-2" do
            eval_gemfile "modular/x_std_libs/r3/libs.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Appraisals" }
      appraisals_content = report.fetch(:final_content)

      expect(appraisals_eval_gemfile_paths(appraisals_content, "coverage")).to contain_exactly(
        "modular/coverage.gemfile",
        "rails_7_2.gemfile",
        "modular/x_std_libs.gemfile"
      )
      expect(appraisals_eval_gemfile_paths(appraisals_content, "ruby-3-2")).to contain_exactly(
        "modular/x_std_libs/r3/libs.gemfile",
        "rails_8_0.gemfile"
      )
      expect(appraisals_eval_gemfile_paths(appraisals_content, "ruby-3-1")).to contain_exactly("rails_7_2.gemfile")
    end
  end

  it "prunes GitHub workflow appraisal matrix entries below minimum Ruby" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-appraisal-workflow-prune", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - .github/workflows/appraisals.yml
        YAML
        "template/.github/workflows/appraisals.yml.example" => <<~YAML
          name: Appraisals
          on:
            pull_request:
          jobs:
            test:
              strategy:
                matrix:
                  include:
                    - ruby: "2.7"
                      appraisal: "ruby-2-7"
                      exec_cmd: "rake spec"
                    - ruby: "3.2"
                      appraisal: "ruby-3-2"
                      exec_cmd: "rake spec"
              steps:
                - run: bundle exec appraisal ${{ matrix.appraisal }} bundle exec ${{ matrix.exec_cmd }}
        YAML
      })

      apply = described_class.apply_project(root, env: {})
      workflow_report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == ".github/workflows/appraisals.yml"
      end
      workflow_content = workflow_report.fetch(:final_content)

      expect(workflow_content).not_to include('ruby: "2.7"')
      expect(workflow_content).not_to include('appraisal: "ruby-2-7"')
      expect(workflow_content).to include('ruby: "3.2"')
      expect(workflow_content).to include('appraisal: "ruby-3-2"')
    end
  end

  it "preserves configured per-engine workflow commands" do
    workflow = described_class.send(
      :apply_github_actions_engine_exec_cmd_overrides,
      <<~YAML,
        strategy:
          matrix:
            include:
              - ruby: "truffleruby-22.3"
                appraisal: "ruby-3-0"
                exec_cmd: "kettle-test"
              - ruby: "truffleruby-23.0"
                appraisal: "ruby-3-1"
                exec_cmd: "kettle-test"
      YAML
      {ci: {engine_exec_cmds: {"truffleruby-22.3" => "kettle-test --tag ~type:acceptance"}}}
    )

    expect(workflow).to include('exec_cmd: "kettle-test --tag ~type:acceptance"')
    expect(workflow.scan('exec_cmd: "kettle-test"').size).to eq(1)
  end

  describe "legacy_engines modes" do
    let(:matrix_yaml) do
      <<~YAML
        strategy:
          matrix:
            include:
              - ruby: "truffleruby-24.2"
                appraisal: "ruby-3-3"
                exec_cmd: "kettle-test"
                rubygems: default
      YAML
    end

    it "parses list and map forms, defaulting to parallel" do
      config = {"workflows" => {"legacy_engines" => [
        "truffleruby-23.1.yml"
      ]}}
      expect(described_class.send(:legacy_engine_settings, config)).to eq(
        "truffleruby-23.1" => {mode: "parallel", tracking: "", revisit_by: ""}
      )

      mapped = {"workflows" => {"legacy_engines" => {
        "truffleruby-24.2" => {"mode" => "Experimental", "tracking" => "https://example.test/1", "revisit_by" => "2027-03-01"},
        "jruby-9.4" => {"mode" => "bogus"}
      }}}
      settings = described_class.send(:legacy_engine_settings, mapped)
      expect(settings.fetch("truffleruby-24.2")).to eq(mode: "experimental", tracking: "https://example.test/1", revisit_by: "2027-03-01")
      expect(settings.fetch("jruby-9.4").fetch(:mode)).to eq("parallel")
    end

    it "marks experimental engines in the matrix entry, once" do
      facts = {ci: {legacy_experimental_engines: ["truffleruby-24.2"]}}
      once = described_class.send(:apply_legacy_engine_experimental, matrix_yaml, facts)
      twice = described_class.send(:apply_legacy_engine_experimental, once, facts)

      expect(once).to include('exec_cmd: "kettle-test"').and include("experimental: true")
      expect(twice.scan("experimental: true").size).to eq(1)
      expect(YAML.safe_load(once).dig("strategy", "matrix", "include", 0, "experimental")).to be(true)
    end

    it "converts the test step to a soft-fail check run and grants checks: write" do
      workflow_yaml = <<~YAML
        name: TruffleRuby 24.2

        permissions:
          contents: read

        jobs:
          test:
            continue-on-error: ${{ matrix.experimental || endsWith(matrix.ruby, 'head') }}
            strategy:
              matrix:
                include:
                  - ruby: "truffleruby-24.2"
                    appraisal: "ruby-3-3"
                    exec_cmd: "kettle-test"
            steps:
              - name: "[Attempt 1] Appraisal for ${{ matrix.ruby }}@${{ matrix.appraisal }}"
                run: bundle exec appraisal ${{ matrix.appraisal }} install
                continue-on-error: true
              - name: Tests for ${{ matrix.ruby }} via ${{ matrix.exec_cmd }}
                if: ${{ !env.ACT }}
                run: bundle exec appraisal ${{ matrix.appraisal }} bundle exec ${{ matrix.exec_cmd }}
      YAML
      facts = {ci: {legacy_experimental_engines: ["truffleruby-24.2"]}}

      once = described_class.send(:apply_legacy_engine_experimental, workflow_yaml, facts)
      twice = described_class.send(:apply_legacy_engine_experimental, once, facts)

      expect(once).to include("checks: write")
      expect(once).to include("uses: Jitujoshi71/soft-fail@f7da29a0a0e5919c14e47b11370849a797a327e6 # v1.1.0")
      expect(once).to include("run: bundle exec appraisal ${{ matrix.appraisal }} bundle exec ${{ matrix.exec_cmd }}")
      expect(once).to include("check-name: Tests for ${{ matrix.ruby }} via ${{ matrix.exec_cmd }} (soft-fail)")
      # Appraisal retry steps use continue-on-error as control flow; never converted.
      expect(once).to include("run: bundle exec appraisal ${{ matrix.appraisal }} install")
      expect(twice).to eq(once)
      expect(YAML.safe_load(once).dig("permissions", "checks")).to eq("write")
    end

    it "runs serial engines without the parallel worker pool, unless exec_cmd is explicitly overridden" do
      config = {"workflows" => {"legacy_engines" => {"truffleruby-24.2" => {"mode" => "serial"}, "jruby-9.4" => {"mode" => "experimental"}}}}

      expect(described_class.send(:legacy_engine_exec_cmds, config, "kettle-test --example-status-log .rspec_status")).to eq(
        "truffleruby-24.2" => "env KETTLE_TEST_RUNNER=rspec kettle-test --example-status-log .rspec_status"
      )
      expect(described_class.send(:legacy_engine_experimental_names, config)).to eq(["jruby-9.4"])
    end

    it "warns about EOL workflows being removed and about passed revisit_by dates" do
      config = {"workflows" => {"legacy_engines" => {
        "truffleruby-23.1" => {"mode" => "experimental", "tracking" => "https://example.test/2", "revisit_by" => "2026-01-01"},
        "jruby-9.4" => {"revisit_by" => "2999-01-01"}
      }}}

      warnings = described_class.send(
        :legacy_engine_warnings, config,
        [".github/workflows/truffleruby-24.2.yml", ".github/workflows/ruby-3.3.yml"],
        today: Date.new(2026, 11, 10)
      )

      expect(warnings.length).to eq(2)
      expect(warnings.first).to include("truffleruby-24.2 is no longer generated").and include("legacy_engines: [truffleruby-24.2]")
      expect(warnings.last).to include("truffleruby-23.1: revisit_by 2026-01-01 has passed").and include("https://example.test/2")
    end

    it "includes experimental engines in the template checksum fingerprint" do
      report = {
        recipe_name: "template_source_application_github_workflows_truffleruby_24_2_yml",
        relative_path: ".github/workflows/truffleruby-24.2.yml",
        request_envelope: {request: {recipe_name: "supplied_template_source_application", recipe_version: "1",
                                     runtime_context: {ci: {legacy_experimental_engines: ["truffleruby-24.2"]}}}},
        metadata: {template_source_preference: {
          source_root_path: project_root.to_s,
          source_relative_path: "lib/kettle/jem/templates/.github/workflows/truffleruby-24.2.yml.example"
        }}
      }

      expect(described_class.template_input_fingerprint_payload(project_root, report))
        .to include(github_workflow_legacy_experimental_engines: ["truffleruby-24.2"])
    end
  end

  describe "workflows.soft_fail" do
    let(:dep_drift_yaml) do
      <<~YAML
        name: Deps Unlocked

        permissions:
          contents: read

        jobs:
          test:
            steps:
              - name: Checkout
                uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
              - name: "[Attempt 1] Appraisal for ${{ matrix.ruby }}@${{ matrix.appraisal }}"
                run: bundle exec appraisal ${{ matrix.appraisal }} install
                continue-on-error: true
              - name: Run ${{ matrix.exec_cmd }} on ${{ matrix.ruby }}@${{ matrix.appraisal }}
                run: bundle exec appraisal ${{ matrix.appraisal }} bundle exec ${{ matrix.exec_cmd }}
      YAML
    end

    it "parses list and map forms, ignoring unsupported workflows" do
      list_config = {"workflows" => {"soft_fail" => ["dep-heads", "unlocked_deps.yml", "current", ""]}}
      expect(described_class.send(:soft_fail_workflow_names, list_config)).to eq(%w[dep-heads unlocked_deps])

      map_config = {"workflows" => {"soft_fail" => {"dep-heads" => {}}}}
      expect(described_class.send(:soft_fail_workflow_names, map_config)).to eq(%w[dep-heads])

      expect(described_class.send(:soft_fail_workflow_names, {})).to be_empty
      expect(described_class.send(:soft_fail_workflow_names, {"workflows" => {"soft_fail" => "dep-heads"}})).to eq(%w[dep-heads])
    end

    it "converts the test step only for opted-in workflows" do
      facts = {ci: {soft_fail_workflows: %w[unlocked_deps]}}

      unlocked = described_class.send(:apply_soft_fail_workflows, dep_drift_yaml, facts, workflow: "unlocked_deps")
      expect(unlocked).to include("checks: write")
        .and include("uses: Jitujoshi71/soft-fail@f7da29a0a0e5919c14e47b11370849a797a327e6 # v1.1.0")
        .and include("check-name: Run ${{ matrix.exec_cmd }} on ${{ matrix.ruby }}@${{ matrix.appraisal }} (soft-fail)")
      # Appraisal retry steps use continue-on-error as control flow; never converted.
      expect(unlocked).to include("run: bundle exec appraisal ${{ matrix.appraisal }} install")
      expect(YAML.safe_load(unlocked).dig("permissions", "checks")).to eq("write")

      other = described_class.send(:apply_soft_fail_workflows, dep_drift_yaml, facts, workflow: "dep-heads")
      expect(other).to eq(dep_drift_yaml)

      no_facts = described_class.send(:apply_soft_fail_workflows, dep_drift_yaml, {}, workflow: "unlocked_deps")
      expect(no_facts).to eq(dep_drift_yaml)
    end

    it "is idempotent" do
      facts = {ci: {soft_fail_workflows: %w[unlocked_deps]}}
      once = described_class.send(:apply_soft_fail_workflows, dep_drift_yaml, facts, workflow: "unlocked_deps")
      twice = described_class.send(:apply_soft_fail_workflows, once, facts, workflow: "unlocked_deps")

      expect(twice).to eq(once)
    end

    it "includes soft-fail workflows in the template checksum fingerprint" do
      report = {
        recipe_name: "template_source_application_github_workflows_unlocked_deps_yml",
        relative_path: ".github/workflows/unlocked_deps.yml",
        request_envelope: {request: {recipe_name: "supplied_template_source_application", recipe_version: "1",
                                     runtime_context: {ci: {soft_fail_workflows: %w[dep-heads unlocked_deps]}}}},
        metadata: {template_source_preference: {
          source_root_path: project_root.to_s,
          source_relative_path: "lib/kettle/jem/templates/.github/workflows/unlocked_deps.yml.example"
        }}
      }

      expect(described_class.template_input_fingerprint_payload(project_root, report))
        .to include(github_workflow_soft_fail_workflows: %w[dep-heads unlocked_deps])
    end
  end

  it "includes per-engine workflow commands in the template checksum fingerprint" do
    report = {
      recipe_name: "template_source_application_github_workflows_truffleruby_23_1_yml",
      relative_path: ".github/workflows/truffleruby-23.1.yml",
      request_envelope: {
        request: {
          recipe_name: "supplied_template_source_application",
          recipe_version: "1",
          runtime_context: {
            ci: {engine_exec_cmds: {"truffleruby-23.1" => "kettle-test --tag ~type:acceptance"}}
          }
        }
      },
      metadata: {
        template_source_preference: {
          source_root_path: project_root.to_s,
          source_relative_path: "lib/kettle/jem/templates/.github/workflows/truffleruby-23.1.yml.example"
        }
      }
    }

    payload = described_class.template_input_fingerprint_payload(project_root, report)

    expect(payload).to include(
      github_workflow_engine_exec_cmds: {"truffleruby-23.1" => "kettle-test --tag ~type:acceptance"}
    )
  end

  it "runs every dep-heads job directly from the generated appraisal gemfile" do
    template = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/dep-heads.yml.example"))
    workflow = YAML.safe_load(template, permitted_classes: [], aliases: true)
    jobs = workflow.fetch("jobs")

    expect(template).to include("BUNDLE_GEMFILE: ${{ github.workspace }}/${{ matrix.bundle_gemfile || 'Appraisal.root.gemfile' }}")
    expect(template).to include('BUNDLE_LOCKFILE="${RUNNER_TEMP}/kettle-jem-lockfiles/${{ matrix.appraisal }}-${{ matrix.ruby }}.lock"')
    expect(template).to include('bundle lock --lockfile="$BUNDLE_LOCKFILE"')
    expect(template).not_to include('cp "${BUNDLE_GEMFILE}.lock" "$BUNDLE_LOCKFILE"')
    expect(template).not_to include("bundle exec appraisal ${{ matrix.appraisal }}")
    expect(template).to include("run: bundle exec ${{ matrix.exec_cmd }}")
    expect(template).to include('use-setup-ruby: "3.2 3.3 3.4 4.0"')
    expect(template).to include("bundler-cache: ${{ matrix.ruby != 'jruby' }}")
    expect(template).to include("bundle lock --lockfile=\"$BUNDLE_LOCKFILE\" --add-platform=universal-java --update")
    expect(template).to include("run: bundle install --jobs 1")
    expect(template).not_to include("run: bundle install --jobs 4")

    jruby_job = jobs.fetch("jruby")
    expect(jruby_job.fetch("env")).to include(
      "JRUBY_OPTS" => "-J-Xmx1280m",
      "BUNDLE_JOBS" => "1",
      "CARGO_BUILD_JOBS" => "1",
      "TURBO_TESTS2_MAX_PROCESSES" => 2
    )
    install_step = jruby_job.fetch("steps").find { |step| step["name"] == "Bundle install" }
    expect(install_step.fetch("run")).to eq("bundle install --jobs 1")

    expect(jobs.keys).to include("ruby", "truffleruby", "jruby")
    jobs.each_value do |job|
      entry = job.fetch("strategy").fetch("matrix").fetch("include").first

      expect(entry.fetch("appraisal")).to eq("dep-heads")
      expect(entry.fetch("bundle_gemfile")).to eq("gemfiles/dep_heads.gemfile")
      expect(entry.fetch("direct_bundle")).to be(true)
    end
  end

  it "matches local StructuredMerge templating dependencies to configured family members" do
    template = File.read(project_root.join("lib/kettle/jem/templates/gemfiles/modular/templating_local.gemfile.example"))
    gems = template[/structuredmerge_local_gems = %w\[(.*?)\]/m, 1].to_s.split
    family_config = YAML.safe_load_file(project_root.join("..", "..", ".kettle", "family.yml"))
    family_gems = family_config.dig("members", "roots").map { |path| File.basename(path) }

    expect(gems).to eq(family_gems)
  end

  it "serializes legacy Ruby setup-ruby workaround in generated CI workflows" do
    ci = {
      default_branch: "main",
      exec_cmd: "kettle-test",
      ruby_versions: ["ruby-2.7", "truffleruby-25.0", "jruby-9.2", "jruby-9.3", "jruby-9.4"]
    }
    workflows = [
      described_class.send(:synchronize_github_actions_ci, "", {package: {name: "example"}, ci: ci}),
      described_class.send(:synchronize_github_actions_framework_ci, "", {
        ci: ci.merge(
          framework_matrix: {
            dimension: "rails",
            include: [{framework_version: "7.2", appraisal: "rails_7_2"}]
          }
        )
      })
    ]
    coverage_workflow = described_class.send(:synchronize_github_actions_coverage_ci, "", {
      ci: ci.merge(coverage: {appraisal: "ruby_3_2", command: "kettle-test"})
    })
    existing_workflow = <<~YAML
      name: Existing
      on:
        push:
          branches:
            - "main"
            - "*-stable"
            - "r*_*-*-v*"
    YAML
    preserved_workflows = [
      described_class.send(:synchronize_github_actions_ci, existing_workflow, {package: {name: "example"}, ci: ci}),
      described_class.send(:synchronize_github_actions_framework_ci, existing_workflow, {
        ci: ci.merge(
          framework_matrix: {
            dimension: "rails",
            include: [{framework_version: "7.2", appraisal: "rails_7_2"}]
          }
        )
      }),
      described_class.send(:synchronize_github_actions_coverage_ci, existing_workflow, {
        ci: ci.merge(coverage: {appraisal: "ruby_3_2", command: "kettle-test"})
      })
    ]

    expect(workflows + [coverage_workflow]).to all(include('      - "r*_*-*-v*"'))
    expect(preserved_workflows).to all(include('      - "r*_*-*-v*"'))
    expect(workflows).to all(include("bundler-cache: ${{ matrix.ruby != 'ruby-2.4' && matrix.ruby != 'ruby-2.5' && matrix.ruby != 'ruby-2.6' && matrix.ruby != 'ruby-2.7' && matrix.ruby != 'truffleruby-25.0' && matrix.ruby != 'jruby-9.2' && matrix.ruby != 'jruby-9.3' && matrix.ruby != 'jruby-9.4' }}"))
    expect(workflows).to all(include("      - name: Bundle install for legacy Ruby engine"))
    expect(workflows).to all(include("        if: ${{ matrix.ruby == 'ruby-2.4' || matrix.ruby == 'ruby-2.5' || matrix.ruby == 'ruby-2.6' || matrix.ruby == 'ruby-2.7' || matrix.ruby == 'truffleruby-25.0' || matrix.ruby == 'jruby-9.2' || matrix.ruby == 'jruby-9.3' || matrix.ruby == 'jruby-9.4' }}"))
    expect(workflows).to all(include('          bundle config set --local path "${RUNNER_TEMP}/bundle"'))
    expect(workflows).to all(include("          bundle config set --local mirror.https://gem.coop https://rubygems.org"))
    expect(workflows).to all(include("          bundle install --jobs 1"))

    %w[2.4 2.5 2.6 2.7].each do |version|
      packaged_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/ruby-#{version}.yml.example"))
      expect(packaged_workflow).to include("bundler-cache: false")
      expect(packaged_workflow).to include("      - name: Bundle install for Ruby #{version}")
      expect(packaged_workflow).to include('          bundle config set --local path "${RUNNER_TEMP}/bundle"')
      expect(packaged_workflow).to include("          bundle config set --local mirror.https://gem.coop https://rubygems.org")
      expect(packaged_workflow).to include("          bundle install --jobs 1")
    end

    packaged_rubocop = File.read(project_root.join("lib/kettle/jem/templates/.rubocop.yml.example"))
    expect(packaged_rubocop).to include("    - gemfiles/vendor/**/*")
    expect(packaged_rubocop).to include('    - "**/vendor/**/*"')
    packaged_gitignore = File.read(project_root.join("lib/kettle/jem/templates/.gitignore.example"))
    expect(packaged_gitignore).to include("/gemfiles/vendor/")
    expect(packaged_gitignore).to include("\n**/gemfiles/**/*.gemfile.lock\n")
    expect(packaged_gitignore).to include("\nGemfile.local.lock\n")
    expect(packaged_gitignore).not_to include("/Gemfile.local.lock")

    packaged_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/truffleruby-25.0.yml.example"))
    expect(packaged_workflow).to include("bundler-cache: false")
    expect(packaged_workflow).to include("      - name: Bundle install for TruffleRuby 25.0")
    expect(packaged_workflow).to include('          bundle config set --local path "${RUNNER_TEMP}/bundle"')
    expect(packaged_workflow).to include("          bundle config set --local mirror.https://gem.coop https://rubygems.org")
    expect(packaged_workflow).to include("          bundle install --jobs 1")

    packaged_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/jruby-9.2.yml.example"))
    expect(packaged_workflow).to include("bundler-cache: false")
    expect(packaged_workflow).to include("      - name: Bundle install for JRuby 9.2")
    expect(packaged_workflow).to include('          bundle config set --local path "${RUNNER_TEMP}/bundle"')
    expect(packaged_workflow).to include("          bundle config set --local mirror.https://gem.coop https://rubygems.org")
    expect(packaged_workflow).to include("          bundle install --jobs 1")

    packaged_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/jruby-9.3.yml.example"))
    expect(packaged_workflow).to include("bundler-cache: false")
    expect(packaged_workflow).to include("      - name: Bundle install for JRuby 9.3")
    expect(packaged_workflow).to include('          bundle config set --local path "${RUNNER_TEMP}/bundle"')
    expect(packaged_workflow).to include("          bundle config set --local mirror.https://gem.coop https://rubygems.org")
    expect(packaged_workflow).to include("          bundle install --jobs 1")

    packaged_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/jruby-9.4.yml.example"))
    expect(packaged_workflow).to include("bundler-cache: false")
    expect(packaged_workflow).to include("      - name: Bundle install for JRuby 9.4")
    expect(packaged_workflow).to include('          bundle config set --local path "${RUNNER_TEMP}/bundle"')
    expect(packaged_workflow).to include("          bundle config set --local mirror.https://gem.coop https://rubygems.org")
    expect(packaged_workflow).to include("          bundle install --jobs 1")
  end

  it "documents TruffleRuby's two-worker cap as memory protection, not serial execution" do
    workflow_paths = %w[
      truffle.yml
      truffleruby-22.3.yml
      truffleruby-23.1.yml
      truffleruby-24.2.yml
      truffleruby-25.0.yml
      truffleruby-33.0.yml
    ]

    workflows = workflow_paths.map do |name|
      File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/#{name}.example"))
    end

    expect(workflows).to all(include("TURBO_TESTS2_MAX_PROCESSES: 2"))
    expect(workflows).to all(include("memory exhaustion, not parallelism"))
    expect(workflows).to all(include("retain two workers rather than disabling parallel execution"))
    expect(workflows).not_to include(a_string_including("keep\n  # this lane serial"))
  end

  it "serializes RSpec status cache steps in generated CI workflows" do
    ci = {
      default_branch: "main",
      exec_cmd: "kettle-test",
      ruby_versions: ["ruby", "jruby", "truffleruby-25.0"]
    }
    workflows = [
      described_class.send(:synchronize_github_actions_ci, "", {package: {name: "example"}, ci: ci}),
      described_class.send(:synchronize_github_actions_framework_ci, "", {
        ci: ci.merge(
          framework_matrix: {
            dimension: "rails",
            include: [{framework_version: "7.2", appraisal: "rails_7_2"}]
          }
        )
      }),
      described_class.send(:synchronize_github_actions_coverage_ci, "", {
        ci: ci.merge(coverage: {appraisal: "ruby_3_2", command: "kettle-test"})
      })
    ]

    expect(workflows).to all(include("      - name: Restore RSpec status log"))
    expect(workflows).to all(include("        uses: actions/cache@"))
    expect(workflows).to all(include("          path: .rspec_status"))
    expect(workflows).to all(include("${{hashFiles('**/Gemfile.lock','Appraisal.root.gemfile','gemfiles/**/*.gemfile')}}"))
    expect(workflows).to all(include("${{github.run_id}}-${{github.run_attempt}}"))

    current_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/current.yml.example"))
    style_gemfile = File.read(project_root.join("lib/kettle/jem/templates/gemfiles/modular/style.gemfile.example"))
    x_std_libs_gemfile = File.read(project_root.join("lib/kettle/jem/templates/gemfiles/modular/x_std_libs.gemfile.example"))
    jruby_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/jruby.yml.example"))
    truffleruby_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/truffleruby-25.0.yml.example"))
    framework_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/framework-ci.yml.example"))

    platforms_workflow = File.read(project_root.join("lib/kettle/jem/templates/.github/workflows/platforms.yml.example"))
    all_platform_facts = {ci: {exec_cmd: "bundle exec kettle-test", platforms: %w[linux macos windows]}}
    expect(current_workflow).to include("rspec-status-current-${{matrix.os}}-${{matrix.ruby}}-${{matrix.appraisal}}-")
    expect(current_workflow).to include("runs-on: ${{ matrix.os }}")
    resolved_current_workflow = described_class.send(
      :resolve_template_tokens,
      current_workflow,
      {
        "KJ|CI:EXEC_CMD" => "bundle exec kettle-test",
        "KJ|CI:OS_MATRIX_ENTRIES" => described_class.send(:github_actions_current_os_matrix_entries, all_platform_facts),
        "KJ|CI:OS_TEST_STEPS" => described_class.send(:github_actions_current_os_test_steps, all_platform_facts),
        "KJ|CI:MACOS_HARDENING_STEP" => described_class.send(:github_actions_macos_hardening_step, all_platform_facts)
      }
    )
    resolved_platforms_workflow = described_class.send(
      :resolve_template_tokens,
      platforms_workflow,
      {
        "KJ|CI:EXEC_CMD" => "bundle exec kettle-test",
        "KJ|CI:PLATFORMS_OS_MATRIX_ENTRIES" => described_class.send(:github_actions_platforms_os_matrix_entries, all_platform_facts),
        "KJ|CI:PLATFORMS_OS_TEST_STEPS" => described_class.send(:github_actions_platforms_os_test_steps, all_platform_facts),
        "KJ|CI:PLATFORMS_MACOS_HARDENING_STEP" => described_class.send(:github_actions_platforms_macos_hardening_step, all_platform_facts)
      }
    )
    expect(resolved_current_workflow).to include("appraisal: \"current\"\n            os: ubuntu-latest")
    expect(resolved_current_workflow).not_to include("os: macos-latest", "os: windows-latest")
    expect(resolved_platforms_workflow.index("Remove eMudhra roots from the macOS CA bundle")).to be < resolved_platforms_workflow.index("- name: Checkout")
    expect(resolved_platforms_workflow).to include("appraisal: \"current\"\n            os: macos-latest")
    expect(resolved_platforms_workflow).to include("appraisal: \"current\"\n            os: windows-latest")
    expect(resolved_platforms_workflow).not_to include("appraisal: \"unlocked_deps\"\n            os: windows-latest")
    expect(resolved_platforms_workflow).to include("run: ruby -rbundler/setup bin/kettle-test")
    turbo_tests2_launcher = File.read(project_root.join("lib/kettle/jem/templates/bin/turbo_tests2.example"))
    expect(turbo_tests2_launcher).to include('load Gem.bin_path("turbo_tests2", "turbo_tests2")')
    template_entries = described_class.send(
      :template_inventory_entries,
      project_root.to_s,
      project_root.join("lib/kettle/jem/templates").to_s
    )
    expect(template_entries).to include("bin/turbo_tests2")
    expect(current_workflow).not_to include("runner.os != 'Windows'")
    expect(style_gemfile).to include('Gem::Version.new("3.3.0")')
    expect(style_gemfile).to include('gem "rubocop-on-rbs"')
    expect(style_gemfile).not_to include('Gem::Version.new("3.2.0")')
    expect(x_std_libs_gemfile).not_to include("Gem.win_platform?")
    expect(x_std_libs_gemfile).to include('eval_gemfile "x_std_libs/r4/libs.gemfile"')
    expect(jruby_workflow).to include("rspec-status-jruby-${{matrix.ruby}}-${{matrix.appraisal}}-")
    expect(jruby_workflow).to include("startsWith(github.head_ref, 'jruby/')")
    expect(jruby_workflow).to include("startsWith(github.head_ref, 'feature/release')")
    expect(truffleruby_workflow).to include("rspec-status-truffleruby-25.0-${{matrix.ruby}}-${{matrix.appraisal}}-")
    expect(truffleruby_workflow).to include("startsWith(github.head_ref, 'truffleruby/')")
    expect(truffleruby_workflow).to include("startsWith(github.head_ref, 'feature/release')")
    expect(platforms_workflow).to include("startsWith(github.head_ref, 'platforms/')")
    expect(platforms_workflow).to include("startsWith(github.head_ref, 'macos/')")
    expect(platforms_workflow).to include("startsWith(github.head_ref, 'windows/')")
    expect(platforms_workflow).to include("startsWith(github.head_ref, 'feature/release')")
    expect(framework_workflow).to include(
      "rspec-status-framework-ci-${{matrix.ruby}}-${{matrix.framework_version}}-${{matrix.gemfile}}-"
    )
  end

  it "keeps compatibility install settings on every cached setup-ruby-flash template step" do
    workflow_paths = Dir[project_root.join("lib/kettle/jem/templates/.github/workflows/*.yml.example")]
    setup_steps = workflow_paths.flat_map do |path|
      lines = File.readlines(path, chomp: true)
      lines.each_index.filter_map do |index|
        next unless lines[index].include?("uses: appraisal-rb/setup-ruby-flash@")

        following_steps = lines[(index + 1)..]
        next_step_offset = following_steps.find_index { |line| line.start_with?("      - ") }
        step_lines = lines[index, next_step_offset ? next_step_offset + 1 : lines.length]
        [path, step_lines.join("\n")]
      end
    end

    expect(setup_steps).not_to be_empty
    setup_steps.each do |_path, step|
      expect_pinned_action(step, "appraisal-rb/setup-ruby-flash")
    end

    cached_setup_steps = setup_steps.select { |_path, step| step.include?("bundler-cache: true") }
    expect(cached_setup_steps).not_to be_empty
    cached_setup_steps.each do |_path, step|
      expect(step).to include("manual-compatibility-bundle: true")
      expect(step).to include("gem-install-retries: 7")
    end
  end

  it "ports old modular Gemfile ruby-bucket eval_gemfile replacement" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    contract_case = old_spec_contract.fetch(:cases).fetch(:modular_gemfile_ruby_bucket)
    relative_path = contract_case.fetch(:path)

    Dir.mktmpdir("kettle-jem-old-modular-gemfile-policy", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.required_ruby_version = ">= 4.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - #{relative_path}
        YAML
        relative_path => contract_case.fetch(:obsolete_eval_paths).map { |path| %(eval_gemfile "#{path}") }.join("\n") +
          "\n" + %(eval_gemfile "../../benchmark/r4/v0.5.gemfile"\n),
        "template/#{relative_path}.example" => contract_case.fetch(:template_eval_paths).map do |path|
          %(eval_gemfile "#{path}")
        end.join("\n") + "\n"
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == relative_path }
      content = report.fetch(:final_content)

      contract_case.fetch(:template_eval_paths).each do |path|
        expect(content.scan(%(eval_gemfile "#{path}")).size).to eq(1)
      end
      contract_case.fetch(:obsolete_eval_paths).each do |path|
        expect(content).not_to include(%(eval_gemfile "#{path}"))
      end
      expect(File.read(File.join(root, relative_path))).to eq(content)
    end
  end

  it "preserves destination-only main Gemfile ruby-bucket eval_gemfile entries" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-destination-evals", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.required_ruby_version = ">= 3.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Gemfile
        YAML
        "Gemfile" => <<~RUBY,
          # frozen_string_literal: true

          source "https://gem.coop"

          # Code Coverage
          eval_gemfile "gemfiles/modular/coverage.gemfile"

          # Test HTTP Interaction Recording
          eval_gemfile "gemfiles/modular/recording/r3/recording.gemfile"

          # Linting
          eval_gemfile "gemfiles/modular/style.gemfile"
        RUBY
        "template/Gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          source "https://gem.coop"

          # Code Coverage
          eval_gemfile "gemfiles/modular/coverage.gemfile"

          # Linting
          eval_gemfile "gemfiles/modular/style.gemfile"
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Gemfile" }
      content = report.fetch(:final_content)

      expect(content).to include("# Test HTTP Interaction Recording")
      expect(content.scan('eval_gemfile "gemfiles/modular/recording/r3/recording.gemfile"').size).to eq(1)
      expect(File.read(File.join(root, "Gemfile"))).to eq(content)
    end
  end

  it "removes duplicate main Gemfile eval_gemfile declarations for the same path" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-duplicate-eval-gemfile", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.required_ruby_version = ">= 3.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Gemfile
        YAML
        "Gemfile" => <<~RUBY,
          # frozen_string_literal: true

          source "https://gem.coop"

          # Modular sibling dependencies
          eval_gemfile "gemfiles/modular/coverage.gemfile"

          # Debugging
          eval_gemfile "gemfiles/modular/debug.gemfile"

          # Code Coverage
          eval_gemfile "gemfiles/modular/coverage.gemfile"
        RUBY
        "template/Gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          source "https://gem.coop"

          # Debugging
          eval_gemfile "gemfiles/modular/debug.gemfile"

          # Code Coverage
          eval_gemfile "gemfiles/modular/coverage.gemfile"
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Gemfile" }
      content = report.fetch(:final_content)

      expect(content.scan('eval_gemfile "gemfiles/modular/coverage.gemfile"').size).to eq(1)
      expect(content).not_to include("# Modular sibling dependencies")
      expect(content).to include("# Code Coverage")
      expect(File.read(File.join(root, "Gemfile"))).to eq(content)
    end
  end

  it "repairs missing main Gemfile recording evals from configured Appraisals" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-recording-repair", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.required_ruby_version = ">= 3.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Gemfile
        YAML
        "Appraisals" => <<~RUBY,
          appraise "current" do
            eval_gemfile "modular/recording/r4/recording.gemfile"
            eval_gemfile "modular/x_std_libs.gemfile"
          end
        RUBY
        "Gemfile" => <<~RUBY,
          # frozen_string_literal: true

          source "https://gem.coop"

          # Code Coverage
          eval_gemfile "gemfiles/modular/coverage.gemfile"

          # Linting
          eval_gemfile "gemfiles/modular/style.gemfile"
        RUBY
        "template/Gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          source "https://gem.coop"

          # Code Coverage
          eval_gemfile "gemfiles/modular/coverage.gemfile"

          # Linting
          eval_gemfile "gemfiles/modular/style.gemfile"
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Gemfile" }
      content = report.fetch(:final_content)

      expect(content).to include("# Test HTTP Interaction Recording")
      expect(content.scan('eval_gemfile "gemfiles/modular/recording/r4/recording.gemfile"').size).to eq(1)
      expect(content.index("# Test HTTP Interaction Recording")).to be < content.index("# Linting")
      expect(File.read(File.join(root, "Gemfile"))).to eq(content)
    end
  end

  it "removes the destination package from the main Gemfile" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-self-dependency", tmp_root) do |root|
      write_tree(root, {
        "example-gem.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example-gem"
            spec.summary = "Example Gem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Gemfile
        YAML
        "Gemfile" => <<~RUBY,
          # frozen_string_literal: true

          source "https://gem.coop"
          gem "example-gem"
          gem "destination-only"
        RUBY
        "template/Gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          source "https://gem.coop"

          dependency_root = ENV["DEPENDENCY_ROOT"].to_s.strip

          if !dependency_root.empty?
            %w[
              example-gem
              helper-gem
            ].each do |gem_name|
              gem gem_name, path: File.join(dependency_root, gem_name)
            end
          else
            gem "example-gem", ">= 1.0"
          end

          gem "shared-tool"
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Gemfile" }
      content = report.fetch(:final_content)

      expect(content).to include("helper-gem")
      expect(content).to include('gem "shared-tool"')
      expect(content).not_to match(/^\s+example-gem$/)
      expect(content).not_to match(/^\s*gem\s+["']example-gem["']/)
      expect(File.read(File.join(root, "Gemfile"))).to eq(content)
    end
  end

  it "merges modular local Gemfile dependency lists while preserving the destination package" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-local-gemfile-policy", tmp_root) do |root|
      write_tree(root, {
        "kettle-jem.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "kettle-jem"
            spec.summary = "Kettle Jem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - gemfiles/modular/templating_local.gemfile
        YAML
        "gemfiles/modular/templating_local.gemfile" => <<~RUBY,
          # frozen_string_literal: true

          local_gems = %w[
            local-only
            rubocop-ruby2_3
            kettle-jem
          ]
        RUBY
        "template/gemfiles/modular/templating_local.gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          local_gems = %w[
            tree_haver
            ast-merge
            rubocop-ruby2_4
            kettle-jem
          ]
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/templating_local.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).to include("tree_haver")
      expect(content).to include("ast-merge")
      expect(content).to include("rubocop-ruby2_4")
      expect(content).to include("local-only")
      expect(content).not_to include("rubocop-ruby2_3")
      expect(content).to include("kettle-jem")
      expect(content).not_to include("tree_sitter_language_pack")
      expect(File.read(File.join(root, "gemfiles/modular/templating_local.gemfile"))).to eq(content)
    end
  end

  it "removes obsolete TSLP local wiring from StructuredMerge local gem lists" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-stale-tslp-local-wiring", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - gemfiles/modular/templating_local.gemfile
        YAML
        "gemfiles/modular/templating_local.gemfile" => <<~RUBY,
          structuredmerge_local_gems = %w[
            tree_sitter_language_pack
            tree_haver
            kettle-jem
          ]

          eval_nomono_gems(
            gems: structuredmerge_local_gems,
            path_env: "STRUCTUREDMERGE_DEV"
          )
        RUBY
        "template/gemfiles/modular/templating_local.gemfile.example" => <<~RUBY
          structuredmerge_local_gems = %w[
            tree_haver
            kettle-jem
          ]

          eval_nomono_gems(
            gems: structuredmerge_local_gems,
            path_env: "STRUCTUREDMERGE_DEV"
          )
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/templating_local.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).not_to include("tree_sitter_language_pack")
      expect(content).to include("tree_haver")
      expect(content).to include("kettle-jem")
      expect(File.read(File.join(root, "gemfiles/modular/templating_local.gemfile"))).to eq(content)
    end
  end

  it "preserves local Gemfile array indentation when removing the destination package" do
    source = <<~RUBY
      structuredmerge_local_gems = %w[
        tree_haver
        kettle-jem
      ]
    RUBY

    content = described_class.send(:remove_gemfile_percent_w_entries, source, ["kettle-jem"])

    expect(content).to include("structuredmerge_local_gems = %w[\n  tree_haver\n]")
    expect(content).not_to include("structuredmerge_local_gems =                              %w[")
  end

  it "adds configured kettle plugins to the kettle-rb local Gemfile overrides" do
    runtime = described_class.send(
      :project_runtime_facts,
      {"plugins" => ["kettle-drift", "example-plugin"]},
      {},
      package_name: "example",
      source_url: "https://github.com/example/example",
      author_domain: "example.test",
      min_ruby: ">= 3.2",
      test_min_ruby: Gem::Version.new("3.2"),
      version: "0.1.0"
    )
    tokens = described_class.send(:project_runtime_template_tokens, runtime)

    expect(tokens.fetch("KJ|KETTLE_DEV_LOCAL_GEMS")).to eq("kettle-deps-floor kettle-dev kettle-family kettle-rb kettle-test kettle-soup-cover kettle-changelog kettle-drift")
    expect(tokens.fetch("KJ|MAIN_GEMFILE_KETTLE_FAMILY_GEM")).to include('gem "kettle-family"')
    expect(tokens.fetch("KJ|MAIN_GEMFILE_NOMONO_BOOTSTRAP")).to include('gem "nomono"')
    expect(tokens.fetch("KJ|PACKAGE_NAME")).to eq("example")
  end

  it "derives injected kettle-jem requirements through VersionGem major and minor" do
    version_module = Module.new
    version_module.const_set(:VERSION, "8.0.0")
    version_module.define_singleton_method(:major) { 8 }
    version_module.define_singleton_method(:minor) { 0 }

    expect(described_class.kettle_jem_dependency_requirements(version_module: version_module)).to eq(
      ["~> 8.0", ">= 8.0.0"]
    )
    expect(described_class.kettle_jem_dependency_source(version_module: version_module)).to eq(
      "gem \"kettle-jem\", \"~> 8.0\", \">= 8.0.0\"\n"
    )
  end

  it "provides kettle-jem dependency arguments for local template runs" do
    runtime = described_class.send(
      :project_runtime_facts,
      {},
      {"STRUCTUREDMERGE_DEV" => "/workspace/structuredmerge/ruby/gems"},
      package_name: "example",
      source_url: "https://github.com/example/example",
      author_domain: "example.test",
      min_ruby: ">= 3.2",
      test_min_ruby: Gem::Version.new("3.2"),
      version: "0.1.0"
    )
    tokens = described_class.send(:project_runtime_template_tokens, runtime)

    expect(tokens.fetch("KJ|KETTLE_JEM_DEPENDENCY_ARGUMENTS")).not_to be_empty
  end

  it "uses the running released kettle-jem version when not in local path mode" do
    ["false", "0", "no", "off"].each do |value|
      runtime = described_class.send(
        :project_runtime_facts,
        {},
        {"STRUCTUREDMERGE_DEV" => value},
        package_name: "example",
        source_url: "https://github.com/example/example",
        author_domain: "example.test",
        min_ruby: ">= 3.2",
        test_min_ruby: Gem::Version.new("3.2"),
        version: "0.1.0"
      )
      tokens = described_class.send(:project_runtime_template_tokens, runtime)

      expect(tokens.fetch("KJ|KETTLE_JEM_DEPENDENCY_ARGUMENTS")).to eq(
        %("~> #{Kettle::Jem::Version.major}.#{Kettle::Jem::Version.minor}", ">= #{Kettle::Jem::Version::VERSION}")
      )
    end
  end

  it "loads local template dependencies only while generating Appraisal gemfiles" do
    facts = {
      package: {
        runtime_dependencies: [{name: "kettle-jem"}]
      }
    }
    root_gemfile = <<~RUBY
      # Local template runs must resolve the same StructuredMerge dependency
      # graph as the project Gemfile before appraisal lockfiles are generated.
      if ENV.fetch("K_JEM_TEMPLATING", "false").casecmp("true").zero?
        eval_gemfile "gemfiles/modular/templating.gemfile"
      end

      # The style toolchain includes dependencies that require Ruby 3.3 or newer.
      if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.2")
        if respond_to?(:generator_only)
          generator_only do
            eval_gemfile "gemfiles/modular/style.gemfile"
          end
        end
      end
    RUBY

    recipe = {
      target_path: "Appraisal.root.gemfile",
      template_preference: {strategy: "accept_template"}
    }
    updated = described_class.send(
      :finalize_accepted_template_source,
      recipe,
      root_gemfile,
      root_gemfile,
      facts: facts
    )

    expect(updated).to include("generator_only do")
    expect(updated).to include('eval_gemfile "gemfiles/modular/templating.gemfile"')
    expect(updated).to include('ENV.fetch("K_JEM_TEMPLATING", "false")')
    expect(updated.index("generator_only do")).to be < updated.index('eval_gemfile "gemfiles/modular/templating.gemfile"')
    expect(updated.index('eval_gemfile "gemfiles/modular/templating.gemfile"')).to be < updated.index("if Gem::Version.new(RUBY_VERSION)")
    expect(updated.index('eval_gemfile "gemfiles/modular/templating.gemfile"')).to be < updated.index("# The style toolchain includes dependencies that require Ruby 3.3 or newer.")
    expect(updated.index("# The style toolchain includes dependencies that require Ruby 3.3 or newer.")).to be < updated.index("if Gem::Version.new(RUBY_VERSION)")
    expect(updated.scan('eval_gemfile "gemfiles/modular/templating.gemfile"').length).to eq(2)
    expect(updated).to include(%(!ENV.fetch("STRUCTUREDMERGE_DEV", "").strip.empty?))
    expect(described_class.send(:normalize_appraisal_root_templating_gate, updated, facts)).to eq(updated)
  end

  describe "Appraisal root templating gate with kettle-jem's own facts" do
    let(:facts) do
      gemspec = Gem::Specification.load(File.expand_path("../../kettle-jem.gemspec", __dir__))
      {package: {name: gemspec.name, runtime_dependencies: gemspec.runtime_dependencies}}
    end
    let(:root_gemfile) do
      <<~RUBY
        source "https://gem.coop"

        gemspec

        if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.2")
          if respond_to?(:generator_only)
            generator_only do
              eval_gemfile "gemfiles/modular/style.gemfile"
            end
          else
            eval_gemfile "gemfiles/modular/style.gemfile"
          end
        end
      RUBY
    end

    # Evaluates the gemfile under plain Bundler semantics (no generator_only)
    # and returns the paths passed to eval_gemfile.
    def plain_bundler_evals(gemfile, env)
      dsl = Class.new do
        attr_reader :evals

        def initialize = @evals = []
        def source(*) = nil
        def gemspec(*) = nil
        def eval_gemfile(path) = @evals << path
      end.new
      stub_env(env) { dsl.instance_eval(gemfile) }
      dsl.evals
    end

    def stub_env(env)
      allow(ENV).to receive(:fetch).and_call_original
      env.each { |key, value| allow(ENV).to receive(:fetch).with(key, anything).and_return(value) }
      yield
    end

    it "loads templating.gemfile under plain Bundler when STRUCTUREDMERGE_DEV is set" do
      updated = described_class.send(:normalize_appraisal_root_templating_gate, root_gemfile, facts)

      expect(plain_bundler_evals(updated, "K_JEM_TEMPLATING" => "false", "STRUCTUREDMERGE_DEV" => "/abs/gems"))
        .to include("gemfiles/modular/templating.gemfile")
      expect(plain_bundler_evals(updated, "K_JEM_TEMPLATING" => "false", "STRUCTUREDMERGE_DEV" => ""))
        .not_to include("gemfiles/modular/templating.gemfile")
      expect(described_class.send(:normalize_appraisal_root_templating_gate, updated, facts)).to eq(updated)
    end

    it "replaces a hand-maintained STRUCTUREDMERGE_DEV gate with the canonical gate" do
      legacy = root_gemfile.sub("gemspec\n", <<~RUBY)
        gemspec

        if respond_to?(:generator_only)
          generator_only do
            eval_gemfile "gemfiles/modular/templating.gemfile" if ENV.fetch("K_JEM_TEMPLATING", "false").casecmp("true").zero?
          end
        end
        if !respond_to?(:generator_only) && (ENV.fetch("K_JEM_TEMPLATING", "false").casecmp("true").zero? ||
             !ENV.fetch("STRUCTUREDMERGE_DEV", "").strip.empty?)
          eval_gemfile "gemfiles/modular/templating.gemfile"
        end
      RUBY

      updated = described_class.send(:normalize_appraisal_root_templating_gate, legacy, facts)

      expect(updated).to include(described_class::APPRAISAL_ROOT_TEMPLATING_GATE)
      expect(updated.scan('eval_gemfile "gemfiles/modular/templating.gemfile"').length).to eq(2)
    end
  end

  it "loads local core dependencies while generating Appraisal Gemfiles" do
    facts = {package: {runtime_dependencies: [{name: "structuredmerge-core"}]}}
    template = File.read(File.expand_path("../../lib/kettle/jem/templates/Appraisal.root.gemfile.example", __dir__))

    updated = described_class.send(:normalize_appraisal_root_templating_gate, template, facts)

    expect(updated).to include('eval_gemfile "gemfiles/modular/templating.gemfile"')
    expect(updated).to include('ENV.fetch("K_JEM_TEMPLATING", "false")')
    expect(updated.index("generator_only do")).to be < updated.index('eval_gemfile "gemfiles/modular/templating.gemfile"')
    expect(updated.index('eval_gemfile "gemfiles/modular/templating.gemfile"')).to be < updated.index("if Gem::Version.new(RUBY_VERSION)")
  end

  it "reattaches the style-gate comment when a generator gate already exists" do
    facts = {package: {runtime_dependencies: [{name: "kettle-jem"}]}}
    root_gemfile = <<~RUBY
      # The style toolchain includes dependencies that require Ruby 3.3 or newer.
      if respond_to?(:generator_only)
        generator_only do
          if ENV.fetch("K_JEM_TEMPLATING", "false").casecmp("true").zero?
            eval_gemfile "gemfiles/modular/templating.gemfile"
          end
        end
      end
      if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.3")
        eval_gemfile "gemfiles/modular/style.gemfile"
      end
    RUBY

    updated = described_class.send(:normalize_appraisal_root_templating_gate, root_gemfile, facts)
    comment = "# The style toolchain includes dependencies that require Ruby 3.3 or newer."

    expect(updated.index('eval_gemfile "gemfiles/modular/templating.gemfile"')).to be < updated.index(comment)
    expect(updated.index(comment)).to be < updated.index("if Gem::Version.new(RUBY_VERSION)")
    expect(described_class.send(:normalize_appraisal_root_templating_gate, updated, facts)).to eq(updated)
  end

  it "does not checksum-skip Appraisal root finalization" do
    report = {
      relative_path: "Appraisal.root.gemfile",
      metadata: {template_source_preference: {strategy: "accept_template"}},
      request_envelope: {request: {recipe_name: "supplied_template_source_application"}}
    }

    expect(described_class.send(:checksum_cache_safe_report?, report)).to be(false)
  end

  it "gates the appraisal style toolchain on Ruby 3.3" do
    template_path = File.join(described_class::PACKAGED_TEMPLATE_ROOT, "Appraisal.root.gemfile.example")
    template = File.read(template_path)

    expect(template).to include("# The style toolchain includes dependencies that require Ruby 3.3 or newer.")
    expect(template).to include('if Gem::Version.new(RUBY_VERSION) >= Gem::Version.new("3.3")')
  end

  it "wires direct sibling nomono overrides into Appraisal.root.gemfile without leaking into Appraisal2" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("appraisal-root-direct-siblings", tmp_root) do |workspace|
      sibling = File.join(workspace, "gemserver-purl")
      member = File.join(workspace, "gemserver-gem_coop")
      write_tree(sibling, {
        "gemserver-purl.gemspec" => <<~RUBY
          Gem::Specification.new do |spec|
            spec.name = "gemserver-purl"
            spec.version = "0.1.0"
            spec.summary = "Sibling gem"
          end
        RUBY
      })
      write_tree(member, {
        "gemserver-gem_coop.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "gemserver-gem_coop"
            spec.version = "0.1.0"
            spec.summary = "Dependent gem"
            spec.homepage = "https://github.com/rubythems/gemserver-gem_coop"
            spec.metadata["source_code_uri"] = "https://github.com/rubythems/gemserver-gem_coop"
            spec.add_dependency "gemserver-purl", "= 0.1.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - Appraisal.root.gemfile
        YAML
      })

      described_class.apply_project(member, env: {}, run_options: {accept: true, skip_drift_check: true})
      first = File.read(File.join(member, "Appraisal.root.gemfile"))

      expect(first).to include("# Direct sibling dependencies (env-switched via RUBYTHEMS_DEV)")
      expect(first).to include("gemserver-purl")
      expect(first).to include("!respond_to?(:generator_only) &&")
      expect(first).to include('path_env: "RUBYTHEMS_DEV"')
      expect(first).to include('File.expand_path("Appraisal.root.gemfile.lock", __dir__)')
      expect(first).to include('gem "nomono"')
      expect(first.index("gemspec")).to be < first.index("direct_sibling_gems = %w[")
      expect(first.index("eval_nomono_gems(")).to be < first.index("if Gem::Version.new(RUBY_VERSION)")

      # Idempotent on rerun (no duplicated direct-sibling blocks)
      described_class.apply_project(member, env: {}, run_options: {accept: true, skip_drift_check: true})
      second = File.read(File.join(member, "Appraisal.root.gemfile"))
      expect(second).to eq(first)
      expect(second.scan("direct_sibling_gems = %w[").length).to eq(1)

      # Appraisal::Gemfile responds to :generator_only and does NOT define eval_nomono_gems;
      # evaluating under that receiver with RUBYTHEMS_DEV set must skip nomono and leak no path gems.
      stub_env("RUBYTHEMS_DEV" => workspace)
      receiver = Object.new
      recorded_gems = []
      receiver.define_singleton_method(:source) { |_url| nil }
      receiver.define_singleton_method(:gemspec) { nil }
      receiver.define_singleton_method(:generator_only) { |&blk| blk.call }
      receiver.define_singleton_method(:eval_gemfile) { |_path| nil }
      receiver.define_singleton_method(:gem) { |*args| recorded_gems << args }
      expect { receiver.instance_eval(second, "Appraisal.root.gemfile") }.not_to raise_error
      expect(recorded_gems).to be_empty

      # Under a plain Bundler receiver (no generator_only) with the env gate
      # OFF, the nomono declaration still evaluates — Bundler rewrites the
      # lockfile on any bundle run whose env disables the gate, and the
      # declaration must survive so release bootstrap isolation always finds
      # nomono locked from the registry (structuredmerge-ruby#198).
      hide_env("RUBYTHEMS_DEV", "K_JEM_TEMPLATING")
      plain = Object.new
      plain_gems = []
      plain.define_singleton_method(:source) { |_url| nil }
      plain.define_singleton_method(:gemspec) { nil }
      plain.define_singleton_method(:eval_gemfile) { |_path| nil }
      plain.define_singleton_method(:gem) { |*args| plain_gems << args }
      expect { plain.instance_eval(second, "Appraisal.root.gemfile") }.not_to raise_error
      expect(plain_gems.map(&:first)).to include("nomono")
      # Old-Ruby compatibility lanes (which bundle the appraisal root on every
      # supported Ruby) skip the declaration: nomono itself requires Ruby >= 3.2.
      expect(second).to include('Gem::Version.new(RUBY_VERSION) < Gem::Version.new("3.2")')
    end
  end

  it "omits and removes direct sibling blocks in Appraisal.root.gemfile when no sibling dependencies exist" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("appraisal-root-no-siblings", tmp_root) do |root|
      write_tree(root, {
        "solo.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "solo"
            spec.version = "0.1.0"
            spec.summary = "Standalone gem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - Appraisal.root.gemfile
        YAML
      })

      described_class.apply_project(root, env: {}, run_options: {accept: true, skip_drift_check: true})
      content = File.read(File.join(root, "Appraisal.root.gemfile"))
      expect(content).not_to include("direct_sibling_gems")
      expect(content).not_to include("eval_nomono_gems")
    end
  end

  it "converges an existing injected kettle-jem dependency to the running version" do
    # Non-path mode: the running version, not the static released floor. Pin
    # the env so a job-level STRUCTUREDMERGE_DEV cannot flip the assertion.
    stub_env("STRUCTUREDMERGE_DEV" => "false")
    updated = described_class.ensure_monorepo_root_gemfile_dependencies(
      "source \"https://gem.coop\"\ngem \"kettle-jem\", \">= 7.0\"\n"
    )

    expect(updated).to include(
      "gem \"kettle-jem\", \"~> #{Kettle::Jem::Version.major}.#{Kettle::Jem::Version.minor}\", \">= #{Kettle::Jem::Version::VERSION}\""
    )
    expect(updated.scan(/^gem "kettle-jem"/).length).to eq(1)
  end

  it "removes prohibited legacy release tools from the managed root Gemfile" do
    updated = described_class.ensure_monorepo_root_gemfile_dependencies(
      "source \"https://gem.coop\"\ngem \"gem-release\", \"~> 2\"\n"
    )

    expect(updated).not_to include('gem "gem-release"')
  end

  it "removes gems superseded by a template-provided replacement from the managed root Gemfile" do
    updated = described_class.ensure_monorepo_root_gemfile_dependencies(
      "source \"https://gem.coop\"\ngem \"appraisal\"\ngem \"turbo_tests\"\n"
    )

    expect(updated).not_to include('gem "appraisal"')
    expect(updated).not_to include('gem "turbo_tests"')
  end

  it "removes overrides of Bundler's built-in git sources and keeps other git sources" do
    updated = described_class.remove_gemfile_builtin_git_source_overrides(<<~RUBY)
      source "https://gem.coop"

      git_source(:github) { |repo_name| "git@github.com:\#{repo_name}.git" }
      git_source(:gist) { |repo_name| "https://gist.github.com/\#{repo_name}.git" }
      git_source(:bitbucket) do |repo_name|
        "https://bitbucket.org/\#{repo_name}.git"
      end
      git_source(:codeberg) { |repo_name| "https://codeberg.org/\#{repo_name}" }

      gem "rubocop-packaging", github: "pboling/rubocop-packaging"
    RUBY

    expect(updated).not_to include("git_source(:github)")
    expect(updated).not_to include("git_source(:gist)")
    expect(updated).not_to include("git_source(:bitbucket)")
    expect(updated).not_to include("bitbucket.org")
    expect(updated).to include("git_source(:codeberg)")
    expect(updated).to include('gem "rubocop-packaging", github: "pboling/rubocop-packaging"')
  end

  it "removes a git_source(:github) override from the managed root Gemfile" do
    updated = described_class.ensure_monorepo_root_gemfile_dependencies(
      "source \"https://gem.coop\"\ngit_source(:github) { |repo_name| \"https://github.com/\#{repo_name}\" }\n"
    )

    expect(updated).not_to include("git_source(:github)")
  end

  it "removes a destination git_source(:github) override when templating the main Gemfile" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-builtin-git-source", tmp_root) do |root|
      write_tree(root, {
        "example-gem.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example-gem"
            spec.summary = "Example Gem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Gemfile
        YAML
        "Gemfile" => <<~RUBY,
          # frozen_string_literal: true

          source "https://gem.coop"

          git_source(:github) { |repo_name| "git@github.com:\#{repo_name}.git" }
          git_source(:codeberg) { |repo_name| "https://codeberg.org/\#{repo_name}" }

          gem "destination-only"
        RUBY
        "template/Gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          source "https://gem.coop"

          git_source(:codeberg) { |repo_name| "https://codeberg.org/\#{repo_name}" }

          gem "shared-tool"
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Gemfile" }
      content = report.fetch(:final_content)

      expect(content).not_to include("git_source(:github)")
      expect(content).to include("git_source(:codeberg)")
      expect(content).to include('gem "shared-tool"')
      expect(File.read(File.join(root, "Gemfile"))).to eq(content)
    end
  end

  it "replaces declared kettle-dev dependencies with local paths without duplicate declarations" do
    template = File.read(File.expand_path("../../lib/kettle/jem/templates/gemfiles/modular/templating_local.gemfile.example", __dir__))
    coverage_template = File.read(File.expand_path("../../lib/kettle/jem/templates/gemfiles/modular/coverage_local.gemfile.example", __dir__))

    expect(template).to include("  html-merge\n")
    expect(template).to include(
      "structuredmerge_local_gems_to_eval = structuredmerge_local_gems - %w[{KJ|PACKAGE_NAME}]"
    )
    expect(template).not_to include(
      "structuredmerge_local_gems_to_eval = structuredmerge_local_gems - %w[{KJ|PACKAGE_NAME}] - declared_gems"
    )
    expect(template).to include(
      "kettle_dev_local_gems_to_eval = kettle_dev_local_gems - %w[{KJ|PACKAGE_NAME}]"
    )
    expect(coverage_template).to include(
      "local_gems_to_eval = local_gems - %w[{KJ|PACKAGE_NAME}]"
    )
    [template, coverage_template].each do |gemfile_template|
      expect(gemfile_template.scan("kettle_dev_nomono_options =").length).to eq(1)
      expect(gemfile_template.scan("**kettle_dev_nomono_options").length).to eq(1)
      expect(gemfile_template).to include("requirements: local_gem_requirements")
      expect(gemfile_template).not_to include("@dependencies", "kettle_dev_local_path", "declared_gems")
    end
    expect(template.scan('vendored_gems_env: "VENDORED_GEMS"').length).to eq(1)
    expect(template.scan('vendor_gem_dir_env: "VENDOR_GEM_DIR"').length).to eq(1)
    expect(template).to include("**structuredmerge_nomono_options")
    expect(template).not_to include("platform :mri do")
  end

  it "renders local templating requirements from project dependency facts after merging" do
    Dir.mktmpdir("local-template-requirements-", ENV.fetch("TMPDIR", nil)) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.version = "1.0.0"
            spec.summary = "Example"
            spec.add_dependency "kettle-dev", "~> 3.1", ">= 3.1.17"
            spec.add_dependency "lockstep-sibling", "= 1.0.0"
            spec.add_development_dependency "kettle-test", "~> 1.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          files:
            gemfiles/modular/templating_local.gemfile:
              strategy: merge
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/templating_local.gemfile
        YAML
        "gemfiles/modular/templating_local.gemfile" => <<~RUBY
          structuredmerge_local_gems = %w[ast-merge]
          local_gem_requirements = {"kettle-dev" => ["= 0.0.1"]}
        RUBY
      })

      described_class.apply_project(root, env: {})
      content = File.read(File.join(root, "gemfiles/modular/templating_local.gemfile"))

      expect(content).to include('"kettle-dev" => ["~> 3.1", ">= 3.1.17"]')
      expect(content).to include('"kettle-test" => ["~> 1.0"]')
      expect(content).not_to include("= 0.0.1")
      # Exact pins are not materialized: the gemspec directive enforces them
      # dynamically, and a literal copy would go stale on the next version bump.
      expect(content).not_to include("lockstep-sibling")
      expect(content.scan("requirements: local_gem_requirements").length).to eq(2)
    end
  end

  it "loads nomono's Bundler DSL from a path-locked checkout" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    bootstrap = described_class.send(:local_gemfile_nomono_bootstrap, "example")
    marker_env = "KETTLE_JEM_TEST_NOMONO_BOOTSTRAP_MARKER"
    allow(ENV).to receive(:fetch).and_call_original

    [
      {project: "nomono", lock_path: "."},
      {project: "example", lock_path: "../nomono"}
    ].each do |shape|
      Dir.mktmpdir("kettle-jem-nomono-path-bootstrap", tmp_root) do |workspace|
        project_root = File.join(workspace, shape.fetch(:project))
        nomono_root = File.join(workspace, "nomono")
        marker_path = File.join(workspace, "loaded-nomono-source")
        project_relative_path = shape.fetch(:lock_path)
        gemfile_entry = if shape.fetch(:project) == "nomono"
          %(gem "nomono", path: ".")
        else
          %(gem "nomono", path: "../nomono")
        end

        write_tree(workspace, {
          "#{shape.fetch(:project)}/Gemfile" => <<~RUBY,
            source "https://gem.coop"
            #{gemfile_entry}
            eval_gemfile "gemfiles/modular/bootstrap.gemfile"
          RUBY
          "#{shape.fetch(:project)}/gemfiles/modular/bootstrap.gemfile" => bootstrap,
          "#{shape.fetch(:project)}/Gemfile.lock" => <<~LOCK,
            PATH
              remote: #{project_relative_path}
              specs:
                nomono (1.1.6)

            DEPENDENCIES
              nomono!
          LOCK
          "nomono/nomono.gemspec" => <<~RUBY,
            Gem::Specification.new do |spec|
              spec.name = "nomono"
              spec.version = "1.1.6"
              spec.summary = "Nomono"
              spec.authors = ["Example"]
              spec.files = []
            end
          RUBY
          "nomono/lib/nomono/bundler.rb" => <<~RUBY
            File.write(ENV.fetch("KETTLE_JEM_TEST_NOMONO_BOOTSTRAP_MARKER"), __FILE__)
          RUBY
        })

        allow(ENV).to receive(:fetch).with(marker_env).and_return(marker_path)
        Bundler::Dsl.evaluate(File.join(project_root, "Gemfile"), nil, {})

        expect(File.read(marker_path)).to eq(File.join(nomono_root, "lib/nomono/bundler.rb"))
      end
    end
  end

  it "evaluates a generated local coverage Gemfile with a declared kettle-dev path override" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-local-kettle-dev-override", tmp_root) do |root|
      workspace_root = File.join(root, "workspace")
      kettle_dev_path = File.join(workspace_root, "kettle-dev")
      coverage_template = File.read(
        File.expand_path("../../lib/kettle/jem/templates/gemfiles/modular/coverage_local.gemfile.example", __dir__)
      )
      nomono_dsl_stub = <<~RUBY
        def nomono_gems(gems:, **)
          gems.to_h { |name| [name, File.join(ENV.fetch("KETTLE_DEV_DEV"), name)] }
        end

        def eval_nomono_gems(gems:, requirements: {}, **)
          nomono_gems(gems: gems).each do |name, path|
            gem name, *Array(requirements[name]), path: path
          end
        end
      RUBY
      coverage_local_gemfile = coverage_template
        .gsub("{KJ|LOCAL_GEMFILE_NOMONO_BOOTSTRAP}", nomono_dsl_stub)
        .gsub("{KJ|KETTLE_DEV_LOCAL_GEMS}", "kettle-dev")
        .gsub("{KJ|LOCAL_GEM_REQUIREMENTS}", {"kettle-dev" => ["~> 3.0", ">= 3.0.34"]}.inspect)
        .gsub("{KJ|PACKAGE_NAME}", "example")

      write_tree(root, {
        "Gemfile" => <<~RUBY,
          source "https://gem.coop"

          gemspec
          eval_gemfile "gemfiles/modular/coverage_local.gemfile"
        RUBY
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.version = "0.1.0"
            spec.summary = "Example"
            spec.authors = ["Example"]
            spec.files = []
            spec.add_development_dependency "kettle-dev", "~> 3.0", ">= 3.0.34"
          end
        RUBY
        "gemfiles/modular/coverage_local.gemfile" => coverage_local_gemfile,
        "workspace/kettle-dev/kettle-dev.gemspec" => <<~RUBY
          Gem::Specification.new do |spec|
            spec.name = "kettle-dev"
            spec.version = "3.0.34"
            spec.summary = "Kettle Dev"
            spec.authors = ["Example"]
            spec.files = []
          end
        RUBY
      })

      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("KETTLE_DEV_DEV").and_return(workspace_root)
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("KETTLE_DEV_DEV").and_return(workspace_root)
      allow(ENV).to receive(:fetch).with("KETTLE_DEV_DEV", "false").and_return(workspace_root)
      definition = Bundler::Dsl.evaluate(File.join(root, "Gemfile"), nil, {})
      dependency = definition.dependencies.find { |candidate| candidate.name == "kettle-dev" }

      expect(definition.dependencies.count { |candidate| candidate.name == "kettle-dev" }).to eq(1)
      expect(dependency.requirement).to eq(Gem::Requirement.new("~> 3.0", ">= 3.0.34"))
      expect(dependency.source.path.to_s).to eq(kettle_dev_path)
    end
  end

  it "omits kettle-family from its own main Gemfile dependency token" do
    runtime = described_class.send(
      :project_runtime_facts,
      {},
      {},
      package_name: "kettle-family",
      source_url: "https://github.com/kettle-dev/kettle-family",
      author_domain: "example.test",
      min_ruby: ">= 3.2",
      test_min_ruby: Gem::Version.new("3.2"),
      version: "1.2.0"
    )
    tokens = described_class.send(:project_runtime_template_tokens, runtime)

    expect(tokens.fetch("KJ|KETTLE_DEV_LOCAL_GEMS")).to include("kettle-family")
    expect(tokens.fetch("KJ|MAIN_GEMFILE_KETTLE_FAMILY_GEM")).to eq("")
  end

  it "exposes package summary and description tokens for generated metadata" do
    tokens = described_class.send(
      :template_tokens,
      {
        package: {
          name: "example",
          summary: "Example summary",
          description: "Example description"
        },
        rubygems: {},
        project_runtime: {}
      },
      {}
    )

    expect(tokens.fetch("KJ|PACKAGE_SUMMARY")).to eq("Example summary")
    expect(tokens.fetch("KJ|PACKAGE_DESCRIPTION")).to eq("Example description")
  end

  it "templates spec helper coverage bootstrap before loading the library" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)

    Dir.mktmpdir("kettle-jem-spec-helper-coverage", tmp_root) do |root|
      write_tree(root, {
        "example-gem.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example-gem"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          project_emoji: 🧪
          rubygems:
            entrypoint_require: "example/gem"
            namespace: "Example::Custom"
          templates:
            root: packaged
            apply: true
            entries:
              - spec/spec_helper.rb
        YAML
        "spec/spec_helper.rb" => <<~RUBY
          # frozen_string_literal: true

          require "example/custom"

          RSpec.configure do |config|
            config.example_status_persistence_file_path = ".rspec_status"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "spec/spec_helper.rb"
      end
      content = report.fetch(:final_content)

      expect(content.index('require "kettle-soup-cover"')).to be < content.index('require "example/custom"')
      expect(content).to include("if Kettle::Soup::Cover::DO_COV")
      expect(content).to include('require "simplecov"')
      expect(content.index('require "simplecov"')).to be < content.index('require "kettle/soup/cover/config"')
      expect(content.index('require "kettle/soup/cover/config"')).to be < content.index("SimpleCov.start")
      expect(content).to include("SimpleCov.start")
      expect(content).to include('require "kettle/test/rspec"')
      expect(content).to include("installs harness helpers documented in spec/README.md")
      expect(content.scan('require "example/custom"').size).to eq(1)
    end
  end

  it "preserves destination spec helper support wiring while adding template bootstrap" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)

    Dir.mktmpdir("kettle-jem-spec-helper-custom-wiring", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          project_emoji: 🧪
          rubygems:
            entrypoint_require: "example/custom"
            namespace: "Example::Custom"
          templates:
            root: packaged
            apply: true
            entries:
              - spec/spec_helper.rb
          files:
            spec:
              spec_helper.rb:
                strategy: merge
                preference: destination
                add_template_only_nodes: false
        YAML
        "spec/spec_helper.rb" => <<~RUBY
          # frozen_string_literal: true

          # Internal ENV config
          require_relative "config/debug"
          require_relative "config/vcr"

          require "kettle/test/rspec"
          require "example-gem"

          # Internal RSpec & related config
          require_relative "support/shared_contexts/with_rake"
          require_relative "support/shared_contexts/with_mocked_git_adapter"

          RSpec.configure do |config|
            config.include_context "with mocked git adapter"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "spec/spec_helper.rb"
      end
      content = report.fetch(:final_content)

      # add_template_only_nodes: false keeps coverage bootstrap out of a
      # destination-owned helper while preserving its existing harness wiring.
      expect(content).not_to include('require "kettle-soup-cover"')
      expect(content).not_to include("Kettle::Soup::Cover::DO_COV")
      expect(content).not_to include('require "simplecov"')
      expect(content.scan('require "kettle/test/rspec"').size).to eq(1)
      expect(content).to include("installs harness helpers documented in spec/README.md")
      expect(content.scan('require "example-gem"').size).to eq(1)
      expect(content).not_to include('require "example/gem"')
      expect(content).not_to include("require \"kettle/test/rspec\"\n\n\n# Internal ENV config")
      expect(content).to include('require_relative "config/debug"')
      expect(content).to include('require_relative "config/vcr"')
      expect(content).to include('require_relative "support/shared_contexts/with_rake"')
      expect(content).to include('require_relative "support/shared_contexts/with_mocked_git_adapter"')
      expect(content).to include('config.include_context "with mocked git adapter"')
    end
  end

  it "adds the kettle-test helper documentation comment when merging an existing spec helper" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)

    Dir.mktmpdir("kettle-jem-spec-helper-helper-doc-merge", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          project_emoji: 🧪
          rubygems:
            entrypoint_require: "example"
          templates:
            root: packaged
            apply: true
            entries:
              - spec/spec_helper.rb
          files:
            spec:
              spec_helper.rb:
                strategy: merge
                preference: destination
                add_template_only_nodes: false
        YAML
        "spec/spec_helper.rb" => <<~RUBY
          # frozen_string_literal: true

          # External RSpec & related config
          require "kettle/test/rspec"

          require "example"

          RSpec.configure do |config|
            config.example_status_persistence_file_path = ".rspec_status"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {skip_commit: true})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "spec/spec_helper.rb"
      end
      content = report.fetch(:final_content)

      expect(report.fetch(:changed)).to be(true)
      expect(content).to include(<<~RUBY)
        require "kettle/test/rspec"
        # `kettle/test/rspec` installs harness helpers documented in spec/README.md.
      RUBY
      expect(content).not_to include("config.disable_monkey_patching!")
      expect(File.read(File.join(root, "spec", "spec_helper.rb"))).to eq(content)
    end
  end

  it "treats packaged local Gemfiles as template-owned by default" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-packaged-local-gemfile-default-strategy", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/style_local.gemfile
        YAML
        "gemfiles/modular/style_local.gemfile" => <<~RUBY
          # frozen_string_literal: true

          local_gems = %w[
            local-only
            rubocop-ruby2_3
          ]
        RUBY
      })

      plan = described_class.plan_project(root, env: {})
      report = plan.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/style_local.gemfile"
      end
      content = report.fetch(:final_content)

      expect(report.dig(:metadata, :template_source_preference)).to include(strategy: "accept_template")
      expect(content).to include("rubocop-ruby")
      expect(content).to include("declared_gems = instance_variable_get(:@dependencies).to_a.map(&:name)")
      expect(content).to include("local_gem_requirements = {")
      expect(content).to include("local_gems_to_eval = local_gems.select do |gem|")
      expect(content).to include("reqs && local_gem_satisfies?(gem, reqs, dev_root)")
      expect(content).to include("requirements: local_gem_requirements")
      expect(content).to include("declared_gems")
      expect(content).to include("gems: local_gems_to_eval")
      expect(content).to include('require "nomono/bundler"')
      expect(content).to include("nomono_activation_requirements")
      expect(content).to include("nomono_lockfile")
      expect(content).to include("Bundler::LockfileParser")
      expect(content).to include("Bundler::Source::Path")
      expect(content).to include("nomono_local_loader")
      expect(content).to include('File.join(nomono_locked_spec.source.path, "lib", "nomono", "bundler")')
      expect(content).not_to include("local-only")
      expect(content).not_to include("rubocop-ruby2_3")
    end
  end

  it "normalizes obsolete nomono activation ceremony in merged local Gemfiles" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-local-gemfile-nomono-loader-cleanup", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          files:
            gemfiles/modular/coverage_local.gemfile:
              strategy: merge
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/coverage_local.gemfile
        YAML
        "gemfiles/modular/coverage_local.gemfile" => <<~RUBY
          # frozen_string_literal: true

          # Local path overrides for development.
          # Loaded by the associated non-local gemfile when KETTLE_DEV_DEV != "false".

          # Bootstrapping nomono here cannot rely on a plain `gem "nomono", ...` line.
          # Bundler records that dependency during Gemfile evaluation, but it does not
          # activate that exact version before the immediate `require "nomono/bundler"`.
          nomono_activation_requirements = ["~> 1.0", ">= 1.0.8"]
          nomono_lockfile = File.expand_path("../../Gemfile.lock", __dir__)
          if File.file?(nomono_lockfile)
            nomono_locked_spec = Bundler::LockfileParser
              .new(Bundler.read_file(nomono_lockfile))
              .specs
              .find { |spec| spec.name == "nomono" }
            nomono_locked = nomono_locked_spec &&
              Gem::Requirement.new(nomono_activation_requirements).satisfied_by?(nomono_locked_spec.version)
            if nomono_locked
              nomono_activation_requirements = ["= \#{nomono_locked_spec.version}"]
            end
          end
          Kernel.send(:gem, "nomono", *nomono_activation_requirements)
          require "nomono/bundler"

          local_gems = ["custom-local"]
        RUBY
      })

      plan = described_class.plan_project(root, env: {})
      report = plan.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/coverage_local.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content.scan(/^[ \t]*require "nomono\/bundler"$/).size).to eq(1)
      expect(content).to match(/nomono_activation_requirements = \["~> 1\.1", ">= 1\.1\.\d+"\]/)
      expect(content).to include('nomono_already_activated = Gem.loaded_specs["nomono"]')
      expect(content).to include("!nomono_already_activated || !nomono_requirement.satisfied_by?(nomono_already_activated.version)")
      expect(content).to include("nomono_eval_gemfile = Array(instance_variable_get(:@gemfiles)).first")
      expect(content).to include("nomono_lockfile")
      expect(content).to include("File.expand_path(nomono_eval_gemfile.to_s)}.lock")
      expect(content).to include("Gem.use_paths(Gem.dir, Gem.path + nomono_fallback_paths)")
      expect(content).to include("Bundler::LockfileParser")
      expect(content).to include('Gem::Specification.find_all_by_name("nomono")')
      expect(content).to include('Kernel.send(:gem, "nomono"')
      expect(content).to include('root: ["src", "my", "kettle-dev"]')

      normalized_again = described_class.normalize_local_gemfile_nomono_bootstrap(content)
      expect(normalized_again).to eq(content)
      expect(content.scan(/^nomono_local_loader =/).size).to eq(1)
      expect(content.scan(/^nomono_activation_requirements =/).size).to eq(1)

      lines = content.lines
      marker_index = lines.index { |line| line.start_with?("local_gems =") }
      bootstrap_lines = lines[0...marker_index]
      nested_duplicate = [
        *lines[0...marker_index],
        "if true\n",
        *bootstrap_lines.drop_while { |line| line.start_with?("#") },
        "end\n",
        *lines[marker_index..]
      ].join
      duplicated = [nested_duplicate, bootstrap_lines.join].join("\n")
      repaired = described_class.normalize_local_gemfile_nomono_bootstrap(duplicated)

      expect(repaired.scan(/^nomono_local_loader =/).size).to eq(1)
      expect(repaired.scan(/^nomono_activation_requirements =/).size).to eq(1)
      expect(repaired.scan(/^# Bootstrapping nomono here/).size).to eq(1)
      expect(Prism.parse(repaired)).to be_success
      expect(repaired).not_to end_with("\n\n")
      expect(described_class.normalize_local_gemfile_nomono_bootstrap(repaired)).to eq(repaired)

      bootstrap = described_class.send(:local_gemfile_nomono_bootstrap, nil)
      nested_bootstrap = described_class.send(:indent_source, bootstrap, 2)
      structuredmerge_duplicate = [
        "#{bootstrap}\n",
        "if true\n",
        "#{nested_bootstrap}\n",
        "end\n",
        "structuredmerge_local_gems = [\"local\"]\n"
      ].join
      structuredmerge_repaired = described_class.normalize_local_gemfile_nomono_bootstrap(structuredmerge_duplicate)

      expect(structuredmerge_repaired.scan(/^  nomono_local_loader =/)).to be_empty
      expect(structuredmerge_repaired.scan(/^nomono_local_loader =/).size).to eq(1)
      expect(structuredmerge_repaired.scan(/^# Bootstrapping nomono here/).size).to eq(1)
      expect(Prism.parse(structuredmerge_repaired)).to be_success
    end
  end

  it "loads nomono's own local Gemfiles from the local source tree" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-nomono-local-gemfile-self-loader", tmp_root) do |root|
      write_tree(root, {
        "nomono.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "nomono"
            spec.summary = "Nomono"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/coverage_local.gemfile
        YAML
      })

      plan = described_class.plan_project(root, env: {})
      report = plan.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/coverage_local.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).to include('require "nomono/bundler"')
      expect(content).not_to include("require_relative")
      expect(content).to include("nomono_activation_requirements")
      expect(content).to include("nomono_lockfile")
      expect(content).to include("Bundler::LockfileParser")
      expect(content).to include('root: ["src", "my", "kettle-dev"]')
    end
  end

  it "excludes the current gem and already declared gems from documentation local path overrides" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-documentation-local-gemfile-self-exclusion", tmp_root) do |root|
      write_tree(root, {
        "yard-yaml.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "yard-yaml"
            spec.summary = "YARD YAML"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/documentation_local.gemfile
        YAML
      })

      plan = described_class.plan_project(root, env: {})
      report = plan.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/documentation_local.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).to include("local_gems = %w[yard-fence yard-galtzo yard-timekeeper]")
      expect(content).to include("declared_gems = instance_variable_get(:@dependencies).to_a.map(&:name)")
      expect(content).to include("local_gems_to_eval = local_gems - %w[] - declared_gems")
      expect(content).to include("gems: local_gems_to_eval")
    end
  end

  it "excludes the current gem from every local path override word array" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-local-gemfile-galtzo-self-exclusion", tmp_root) do |root|
      write_tree(root, {
        "turbo_tests2.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "turbo_tests2"
            spec.summary = "Turbo Tests"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/coverage_local.gemfile
        YAML
      })

      plan = described_class.plan_project(root, env: {})
      report = plan.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/coverage_local.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).not_to include("gems: %w[turbo_tests2]")
      expect(content).not_to include("- turbo_tests2")
    end
  end

  it "generates nomono in the main Gemfile before local workspace overrides need it" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-nomono", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - Gemfile
        YAML
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "Gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).to include('gem "nomono"')
      expect(content).not_to include("nomono_requirements")
      expect(content.index('gem "nomono"')).to be < content.index('eval_gemfile "gemfiles/modular/templating.gemfile"')
      expect(File.read(File.join(root, "Gemfile"))).to eq(content)
    end
  end

  it "does not generate a duplicate nomono dependency in nomono's own main Gemfile" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-nomono-self", tmp_root) do |root|
      write_tree(root, {
        "nomono.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "nomono"
            spec.summary = "Nomono"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - Gemfile
        YAML
      })

      apply = described_class.apply_project(root, env: {})
      content = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "Gemfile" }.fetch(:final_content)

      expect(content).not_to include('gem "nomono"')
      expect(content).not_to include("nomono_requirements =")
      expect(File.read(File.join(root, "Gemfile"))).to eq(content)
    end
  end

  it "adds nomono bootstrap to existing main Gemfiles before templating local overrides" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-main-gemfile-existing-nomono", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
          end
        RUBY
        "Gemfile" => <<~RUBY,
                  # frozen_string_literal: true

                  source "https://gem.coop"

                  gemspec

                  eval_gemfile "gemfiles/modular/templating.gemfile" if
          ENV.fetch("K_JEM_TEMPLATING", "false").casecmp("true").zero? ||
          ENV.fetch("STRUCTUREDMERGE_DEV", "false").casecmp("false") != 0
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - Gemfile
        YAML
      })

      apply = described_class.apply_project(root, env: {})
      gemfile = File.read(File.join(root, "Gemfile"))

      expect(apply.fetch(:changed_files)).to include("Gemfile")
      expect(gemfile).to include('gem "nomono"')
      expect(gemfile).not_to include("nomono_requirements")
      expect(gemfile.index('gem "nomono"')).to be < gemfile.index('eval_gemfile "gemfiles/modular/templating.gemfile"')
    end
  end

  it "treats falsey TSLP_DEV values as unset rather than as local paths" do
    template = File.read(File.expand_path("../../lib/kettle/jem/templates/gemfiles/modular/templating.gemfile.example", __dir__))

    expect(template).to include("tslp_dev = nil if tslp_dev.empty? || %w[false 0 no off].include?(tslp_dev.downcase)")
    expect(template).to include("tslp_requirements = if tslp_dev.to_s.empty?")
    expect(template).to include('gem "tree_sitter_language_pack", *tslp_requirements')
  end

  it "selects the core dependency source through nomono in the modular templating bundle" do
    root_template = File.read(File.expand_path("../../lib/kettle/jem/templates/Gemfile.example", __dir__))
    modular_template = File.read(File.expand_path("../../lib/kettle/jem/templates/gemfiles/modular/templating.gemfile.example", __dir__))
    local_template = File.read(File.expand_path("../../lib/kettle/jem/templates/gemfiles/modular/templating_local.gemfile.example", __dir__))

    condition = root_template[/eval_gemfile "gemfiles\/modular\/templating.gemfile" if\n.*?(?=\n\n# Debugging)/m]

    expect(condition).to include('ENV.fetch("STRUCTUREDMERGE_CORE_DEV", "false").casecmp("false") != 0')
    expect(modular_template).to include("structuredmerge_core_remote")
    expect(modular_template).not_to include('gem "structuredmerge-core"')
    expect(modular_template).not_to include("PUBLISHED")
    expect(local_template).to include('path_env: "STRUCTUREDMERGE_CORE_DEV"')
    expect(local_template).to include('subdirs: {"structuredmerge-core" => "packages/ruby"}')
    expect(modular_template).not_to include('ENV["TREE_HAVER_BACKEND"]')
  end

  it "treats packaged CITATION.cff as template-owned metadata by default" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-packaged-citation-default-strategy", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.authors = ["Ada Lovelace"]
            spec.email = ["ada@example.com"]
            spec.metadata["source_code_uri"] = "https://github.com/acme/example"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          repository:
            topology: standalone
          templates:
            root: packaged
            apply: true
            entries:
              - CITATION.cff
          tokens:
            author:
              orcid: 0000-0001-2345-6789
        YAML
        "CITATION.cff" => <<~YAML
          cff-version: 1.2.0
          title: "example"
          identifiers:
            - type: url
              value: 'https://github.com/acme/example/tree/main/gems/example'
          repository-code: 'https://github.com/acme/example/tree/main/gems/example'
        YAML
      })

      plan = described_class.plan_project(root, env: {})
      report = plan.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "CITATION.cff"
      end
      content = report.fetch(:final_content)

      expect(report.dig(:metadata, :template_source_preference)).to include(strategy: "accept_template")
      expect(content).to include("repository-code: 'https://github.com/acme/example'")
      expect(content).not_to include("/gems/example")
    end
  end

  it "removes the destination package from arbitrary modular Gemfile dependency lists" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-modular-gemfile-self-dependency", tmp_root) do |root|
      write_tree(root, {
        "example-gem.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example-gem"
            spec.summary = "Example Gem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - gemfiles/modular/debug.gemfile
          files:
            gemfiles:
              modular:
                debug.gemfile:
                  strategy: accept_template
        YAML
        "gemfiles/modular/debug.gemfile" => <<~RUBY,
          # frozen_string_literal: true

          gem "existing"
        RUBY
        "template/gemfiles/modular/debug.gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          dependency_root = ENV["DEPENDENCY_ROOT"].to_s.strip

          if !dependency_root.empty?
            %w[
              debug
              example-gem
            ].each do |gem_name|
              gem gem_name, path: File.join(dependency_root, gem_name)
            end
          else
            gem "example-gem", ">= 1.0"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/debug.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).to include("debug")
      expect(content).not_to match(/^\s+example-gem$/)
      expect(content).not_to match(/^\s*gem\s+["']example-gem["']/)
      expect(File.read(File.join(root, "gemfiles/modular/debug.gemfile"))).to eq(content)
    end
  end

  it "removes gemspec runtime dependencies from modular Gemfile dependency lists" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-modular-gemfile-runtime-dependency", tmp_root) do |root|
      write_tree(root, {
        "yard-yaml.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "yard-yaml"
            spec.summary = "YARD YAML"
            spec.add_dependency("yaml-converter", "~> 0.2")
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - gemfiles/modular/documentation.gemfile
          files:
            gemfiles:
              modular:
                documentation.gemfile:
                  strategy: accept_template
        YAML
        "template/gemfiles/modular/documentation.gemfile.example" => <<~RUBY
          # frozen_string_literal: true

          # Documentation
          gem "kramdown", "~> 2.5", ">= 2.5.1", require: false
          gem "yaml-converter", "~> 0.2", ">= 0.2.3", require: false
          gem "yard", "~> 0.9", ">= 0.9.44", require: false
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/documentation.gemfile"
      end
      content = report.fetch(:final_content)

      expect(content).to include('gem "kramdown"')
      expect(content).to include('gem "yard"')
      expect(content).not_to include('gem "yaml-converter"')
      expect(File.read(File.join(root, "gemfiles/modular/documentation.gemfile"))).to eq(content)
    end
  end

  it "preserves path source overrides for gemspec runtime dependencies" do
    template = <<~RUBY
      core_root = ENV.fetch("STRUCTUREDMERGE_CORE_DEV")
      gem "structuredmerge-core", path: File.join(core_root, "packages/ruby")
    RUBY
    facts = {
      package: {
        name: "tree_haver",
        runtime_dependencies: [{name: "structuredmerge-core"}]
      }
    }

    recipe = {
      target_path: "gemfiles/modular/templating.gemfile",
      template_preference: {strategy: "accept_template"}
    }
    content = described_class.send(
      :finalize_gemfile_template_source,
      recipe,
      template,
      "",
      facts: facts,
      template_content: template
    )

    expect(content).to include('gem "structuredmerge-core", path: File.join(core_root, "packages/ruby")')
  end

  it "keeps a named modular dependency when materializing a missing Gemfile" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-modular-gemfile-materialization", tmp_root) do |root|
      write_tree(root, {
        "example-gem.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example-gem"
            spec.summary = "Example Gem"
            spec.add_dependency("mutex_m", "~> 0.2")
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - gemfiles/modular/mutex_m/r4/v0.3.gemfile
          files:
            gemfiles:
              modular:
                mutex_m/r4/v0.3.gemfile:
                  strategy: accept_template
        YAML
        "template/gemfiles/modular/mutex_m/r4/v0.3.gemfile.example" => <<~RUBY
          # Ruby >= 2.5
          gem "mutex_m", "~> 0.2"
        RUBY
      })

      apply = described_class.apply_project(root, env: {})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/mutex_m/r4/v0.3.gemfile"
      end
      content = report.fetch(:final_content)

      expect(report.fetch(:changed)).to be(true)
      expect(content).to include('gem "mutex_m", "~> 0.2"')
      expect(File.read(File.join(root, "gemfiles/modular/mutex_m/r4/v0.3.gemfile"))).to eq(content)
    end
  end

  it "keeps YARD linting in the documentation modular Gemfile" do
    content = File.read(File.join(described_class::PACKAGED_TEMPLATE_ROOT, "gemfiles", "modular", "documentation.gemfile.example"))

    expect_gem_dependency_declared(content, "yard-lint")
    expect(content).not_to include('gem "rdoc"')
    expect(content).not_to include("Gem::Version.new(RUBY_VERSION)")
  end

  it "generates shunted.gemfile entries from resolved development dependency Ruby floors" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    resolver = Class.new do
      # :reek:ControlParameter
      # :reek:UnusedParameters
      def versions(gem_name, requirements: nil)
        case gem_name
        when "example-shunted-gem"
          [{number: "1.9.2", ruby_version: ">= 3.3"}]
        when "rack-session"
          [
            {number: "1.0.1", ruby_version: ">= 2.3"},
            {number: "2.1.2", ruby_version: ">= 2.5"}
          ]
        when "rake"
          [{number: "13.2.1", ruby_version: ">= 2.6"}]
        else
          []
        end
      end

      # :reek:ControlParameter
      # :reek:UtilityFunction
      def min_ruby_version(gem_name, version)
        case gem_name
        when "example-shunted-gem"
          Gem::Version.new("3.3")
        when "rack-session"
          (version == "1.0.1") ? Gem::Version.new("2.3") : Gem::Version.new("2.5")
        else
          Gem::Version.new("2.6")
        end
      end

      # :reek:UtilityFunction
      def parse_min_ruby(requirement)
        Kettle::Jem::RubyGemsResolver.new.parse_min_ruby(requirement)
      end
    end.new

    Dir.mktmpdir("kettle-jem-shunted-gemfile", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.required_ruby_version = ">= 3.2"
            spec.add_development_dependency "example-shunted-gem", "~> 1.9"
            spec.add_development_dependency "rack-session", ">= 0"
            spec.add_development_dependency "rake", "~> 13.0"
          end
        RUBY
        "gemfiles/modular/shunted.gemfile" => <<~RUBY,
          # frozen_string_literal: true

          # local notes remain outside the generated block
        RUBY
        "gemfiles/modular/rack-session/r2.4/v2.0.gemfile" => <<~RUBY
          gem "rack-session", "< 2", github: "pboling/rack-session", branch: "fix-missing-rack-session"
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {rubygems_resolver: resolver})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/shunted.gemfile"
      end
      content = report.fetch(:final_content)

      expect(report.fetch(:request_envelope).fetch(:request).fetch(:provider_family)).to eq("ruby")
      expect(report.fetch(:request_envelope).fetch(:request).fetch(:provider_backend)).to eq("ast-crispr-ruby-prism")
      expect(report.fetch(:report_envelope).fetch(:report).fetch(:step_reports).first.fetch(:metadata).fetch(:provider_family)).to eq("ruby")
      expect(content).to include("# local notes remain outside the generated block")
      expect_gem_dependency_declared(content, "example-shunted-gem")
      expect(content).not_to include('gem "rack-session"')
      expect(content).not_to include('gem "rake"')
      expect(File.read(File.join(root, "gemfiles/modular/shunted.gemfile"))).to eq(content)

      described_class.apply_project(root, env: {}, run_options: {rubygems_resolver: resolver})
      reapplied = File.read(File.join(root, "gemfiles/modular/shunted.gemfile"))
      expect(reapplied.lines.count { |line| line.include?(Kettle::Jem::MANAGED_BLOCK_OPEN) }).to be <= 1
      expect(reapplied.lines.count { |line| line.include?(Kettle::Jem::MANAGED_BLOCK_CLOSE) }).to be <= 1
      expect(reapplied).to include("# local notes remain outside the generated block")

      described_class.apply_project(root, env: {}, run_options: {rubygems_resolver: resolver})
      expect(File.read(File.join(root, "gemfiles/modular/shunted.gemfile"))).to eq(reapplied)
    end
  end

  it "shunts against the CI test floor, not the gemspec's own (often much older) required_ruby_version" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    resolver = Class.new do
      # :reek:ControlParameter
      # :reek:UnusedParameters
      # :reek:UtilityFunction
      def versions(gem_name, requirements: nil)
        (gem_name == "example-shunted-gem") ? [{number: "1.0.0", ruby_version: ">= 2.5"}] : []
      end

      # :reek:UnusedParameters
      # :reek:UtilityFunction
      def min_ruby_version(gem_name, version)
        Gem::Version.new("2.5")
      end

      # :reek:UtilityFunction
      def parse_min_ruby(requirement)
        Kettle::Jem::RubyGemsResolver.new.parse_min_ruby(requirement)
      end
    end.new

    Dir.mktmpdir("kettle-jem-shunted-gemfile-ci-floor", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.required_ruby_version = ">= 1.8.7"
            spec.add_development_dependency "example-shunted-gem", ">= 0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          ruby:
            test_minimum: "2.6"
        YAML
        "gemfiles/modular/shunted.gemfile" => <<~RUBY
          # frozen_string_literal: true
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {rubygems_resolver: resolver})
      report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/shunted.gemfile"
      end
      content = report.fetch(:final_content)

      # example-shunted-gem needs ruby >= 2.5. That's newer than the
      # gemspec's own required_ruby_version (1.8.7) but not newer than the
      # project's actual CI test floor (configured here as 2.6), so it must
      # stay a normal gemspec dependency rather than get shunted out.
      expect(content).not_to include("example-shunted-gem")
    end
  end

  it "wires shunted.gemfile into the unlocked_deps appraisal so shunted dependencies still get tested" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    resolver = Class.new do
      # :reek:ControlParameter
      # :reek:UnusedParameters
      # :reek:UtilityFunction
      def versions(gem_name, requirements: nil)
        (gem_name == "example-shunted-gem") ? [{number: "1.9.2", ruby_version: ">= 3.3"}] : []
      end

      # :reek:UnusedParameters
      # :reek:UtilityFunction
      def min_ruby_version(gem_name, version)
        Gem::Version.new("3.3")
      end

      # :reek:UtilityFunction
      def parse_min_ruby(requirement)
        Kettle::Jem::RubyGemsResolver.new.parse_min_ruby(requirement)
      end
    end.new

    Dir.mktmpdir("kettle-jem-shunted-gemfile-unlocked-deps-wiring", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example"
            spec.required_ruby_version = ">= 3.2"
            spec.add_development_dependency "example-shunted-gem", "~> 1.9"
          end
        RUBY
        "gemfiles/modular/shunted.gemfile" => <<~RUBY,
          # frozen_string_literal: true
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - Appraisals
        YAML
        "Appraisals" => <<~RUBY,
          appraise "unlocked_deps" do
            eval_gemfile "modular/style.gemfile"
          end
        RUBY
        "template/Appraisals.example" => <<~RUBY
          appraise "unlocked_deps" do
            eval_gemfile "modular/shunted.gemfile"
            eval_gemfile "modular/style.gemfile"
          end
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {rubygems_resolver: resolver})

      shunted_report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "gemfiles/modular/shunted.gemfile"
      end
      expect_gem_dependency_declared(shunted_report.fetch(:final_content), "example-shunted-gem")

      appraisals_report = apply.fetch(:recipe_reports).find do |candidate|
        candidate.fetch(:relative_path) == "Appraisals"
      end
      appraisals_content = appraisals_report.fetch(:final_content)
      expect(appraisals_eval_gemfile_paths(appraisals_content, "unlocked_deps")).to contain_exactly(
        "modular/shunted.gemfile",
        "modular/style.gemfile"
      )
    end
  end
end
