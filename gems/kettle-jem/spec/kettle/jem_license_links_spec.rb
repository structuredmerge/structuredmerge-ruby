# frozen_string_literal: true

RSpec.describe Kettle::Jem do
  describe ".license_link" do
    it "encodes spaces in license file names inside an absolute link" do
      link = described_class.license_link(
        "Apache Software License 2.0",
        license_source_url: "https://github.com/example/gem/blob/main"
      )

      expect(link).to eq(
        "[Apache Software License 2.0](https://github.com/example/gem/blob/main/Apache%20Software%20License%202.0.md)"
      )
    end

    it "encodes spaces in a relative link" do
      expect(described_class.license_link("Apache Software License 2.0")).to eq(
        "[Apache Software License 2.0](Apache%20Software%20License%202.0.md)"
      )
    end

    it "leaves SPDX identifiers without spaces unchanged" do
      expect(described_class.license_link("MIT", license_source_url: "https://github.com/example/gem/blob/main")).to eq(
        "[MIT](https://github.com/example/gem/blob/main/MIT.md)"
      )
    end
  end
end
