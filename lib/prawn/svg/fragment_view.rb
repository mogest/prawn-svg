module Prawn
  module SVG
    # Resolves an SVG fragment identifier (`viewId` or `svgView(...)`) to the
    # `viewBox` / `preserveAspectRatio` attribute overrides it selects.
    #
    # Used both when an `<image>` href carries a fragment and when a top-level
    # view is selected through the `:view` option.
    module FragmentView
      SVG_VIEW_PARAM_REGEXP = /(\w+)\(([^)]*)\)/.freeze

      module_function

      # +root+ is a parsed REXML root element (may be nil for an `svgView(...)`
      # specification, which needs no lookup).  +fragment+ is the identifier with
      # or without a leading '#'.  Returns a Hash of attribute overrides, or nil
      # when nothing is selected.
      def resolve(root, fragment)
        return nil if fragment.nil?

        fragment = fragment.delete_prefix('#')
        return nil if fragment.empty?

        if fragment.start_with?('svgView(') && fragment.end_with?(')')
          parse_specification(fragment)
        else
          find_view_element(root, fragment)
        end
      end

      def parse_specification(fragment)
        spec = fragment[8..-2]
        attrs = {}

        spec.split(';').each do |part|
          next unless (match = part.strip.match(SVG_VIEW_PARAM_REGEXP))

          case match[1]
          when 'viewBox' then attrs['viewBox'] = match[2]
          when 'preserveAspectRatio' then attrs['preserveAspectRatio'] = match[2]
          end
        end

        attrs.empty? ? nil : attrs
      end

      def find_view_element(root, fragment)
        return unless root

        element = REXML::XPath.match(root, '//*[@id=$id]', nil, 'id' => fragment).first
        return unless element&.name == 'view'

        attrs = {}
        attrs['viewBox'] = element.attributes['viewBox'] if element.attributes['viewBox']
        attrs['preserveAspectRatio'] = element.attributes['preserveAspectRatio'] if element.attributes['preserveAspectRatio']
        attrs.empty? ? nil : attrs
      rescue RuntimeError
        nil
      end
    end
  end
end
