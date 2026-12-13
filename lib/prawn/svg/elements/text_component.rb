module Prawn::SVG
  class Elements::TextComponent < Elements::DirectRenderBase
    attr_reader :children, :parent_component
    attr_reader :x_values, :y_values
    attr_reader :font, :fallback_fonts
    attr_reader :inside_clip_path, :positions

    Positions = Struct.new(:x, :y, :dx, :dy, :rotation, :carried_offsets)

    def initialize(document, source, _calls, state, parent_component = nil)
      if parent_component.nil? && source.name != 'text'
        raise SkipElementError.new('attempted to <use> a component inside a text element, this is not supported', :unsupported)
      end

      super(document, source, [], state)
      @parent_component = parent_component
    end

    def parse
      @inside_clip_path = state.inside_clip_path

      @x_values = parse_wsp('x').map { |n| x(n) }
      @y_values = parse_wsp('y').map { |n| y(n) }
      @dx = parse_wsp('dx').map { |n| x_pixels(n) }
      @dy = parse_wsp('dy').map { |n| y_pixels(n) }
      @rotation = parse_wsp('rotate').map { |n| Prawn::SVG::Number.parse(n) || 0.0 }
      @text_length = normalize_length(positioning_attribute('textLength'))
      @length_adjust = attributes['lengthAdjust']

      @font, @fallback_fonts = select_fonts

      href = href_attribute if name == 'a'
      state.anchor_href = href unless href.nil? || href.strip.empty?
    end

    # Children are built after this element's standard attributes are applied, so they inherit its stroke width and opacity.
    def apply
      @children = svg_text_children.flat_map do |child|
        if child.node_type == :text
          build_text_node(child)
        else
          case child.name
          when 'tspan', 'tref', 'a'
            build_child(child)
          when 'textPath'
            build_text_path(child)
          when 'title', 'desc', 'metadata', *Elements::REPORTED_BY_PARENT_ELEMENTS
            []
          when 'altGlyph'
            add_issue(:unsupported, "Unsupported tag 'altGlyph' inside text tag; ignoring")
            []
          else
            add_issue(:unknown, "Unknown tag '#{child.name}' inside text tag; ignoring")
            []
          end
        end
      end
    end

    def text_rendering_mode
      return :fill if inside_clip_path

      fill = !computed_properties.fill.none? # rubocop:disable Style/InverseMethods

      if fill && stroked?
        :fill_stroke
      elsif fill
        :fill
      elsif stroked?
        :stroke
      else
        :invisible
      end
    end

    # Laying out consumes a copy of the position lists, so the text can be laid out again for each render.
    def lay_out(prawn)
      @positions = Positions.new(@x_values.dup, @y_values.dup, @dx.dup, @dy.dup, @rotation.dup)

      with_svg_fonts(prawn) do
        @children.each do |child|
          child.lay_out(prawn)
        end
      end

      if @text_length
        flexible_width, fixed_width = total_flexible_and_fixed_width

        fit_to_text_length(flexible_width, fixed_width) if flexible_width.positive?
      end
    end

    def render_component(prawn, renderer, cursor, accumulated_baseline_shift = 0)
      render_base_calls(prawn, renderer) do
        size = computed_properties.numeric_font_size

        with_svg_fonts(prawn) do
          total_baseline_shift = accumulated_baseline_shift + baseline_shift_offset(prawn, size)
          y_offset = (dominant_baseline_offset(prawn, size || prawn.font_size) || 0) + total_baseline_shift

          children.each do |child|
            case child
            when Elements::TextNode
              child.render(prawn, size, cursor, y_offset)
            when self.class
              prawn.save_graphics_state
              child.render_component(prawn, renderer, cursor, total_baseline_shift)
              prawn.restore_graphics_state
            else
              raise
            end
          end
        end
      end
    end

    def text_anchor_shift
      case computed_properties.text_anchor
      when 'middle' then -yield / 2.0
      when 'end' then -yield
      else 0
      end
    end

    # Resolves the effective kerning setting from the SVG 1.1 kerning property and the
    # CSS font-kerning property. kerning takes precedence when non-default; otherwise
    # font-kerning is used.
    def kerning_enabled?
      if computed_properties.kerning == 'auto'
        computed_properties.font_kerning != 'none'
      else
        false
      end
    end

    def kerning_pixels
      if computed_properties.kerning == 'auto'
        nil
      else
        x_pixels(computed_properties.kerning)
      end
    end

    def letter_spacing_pixels
      spacing_pixels(computed_properties.letter_spacing)
    end

    def word_spacing_pixels
      spacing_pixels(computed_properties.word_spacing)
    end

    protected

    # Percentages are relative to the font-size (CSS Text 4).
    def spacing_pixels(spacing)
      return if spacing == 'normal'

      font_size = computed_properties.numeric_font_size
      spacing.to_pixels(font_size, font_size)
    end

    def build_text_node(child)
      document.work_budget.record(child.value.length)

      if state.preserve_space
        text = child.value.tr("\n\t", ' ')
      else
        text = child.value.tr("\n", '').tr("\t", ' ')
        leading = text[0] == ' '
        trailing = text[-1] == ' '
        text = text.strip.gsub(/ {2,}/, ' ')
      end

      Elements::TextNode.new(self, text, leading, trailing)
    end

    def build_child(child)
      component = Elements::TextComponent.new(document, child, [], state.dup, self)
      component.process
      return [] unless component.children && component.computed_properties.display != 'none'

      component
    end

    def build_text_path(child)
      component = Elements::TextPath.new(document, child, [], state.dup, self)
      component.process
      return [] unless component.children && component.computed_properties.display != 'none'

      component
    end

    def svg_text_children
      text_children.select do |child|
        child.node_type == :text || (child.node_type == :element && svg_element?(child))
      end
    end

    def text_children
      if name == 'tref'
        reference = find_referenced_source
        reference ? REXML::XPath.match(reference, './/text()[not(ancestor::title or ancestor::desc or ancestor::metadata)]') : []
      else
        source.children
      end
    end

    def find_referenced_source
      href = href_attribute.to_s
      source = document.find_raw_element_by_id(href[1..]) if href.start_with?('#')
      add_issue(:invalid, "tref tag references '#{href}' which could not be resolved") unless source
      source
    end

    def select_fonts
      font_style = :italic if computed_properties.font_style == 'italic'
      font_weight = computed_properties.font_weight
      font_stretch = computed_properties.font_stretch
      fonts = []

      font_family_names.each do |name|
        font = document.font_registry.load(name, font_weight, font_style, font_stretch)
        next unless font
        next if fonts.any? { |existing| existing.name == font.name && existing.subfamily == font.subfamily }

        fonts << font
      end

      _, *fallback_font_names = fonts.map(&:name).uniq
      fallback_font_names.select! { |name| document.font_registry.usable_fallback?(name) }

      return [fonts.first, fallback_font_names] if fonts.any?

      add_issue(
        :resource,
        "Font family '#{computed_properties.font_family}' style '#{computed_properties.font_style}' is not a known font, and the fallback font could not be found."
      )
      []
    end

    def with_svg_fonts(prawn)
      prawn.save_font do
        if font
          prawn.font(font.name, style: font.subfamily)
          prawn.fallback_fonts(fallback_fonts)
        end

        yield
      end
    end

    def font_family_names
      names = CSS::FontFamilyParser.parse(computed_properties.font_family.to_s)
      names << document.fallback_font_name if document.fallback_font_name
      names.map(&:strip).reject(&:empty?)
    end

    def total_flexible_and_fixed_width
      flexible = fixed = 0
      @children.each do |child|
        child.total_flexible_and_fixed_width.tap do |a, b|
          flexible += a
          fixed += b
        end
      end
      [flexible, fixed]
    end

    # lengthAdjust="spacing" spreads the extra space evenly between the characters, so their advances total textLength.
    # lengthAdjust="spacingAndGlyphs" stretches the glyphs and, like Chromium, the dx gaps between them.
    # textLength spans the first character to the last, so the first character's dx moves the text without counting.
    # SVG 1.1 counts a tspan's own dx, but this follows SVG 2's layout algorithm, as browsers do, to match what people
    # see when they view the SVG in a browser.
    def fit_to_text_length(flexible_width, fixed_width)
      chunks = flexible_chunks
      first = all_chunks.first
      fixed_width -= first.offset

      if @length_adjust == 'spacingAndGlyphs'
        gapped = chunks.reject { |chunk| chunk.equal?(first) }
        stretchable_width = flexible_width + gapped.sum { |chunk| chunk.dx || 0 }
        return unless stretchable_width.positive?

        scale = [@text_length - fixed_width + gapped.sum(&:offset), 0].max / stretchable_width
        # A zero-width chunk can't be stretched, and leaving it unfixed avoids dividing by its width.
        chunks.each { |chunk| chunk.fixed_width = chunk.base_width * scale if chunk.base_width.positive? }
        gapped.each do |chunk|
          chunk.dx *= scale if chunk.dx
          chunk.offset *= scale
        end
      else
        target_width = [@text_length - fixed_width, 0].max
        gaps = chunks.sum { |chunk| chunk.text.grapheme_clusters.length } - 1
        spacing = gaps.positive? ? (target_width - flexible_width) / gaps : 0
        chunks.each do |chunk|
          chunk.length_spacing = spacing
          chunk.fixed_width = chunk.base_width + (spacing * chunk.text.grapheme_clusters.length)
        end
        chunks.last.fixed_width -= spacing
      end
    end

    def all_chunks
      @children.flat_map { |child| child.is_a?(Elements::TextNode) ? child.chunks : child.all_chunks }
    end

    def flexible_chunks
      all_chunks.reject(&:fixed_width)
    end

    # overridden from Base, we don't want to call fill/stroke as draw_text does this for us
    def apply_drawing_call; end

    # overridden from Base, transforms can't be applied to tspan or a elements
    def transformable?
      !%w[tspan a].include?(source.name)
    end

    # overridden from Base, we want the id to point to the Text element
    def add_to_elements_by_id?
      source.name != 'text'
    end

    def dominant_baseline_offset(prawn, size)
      baseline = effective_baseline
      return nil if baseline.nil?

      case baseline
      when 'middle'
        -FontMetrics.x_height_in_points(prawn, size) / 2.0
      when 'mathematical'
        -((prawn.font.ascender + prawn.font.descender) / prawn.font_size) * size / 2.0
      when 'central'
        -((prawn.font.ascender - prawn.font.descender) / prawn.font_size) * size / 2.0
      when 'hanging'
        -(prawn.font.ascender / prawn.font_size) * size
      when 'text-before-edge', 'before-edge'
        (-(prawn.font.ascender / prawn.font_size) * size) - half_leading(prawn, size)
      when 'text-after-edge', 'after-edge', 'ideographic'
        ((prawn.font.descender / prawn.font_size) * size) + half_leading(prawn, size)
      end
    end

    def effective_baseline
      ab = computed_properties.alignment_baseline
      if ab && ab != 'auto' && ab != 'baseline'
        ab
      else
        db = computed_properties.dominant_baseline
        db unless ['auto', 'alphabetic'].include?(db)
      end
    end

    def baseline_shift_offset(prawn, font_size)
      value = computed_properties.baseline_shift
      return 0 if value.nil? || value == 'baseline'

      case value
      when 'super'
        sub_super_offset(prawn, font_size)
      when 'sub'
        -sub_super_offset(prawn, font_size)
      when Percentage
        value.to_factor * font_size
      when Length
        value.to_pixels(nil, font_size)
      else
        0
      end
    end

    def half_leading(prawn, size)
      (size - ((prawn.font.ascender + prawn.font.descender) / prawn.font_size * size)) / 2.0
    end

    def sub_super_offset(prawn, font_size)
      ascender_ratio = prawn.font.ascender / prawn.font_size
      ascender_ratio * font_size / 1.2
    end

    def normalize_length(length)
      x_pixels(length) if length&.match(/\d/)
    end

    def parse_wsp(attribute)
      (positioning_attribute(attribute) || '').strip.split(COMMA_WSP_REGEXP)
    end

    def positioning_attribute(attribute)
      attributes[attribute] unless name == 'a'
    end
  end
end
