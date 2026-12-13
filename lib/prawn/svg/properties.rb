module Prawn::SVG
  class Properties
    Config = Struct.new(:default, :inheritable?, :valid_values, :attr, :ivar, :id)

    EM = 16
    STRETCH_ORDER = %w[
      ultra-condensed extra-condensed condensed semi-condensed normal
      semi-expanded expanded extra-expanded ultra-expanded
    ].freeze

    FONT_SIZES = {
      'xx-small' => EM / 4,
      'x-small'  => EM / 4 * 2,
      'small'    => EM / 4 * 3,
      'medium'   => EM / 4 * 4,
      'large'    => EM / 4 * 5,
      'x-large'  => EM / 4 * 6,
      'xx-large' => EM / 4 * 7
    }.freeze

    PROPERTIES = {
      'alignment-baseline' => Config.new('auto', false,
        %w[auto baseline before-edge text-before-edge middle central after-edge text-after-edge ideographic alphabetic hanging mathematical]),
      'baseline-shift'     => Config.new('baseline', false, ['baseline', 'sub', 'super', :length, :percentage]),
      'clip-path'          => Config.new('none', false, ['none', :funciri]),
      'clip-rule'          => Config.new('nonzero', true, %w[nonzero evenodd]),
      'color'              => Config.new(Color.black, true, [:color]),
      # Any display value other than none renders an SVG element the same way
      'display'            => Config.new('inline', false, %w[
                                           inline none block inline-block list-item run-in compact marker flow-root flex inline-flex grid inline-grid
                                           table inline-table table-row-group table-header-group table-footer-group table-row table-column-group
                                           table-column table-cell table-caption
                                         ]),
      'dominant-baseline'  => Config.new('auto', true, %w[auto middle central hanging alphabetic mathematical ideographic text-before-edge text-after-edge]),
      'fill'               => Config.new(Paint.black, true, [:paint]),
      'fill-opacity'       => Config.new(1.0, true, [:number]),
      'fill-rule'          => Config.new('nonzero', true, %w[nonzero evenodd]),
      'font-family'        => Config.new('sans-serif', true, [:any]),
      # Only the computed (numeric) value of font-size is inherited, not the value itself
      'font-size'          => Config.new(nil, false,
        [:positive_length, :positive_percentage, 'xx-small', 'x-small', 'small', 'medium', 'large', 'x-large', 'xx-large', 'larger', 'smaller']),
      'font-stretch'       => Config.new('normal', true, STRETCH_ORDER + %w[wider narrower]),
      'font-style'         => Config.new('normal', true, %w[normal italic oblique]),
      'font-variant'       => Config.new('normal', true, %w[normal small-caps]),
      'font-weight'        => Config.new('normal', true, %w[normal bold bolder lighter 100 200 300 400 500 600 700 800 900]),
      # font-kerning is a CSS Fonts 3 property that browsers support in place of the SVG 1.1 kerning
      # property. It isn't a presentation attribute in any SVG spec, but is accepted as one here.
      'font-kerning'       => Config.new('auto', true, %w[auto normal none]),
      'kerning'            => Config.new('auto', true, [:length, 'auto']),
      'letter-spacing'     => Config.new('normal', true, [:length, :percentage, 'normal']),
      'word-spacing'       => Config.new('normal', true, [:length, :percentage, 'normal']),
      'marker-end'         => Config.new('none', true, [:funciri, 'none']),
      'marker-mid'         => Config.new('none', true, [:funciri, 'none']),
      'marker-start'       => Config.new('none', true, [:funciri, 'none']),
      'mask'               => Config.new('none', false, [:funciri, 'none']),
      'opacity'            => Config.new(1.0, false, [:number]),
      'overflow'           => Config.new('visible', false, %w[visible hidden scroll auto]),
      'stop-color'         => Config.new(Color.black, false, [:color_with_icc, 'currentcolor']),
      'stop-opacity'       => Config.new(1.0, false, [:number]),
      'stroke'             => Config.new(Paint.none, true, [:paint]),
      'stroke-dasharray'   => Config.new('none', true, [:dasharray, 'none']),
      'stroke-dashoffset'  => Config.new(0, true, [:length, :percentage]),
      'stroke-linecap'     => Config.new('butt', true, %w[butt round square]),
      'stroke-linejoin'    => Config.new('miter', true, %w[miter round bevel]),
      'stroke-miterlimit'  => Config.new(4.0, true, [:positive_number]),
      'stroke-opacity'     => Config.new(1.0, true, [:number]),
      'stroke-width'       => Config.new(1.0, true, [:positive_length, :positive_percentage]),
      'text-anchor'        => Config.new('start', true, %w[start middle end]),
      'text-decoration'    => Config.new('none', true, [:text_decoration]),
      'visibility'         => Config.new('visible', true, %w[visible hidden collapse]),
      'writing-mode'       => Config.new('horizontal-tb', true, %w[horizontal-tb vertical-rl vertical-lr lr-tb lr rl-tb rl tb-rl tb])
    }.freeze

    PROPERTIES.each do |name, value|
      value.attr = name.gsub('-', '_')
      value.id = value.attr.to_sym
      value.ivar = "@#{value.attr}"
    end

    SHORTHANDS = %w[font marker].freeze

    # Properties that are valid but have no effect on a static rendering
    NO_EFFECT = %w[
      cursor pointer-events user-select shape-rendering text-rendering color-rendering
      color-interpolation-filters color-profile enable-background line-height position
      solid-color solid-opacity block-progression shape-padding flood-color flood-opacity lighting-color box-sizing
      will-change touch-action caret-color text-align text-indent text-decoration-color text-overflow
      max-width max-height min-width min-height color-scheme isolation z-index
    ].freeze

    # Valid properties that prawn-svg doesn't support, mapped to any values that leave a static rendering unchanged
    UNSUPPORTED = {
      'animation'                    => %w[none],
      'animation-name'               => %w[none],
      'background'                   => %w[none transparent],
      'background-color'             => %w[transparent],
      'clip'                         => %w[auto],
      'color-interpolation'          => %w[auto srgb],
      'direction'                    => %w[ltr],
      'filter'                       => %w[none],
      'font-feature-settings'        => %w[normal],
      'font-optical-sizing'          => %w[auto],
      'font-synthesis'               => [],
      'font-size-adjust'             => %w[none],
      'font-variant-alternates'      => %w[normal],
      'font-variant-caps'            => %w[normal],
      'font-variant-east-asian'      => %w[normal],
      'font-variant-ligatures'       => %w[normal],
      'font-variant-numeric'         => %w[normal],
      'font-variant-position'        => %w[normal],
      'font-variation-settings'      => %w[normal],
      'glyph-orientation-horizontal' => %w[0 0deg],
      'glyph-orientation-vertical'   => %w[auto],
      'height'                       => %w[auto],
      'image-rendering'              => %w[auto optimizequality],
      'inline-size'                  => %w[auto 0 0px],
      'mask-type'                    => %w[luminance],
      'mix-blend-mode'               => %w[normal],
      'paint-order'                  => ['normal', 'fill', 'fill stroke', 'fill stroke markers'],
      'shape-inside'                 => %w[none],
      'outline'                      => %w[none 0],
      'overflow-x'                   => %w[hidden],
      'overflow-y'                   => %w[hidden],
      'shape-margin'                 => %w[0 0px],
      'text-decoration-line'         => %w[none],
      'text-decoration-style'        => %w[solid],
      'text-orientation'             => %w[mixed],
      'text-shadow'                  => %w[none],
      'text-transform'               => %w[none],
      'transform'                    => %w[none],
      'transform-box'                => [],
      'transform-origin'             => [],
      'unicode-bidi'                 => %w[normal],
      'vector-effect'                => %w[none],
      'vertical-align'               => %w[baseline],
      'white-space'                  => %w[normal nowrap],
      'width'                        => %w[auto],
      'x'                            => [],
      'y'                            => [],
      'r'                            => [],
      'rx'                           => %w[auto],
      'ry'                           => %w[auto],
      'cx'                           => [],
      'cy'                           => [],
      'd'                            => []
    }.freeze

    # Presentation attributes for properties that aren't in PROPERTIES
    OTHER_PRESENTATION_ATTRIBUTES = %w[
      clip color-interpolation color-interpolation-filters color-profile color-rendering cursor direction
      enable-background filter flood-color flood-opacity font-size-adjust glyph-orientation-horizontal
      glyph-orientation-vertical image-rendering lighting-color mask-type paint-order pointer-events shape-rendering
      text-overflow text-rendering transform-origin unicode-bidi vector-effect white-space
    ].freeze

    # '-' covers vendor-prefixed and custom properties
    NO_EFFECT_PREFIXES = %w[- margin padding transition].freeze

    PROPERTY_CONFIGS = PROPERTIES.values
    NAMES = PROPERTIES.keys
    ATTR_NAMES = PROPERTIES.keys.map { |name| name.gsub('-', '_') }

    attr_accessor(*ATTR_NAMES)

    def initialize
      @numeric_font_size = EM
      @important_ids = []
    end

    def load_default_stylesheet
      PROPERTY_CONFIGS.each do |config|
        instance_variable_set(config.ivar, config.default)
      end

      self
    end

    # Presentation attribute names are case-sensitive, unlike CSS property names
    def self.presentation_attribute?(name)
      PROPERTIES.key?(name) || SHORTHANDS.include?(name) || OTHER_PRESENTATION_ATTRIBUTES.include?(name)
    end

    # The issue category for a property that Properties doesn't know: nil if it has no effect,
    # :unsupported if it's valid but unsupported, otherwise :unknown.
    def self.issue_category(name, value)
      return if name.start_with?(*NO_EFFECT_PREFIXES) || NO_EFFECT.include?(name)
      return :unknown unless (no_effect_values = UNSUPPORTED[name])

      value = value.strip.downcase.squeeze(' ')
      :unsupported unless value == 'inherit' || no_effect_values.include?(value)
    end

    # Returns true if the value was accepted, false if it was rejected, or nil if the property is not known.
    def set(name, value, important: false)
      name = name.to_s.downcase
      if (config = PROPERTIES[name])
        return false unless (value = parse_value(config, value.strip))

        if important || !@important_ids.include?(config.id)
          @important_ids << config.id if important
          instance_variable_set(config.ivar, value)
        end
        true
      elsif name == 'font'
        apply_font_shorthand(value, important: important)
      elsif name == 'marker'
        apply_marker_shorthand(value, important: important)
      end
    end

    def numeric_font_size
      @numeric_font_size or raise 'numeric_font_size not set; this is only present in computed properties'
    end

    def to_h
      PROPERTIES.each.with_object({}) do |(name, config), result|
        result[name] = instance_variable_get(config.ivar)
      end
    end

    def load_hash(hash, important: false)
      hash.each { |name, value| set(name, value, important: important) if value }
    end

    def compute_properties(other)
      parent_font_stretch = @font_stretch_before_relative || font_stretch
      parent_font_weight = font_weight
      parent_text_decoration = text_decoration

      PROPERTY_CONFIGS.each do |config|
        value = other.send(config.attr)

        if value && value != 'inherit'
          instance_variable_set(config.ivar, value)

        elsif value.nil? && !config.inheritable?
          instance_variable_set(config.ivar, config.default)
        end
      end

      if ['wider', 'narrower'].include?(font_stretch)
        @font_stretch_before_relative ||= parent_font_stretch
      else
        @font_stretch_before_relative = nil
      end

      @font_stretch = resolve_font_stretch(parent_font_stretch)
      @font_weight = resolve_font_weight(parent_font_weight)
      @text_decoration = combine_text_decorations(parent_text_decoration)
      # Relative font sizes can compound beyond what's representable.
      @numeric_font_size = [calculate_numeric_font_size, Number::MAX].min

      # Spacing lengths compute to absolute lengths, so descendants inherit them without rescaling to their own font-size.
      @kerning = absolute_length(@kerning)
      @letter_spacing = absolute_length(@letter_spacing)
      @word_spacing = absolute_length(@word_spacing)
      nil
    end

    private

    BOLDER_MAP = {
      '100' => '400', '200' => '400', '300' => '400',
      '400' => '700', '500' => '700',
      '600' => '900', '700' => '900', '800' => '900', '900' => '900'
    }.freeze

    LIGHTER_MAP = {
      '100' => '100', '200' => '100', '300' => '100',
      '400' => '100', '500' => '100',
      '600' => '400', '700' => '400',
      '800' => '700', '900' => '700'
    }.freeze

    FONT_WEIGHT_TO_NUMERIC = {
      'normal' => '400', 'bold' => '700'
    }.freeze

    def resolve_font_weight(parent_weight)
      case font_weight
      when 'bolder'
        numeric = FONT_WEIGHT_TO_NUMERIC[parent_weight] || parent_weight || '400'
        BOLDER_MAP[numeric] || '900'
      when 'lighter'
        numeric = FONT_WEIGHT_TO_NUMERIC[parent_weight] || parent_weight || '400'
        LIGHTER_MAP[numeric] || '100'
      else
        font_weight
      end
    end

    # Decorations aren't inherited, but apply to all descendant text, so a descendant can only add to them.
    def combine_text_decorations(parent_decoration)
      lines = "#{parent_decoration} #{text_decoration}".split - ['none']
      lines.empty? ? 'none' : lines.uniq.sort.join(' ')
    end

    def resolve_font_stretch(parent_stretch)
      case font_stretch
      when 'wider'
        index = STRETCH_ORDER.index(parent_stretch || 'normal') || 4
        STRETCH_ORDER[[index + 1, STRETCH_ORDER.length - 1].min]
      when 'narrower'
        index = STRETCH_ORDER.index(parent_stretch || 'normal') || 4
        STRETCH_ORDER[[index - 1, 0].max]
      else
        font_stretch
      end
    end

    def absolute_length(value)
      value.is_a?(Length) ? Length.new(value.to_pixels(nil, @numeric_font_size), nil) : value
    end

    def calculate_numeric_font_size
      case font_size
      when Length
        font_size.to_pixels(nil, numeric_font_size)
      when Percentage
        font_size.to_factor * numeric_font_size
      when Numeric
        font_size
      when 'larger'
        numeric_font_size + 4
      when 'smaller'
        numeric_font_size - 4
      when nil, 'inherit'
        numeric_font_size
      when String
        FONT_SIZES[font_size] or raise "Unknown font size keyword: #{font_size}"
      else
        raise "Unknown font size property value: #{font_size.inspect}"
      end
    end

    def parse_value(config, value)
      keyword = value.downcase

      # color: currentColor refers to the inherited color
      return 'inherit' if keyword == 'inherit' || (keyword == 'currentcolor' && config.id == :color)

      config.valid_values.detect do |type|
        result = parse_value_with_type(type, value, keyword)
        break result if result
      end
    end

    def parse_value_with_type(type, value, keyword)
      case type
      when String
        keyword if type == keyword
      when :color
        values = Prawn::SVG::CSS::ValuesParser.parse(value)
        Prawn::SVG::Color.parse(values[0]) if values.length == 1
      when :color_with_icc
        case Prawn::SVG::CSS::ValuesParser.parse(value)
        in [other, ['icc-color', _args]]
          Prawn::SVG::Color.parse(other)
        in [other] # rubocop:disable Lint/DuplicateBranch
          Prawn::SVG::Color.parse(other)
        else
          nil
        end
      when :paint
        Paint.parse(value)
      when :funciri
        FuncIRI.parse(value)
      when :dasharray
        values = value.split(Prawn::SVG::Elements::COMMA_WSP_REGEXP).map do |value|
          Length.parse(value, positive_only: true) || Percentage.parse(value, positive_only: true) || break
        end
        values unless values&.empty?
      when :number
        Number.parse(value)
      when :length
        Length.parse(value)
      when :percentage
        Percentage.parse(value)
      when :positive_number
        value = Number.parse(value)
        value if value && value >= 1
      when :positive_length
        Length.parse(value, positive_only: true)
      when :positive_percentage
        Percentage.parse(value, positive_only: true)
      when :text_decoration
        # blink is valid but browsers don't render it
        parts = keyword.split - ['blink']
        valid = %w[none underline overline line-through]
        return nil unless parts.all? { |p| valid.include?(p) }
        return 'none' if parts.empty? || parts.include?('none')

        parts.uniq.sort.join(' ')
      when :any
        value
      else
        raise "Unknown valid value type: #{type}"
      end
    end

    FONT_KEYWORD_MAPPING = ['font-style', 'font-variant', 'font-weight'].each.with_object({}) do |property, result|
      PROPERTIES[property].valid_values.each do |value|
        result[value] = property
      end
    end

    def apply_font_shorthand(value, important:)
      case value.strip.downcase
      when 'inherit'
        load_hash({ 'font-style' => 'inherit', 'font-variant' => 'inherit', 'font-weight' => 'inherit',
          'font-stretch' => 'inherit', 'font-size' => 'inherit', 'font-family' => 'inherit' }, important: important)
        return true
      when 'caption', 'icon', 'menu', 'message-box', 'small-caption', 'status-bar'
        load_hash({ 'font-style' => 'normal', 'font-variant' => 'normal', 'font-weight' => 'normal',
          'font-stretch' => 'normal', 'font-size' => 'medium', 'font-family' => 'sans-serif' }, important: important)
        return true
      end

      properties = ['font-style', 'font-variant', 'font-weight', 'font-stretch'].each.with_object({}) do |property, result|
        result[property] = PROPERTIES[property].default
      end

      values = CSS::FontParser.parse(value)
      return false if values.length < 2

      properties['font-family'] = values.pop
      font_size = values.pop.sub(%r{/.*}, '')

      values.each do |keyword|
        keyword = keyword.downcase
        if (property = FONT_KEYWORD_MAPPING[keyword])
          properties[property] = keyword
        else
          break
        end
      end or return false

      set('font-size', font_size, important: important) or return false
      load_hash(properties, important: important)
      true
    end

    def apply_marker_shorthand(value, important: false)
      %w[marker-start marker-mid marker-end].all? do |property|
        set(property, value, important: important)
      end
    end
  end
end
