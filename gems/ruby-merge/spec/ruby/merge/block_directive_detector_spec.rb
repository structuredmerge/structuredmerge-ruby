# frozen_string_literal: true

RSpec.describe Ruby::Merge::BlockDirectiveDetector do
  def spans(source)
    described_class.new(source.lines).detect_spans
  end

  describe ".coverage_directive_line?" do
    it "accepts a bare nocov token" do
      expect(described_class.coverage_directive_line?("  # :nocov:")).to be(true)
    end

    it "accepts a nocov token followed by a reason, as SimpleCov does" do
      expect(described_class.coverage_directive_line?("# :nocov: only runs on JRuby")).to be(true)
    end

    it "accepts any spacing between the hash and the token" do
      expect(described_class.coverage_directive_line?("#:nocov:")).to be(true)
      expect(described_class.coverage_directive_line?("#   :nocov:")).to be(true)
    end

    it "rejects a token that runs into other text" do
      expect(described_class.coverage_directive_line?("# :nocov:ish")).to be(false)
    end

    it "rejects prose that mentions the token later in the line" do
      expect(described_class.coverage_directive_line?("# wrap it in :nocov: markers")).to be(false)
    end
  end

  describe ".directive_content?" do
    it "treats a nocov token with a reason as a directive" do
      expect(described_class.directive_content?(":nocov: only runs on JRuby")).to be(true)
    end
  end

  describe "#detect_spans" do
    it "pairs an opening marker that carries a reason with a bare closing marker" do
      source = <<~RUBY
        # :nocov: since coverage tracking only runs on one build
        setup!
        # :nocov:
      RUBY

      expect(spans(source).map { |span| [span.kind, span.start_line, span.end_line] }).to eq([[:nocov, 1, 3]])
    end

    it "keeps the reason in the opening marker" do
      source = "# :nocov: reason\nsetup!\n# :nocov:\n"

      expect(spans(source).first.open_marker).to eq("# :nocov: reason")
    end

    it "does not warn about an unclosed directive" do
      source = "# :nocov: reason\nsetup!\n# :nocov:\n"

      expect { spans(source) }.not_to output.to_stderr
    end
  end
end
