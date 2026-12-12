# frozen_string_literal: true

RSpec.describe Kettle::Jem do
  describe "packaged gemspec template" do
    let(:template) do
      File.read(File.expand_path("../../lib/kettle/jem/templates/gem.gemspec.example", __dir__))
    end

    # kettle-jem writes the consolidated signature to sig/<entrypoint_require>.rbs.
    # The package list must name the same file, or gems whose name differs from
    # their entrypoint (ruby-openid -> openid) silently drop it from the package.
    it "packages the RBS signature at the entrypoint require path" do
      expect(template).to include("sig/{KJ|ENTRYPOINT_REQUIRE}.rbs")
      expect(template).not_to include("sig/{KJ|GEM_NAME_PATH}.rbs")
    end
  end
end
