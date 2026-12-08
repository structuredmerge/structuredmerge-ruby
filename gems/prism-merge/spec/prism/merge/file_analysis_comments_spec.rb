# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe Prism::Merge::FileAnalysis do
  it "indexes leading, inline trailing, and EOF trailing comments without leaking inner comments" do
    source = <<~RUBY
      # frozen_string_literal: true

      # leading on first
      FIRST = 1 # inline first

      # leading on empty class
      class Empty
        # inside empty class
      end # inline end

      # leading on last
      LAST = 2
      # trailing at EOF
    RUBY

    analysis = described_class.new(source)
    first_stmt, empty_class, last_stmt = analysis.statements

    expect(analysis.leading_comments_for(first_stmt).map(&:slice)).to eq([
      "# frozen_string_literal: true",
      "# leading on first"
    ])
    expect(analysis.trailing_comments_for(first_stmt).map(&:slice)).to eq(["# inline first"])

    expect(analysis.leading_comments_for(empty_class).map(&:slice)).to eq(["# leading on empty class"])
    expect(analysis.trailing_comments_for(empty_class).map(&:slice)).to eq(["# inline end"])

    expect(analysis.leading_comments_for(last_stmt).map(&:slice)).to eq(["# leading on last"])
    expect(analysis.trailing_comments_for(last_stmt).map(&:slice)).to eq(["# trailing at EOF"])
  end

  it "isolates comment ownership by node identity across analyses" do
    first_analysis = described_class.new("# first\nx = 1\n")
    second_analysis = described_class.new("# second\nx = 2\n")

    first_node = first_analysis.statements.first
    second_node = second_analysis.statements.first

    expect(first_analysis.owns_node?(first_node)).to be(true)
    expect(first_analysis.owns_node?(second_node)).to be(false)
    expect(first_analysis.leading_comments_for(second_node)).to be_empty
    expect(second_analysis.leading_comments_for(first_node)).to be_empty
  end

  it "preserves pre-directive comments on NocovNode and excludes balanced FreezeNode markers" do
    source = <<~RUBY
      # before nocov
      # :nocov:
      def hidden
        1
      end
      # :nocov:

      # prism-merge:freeze
      CUSTOM = 1
      # prism-merge:unfreeze

      # prism-merge:freeze
      FROZEN_CONST = 2
    RUBY

    analysis = described_class.new(source)
    nocov_node, freeze_node, frozen_const = analysis.statements

    expect(nocov_node).to be_a(Prism::Merge::NocovNode)
    expect(analysis.leading_comments_for(nocov_node).map(&:slice)).to eq(["# before nocov"])
    expect(analysis.trailing_comments_for(nocov_node)).to be_empty

    expect(freeze_node).to be_a(Prism::Merge::FreezeNode)
    expect(analysis.leading_comments_for(freeze_node)).to be_empty
    expect(analysis.trailing_comments_for(freeze_node)).to be_empty

    expect(frozen_const).to be_a(Ast::Merge::Freezable)
    unclaimed_leading = analysis.leading_comments_for(frozen_const).reject do |comment|
      analysis.claimed_lines.include?(comment.location.start_line)
    end
    expect(unclaimed_leading.map(&:slice)).to eq(["# prism-merge:freeze"])
  end

  it "detects unbalanced freeze markers via SmartMerger#frozen_node?" do
    template = "A = 1\n"
    dest = "# prism-merge:freeze\nA = 2\n"
    merger = Prism::Merge::SmartMerger.new(template, dest)

    dest_node = merger.dest_analysis.statements.first.unwrap
    template_node = merger.template_analysis.statements.first

    expect(merger.send(:frozen_node?, dest_node)).to be(true)
    expect(merger.send(:frozen_node?, template_node)).to be(false)
  end

  it "classifies # :nocov: as a coverage directive rather than an empty-key magic comment" do
    result = Prism::Merge.parse_ruby_normalized("# :nocov:\nclass Demo; end\n# :nocov:\n", "ruby")
    comment_nodes = result[:nodes].select { |node| node[:role] == "comment" }

    expect(comment_nodes.map { |node| node[:kind] }).to eq(%w[coverage_directive coverage_directive])
  end

  it "walks UnlessNode else_clause without calling removed Prism 1 consequent accessor" do
    template = <<~RUBY
      require "foo"
      gem "bar"
    RUBY
    dest = <<~RUBY
      require "foo"
      unless ENV["SKIP"]
        gem "bar"
      else
        gem "baz"
      end
    RUBY

    merged = Prism::Merge::SmartMerger.new(template, dest).merge
    expect(merged).to include('unless ENV["SKIP"]')
    expect(merged).to include('gem "bar"')
    expect(merged).to include('gem "baz"')
  end
end
