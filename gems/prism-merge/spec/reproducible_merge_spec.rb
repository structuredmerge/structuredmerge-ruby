# frozen_string_literal: true

require 'prism/merge'
require 'ast/merge/rspec/shared_examples'

RSpec.describe 'Prism reproducible merge' do
  let(:fixtures_path) { File.expand_path('fixtures/reproducible', __dir__) }
  let(:merger_class) { Prism::Merge::SmartMerger }
  let(:file_extension) { 'rb' }

  describe Prism::Merge::RecursiveMergePolicy do
    let(:merger) { instance_double(Prism::Merge::SmartMerger) }
    let(:policy) { described_class.new(merger: merger) }

    it 'treats nil block bodies as non-mergeable instead of failing' do
      result = Prism.parse("RSpec.describe Foo do\nend\n")
      body = result.value.statements.body.first.block.body

      expect(body).to be_nil
      expect(policy.body_has_mergeable_statements?(body)).to be(false)
    end
  end

  describe 'basic merge scenarios (destination wins by default)' do
    context 'when a method is removed in destination' do
      it_behaves_like 'a reproducible merge', '01_method_removed'
    end

    context 'when a method is added in destination' do
      it_behaves_like 'a reproducible merge', '02_method_added'
    end

    context 'when an implementation is changed in destination' do
      it_behaves_like 'a reproducible merge', '03_implementation_changed'
    end
  end

  describe 'gemspec merge with trailing comment block (regression)' do
    context 'when template has trailing comments after last matched node that also appear as leading comments of a dest-only node' do
      it_behaves_like 'a reproducible merge', '05_gemspec_orphan_duplication', {
        preference: :template,
        add_template_only_nodes: true
      }
    end
  end

  describe 'comment block shared as trailing of one matched node and leading of the next (regression)' do
    # kettle-dev's spec_helper.rb grew one copy of its "Dog food autoload"
    # comment block on every kettle-jem templating run: the first copy sits
    # directly beneath a matched node (external trailing comment) while both
    # copies attach to the next matched node as leading comments. The trailing
    # emission was never tracked, so the leading emission re-emitted the first
    # copy.
    it 'does not duplicate the destination-only comment block' do
      template = <<~RUBY
        # frozen_string_literal: true

        # this library
        require "kettle-dev"

        RSpec.configure do |config|
          config.disable_monkey_patching!
        end
      RUBY

      dog_food = <<~RUBY.chomp
        # Dog food autoload setup and ensure GitAdapter constant is available for global stubbing
        # Dog food autoload setup and ensure ExitAdapter constant is available for potential stubbing
        # Dog food autoload setup and ensure InputAdapter constant is available for stubbing
      RUBY

      destination = <<~RUBY
        # frozen_string_literal: true

        # this library
        require "kettle-dev"
        #{dog_food}

        #{dog_food}

        RSpec.configure do |config|
          config.disable_monkey_patching!
        end
      RUBY

      merged = Prism::Merge::SmartMerger.new(
        template,
        destination,
        freeze_token: 'kettle-jem'
      ).merge

      copies = merged.scan('Dog food autoload setup and ensure GitAdapter').length
      expect(copies).to eq(1), "Expected 1 copy of the comment block, got #{copies}:\n#{merged}"
      expect(merged).to include('config.disable_monkey_patching!')
    end
  end

  describe 'gemspec merge with freeze blocks (regression)' do
    let(:fixture_dir) { File.join(fixtures_path, '04_gemspec_duplication') }
    let(:template_fixture) { File.read(File.join(fixture_dir, 'template.rb')) }
    let(:dest_fixture) { File.read(File.join(fixture_dir, 'destination.rb')) }

    it 'does not duplicate freeze blocks when template and dest have identical freeze block' do
      merger = Prism::Merge::SmartMerger.new(
        template_fixture,
        dest_fixture,
        preference: :template,
        add_template_only_nodes: true,
        freeze_token: 'kettle-dev'
      )
      merged = merger.merge

      freeze_count = merged.scan(/#\s*kettle-dev:freeze/i).length
      expect(freeze_count).to eq(2), "Expected 2 freeze blocks, got #{freeze_count}"
      expect(merged).to include('NOTE: This gem has "runtime" dependencies')
    end
  end

  describe 'Ruby merge with template leading comments on matched destination nodes' do
    context 'when destination kept the matched call and template added an adjacent comment' do
      it_behaves_like 'a reproducible merge', '06_matched_destination_template_leading_comment', {
        preference: :template,
        add_template_only_nodes: true
      }
    end

    it 'does not duplicate an identical leading comment already present on both sides' do
      source = <<~RUBY
        require 'kettle/test/rspec'
        # helper comment

        RSpec.configure do |config|
          config.expect_with :rspec do |c|
            c.syntax = :expect
          end
        end
      RUBY

      merged = Prism::Merge.merge_ruby(
        source,
        source,
        'ruby',
        preference: :template,
        add_template_only_nodes: true
      )[:output]

      expect(merged.scan('# helper comment').size).to eq(1)
      expect(
        Prism::Merge.merge_ruby(
          source,
          merged,
          'ruby',
          preference: :template,
          add_template_only_nodes: true
        )[:output]
      ).to eq(merged)
    end
  end

  it 'emits destination comments attached to adjacent nodes only once on repeated merges' do
    template = <<~RUBY
      begin
        require "stone_checksums"
      rescue LoadError
        puts :missing
      end
    RUBY
    destination = template + <<~RUBY
      # This file is auto-generated by alef — DO NOT EDIT.
      # alef:hash:123
      # To regenerate: alef generate
      # To verify freshness: alef verify

      require "bundler"
    RUBY
    options = { preference: :destination, add_template_only_nodes: true,
                signature_generator: Prism::Merge.ruby_dsl_signature_generator }
    once = Prism::Merge.merge_ruby(template, destination, 'ruby', **options).fetch(:output)
    twice = Prism::Merge.merge_ruby(template, once, 'ruby', **options).fetch(:output)

    expect(once).to eq(destination)
    expect(twice).to eq(once)
  end

  describe 'Ruby merge with comment-only destination (regression)' do
    # A scaffold reduced to just its magic comment merges into a full template.
    # The destination pragma arrives as an unmatched statement node because the
    # template's equivalent is a leading comment of its first statement, so no
    # signature match is possible. Without the fix it was appended after the last
    # template statement, producing Lint/MisplacedMagicComment and silently
    # disabling frozen string literals for the file.
    context 'when destination is only a magic comment the template also declares' do
      it_behaves_like 'a reproducible merge', '07_comment_only_destination_magic_comment', {
        preference: :destination,
        add_template_only_nodes: true,
        merge_template_requires: true
      }
    end

    it 'preserves the destination pragma when the template declares none' do
      template = <<~RUBY
        require "bundler/gem_tasks"

        task :default do
          puts "Default task complete."
        end
      RUBY
      merged = Prism::Merge.merge_ruby(
        template,
        "# frozen_string_literal: true\n",
        'ruby',
        preference: :destination,
        add_template_only_nodes: true,
        merge_template_requires: true
      )[:output]

      # Suppression must not drop a pragma the template never declared; doing so
      # would silently change semantics, which is worse than a duplicate.
      expect(merged.scan(/^#\s*frozen_string_literal/).size).to eq(1)
    end
  end
end
