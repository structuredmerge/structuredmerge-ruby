# frozen_string_literal: true

module Prism
  module Merge
    # The `__END__` line and the data after it, which Prism leaves out of the tree.
    module DataSection
      module_function

      # @param source [String]
      # @return [Array(String, String), Array(String, nil)] The code, and the data
      #   section starting at `__END__`
      def split(source)
        return [source, nil] unless source.is_a?(String) && source.include?("__END__")

        location = Prism.parse(source).data_loc
        return [source, nil] unless location

        [source.byteslice(0, location.start_offset), source.byteslice(location.start_offset..)]
      end
    end
  end
end
