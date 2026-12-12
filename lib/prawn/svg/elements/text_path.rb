module Prawn::SVG
  class Elements::TextPath < Elements::TextComponent
    def parse
      href = href_attribute
      unless href&.start_with?('#')
        add_issue(:invalid, '<textPath> must reference a path element')
        raise SkipElementQuietly
      end

      @path_element = document.elements_by_id[href[1..]] || load_later_path(href[1..])
      unless @path_element.is_a?(Elements::Path)
        add_issue(:invalid, "<textPath> reference '#{href}' is not a path element")
        raise SkipElementQuietly
      end

      @path_length = Calculators::PathLength.new(@path_element.commands)

      raise SkipElementQuietly if @path_length.total_length <= 0

      @start_offset = parse_start_offset

      super
    end

    def render_component(prawn, renderer, cursor, accumulated_baseline_shift = 0)
      add_yield_call do
        size = computed_properties.numeric_font_size

        with_svg_fonts(prawn) do
          total_baseline_shift = accumulated_baseline_shift + baseline_shift_offset(prawn, size)
          y_offset = (dominant_baseline_offset(prawn, size || prawn.font_size) || 0) + total_baseline_shift

          anchor = anchor_component(children) || self
          current_distance = @start_offset + anchor.text_anchor_shift(advance_along_path(prawn, children, size))
          render_children_along_path(prawn, children, size, y_offset, current_distance)
        end

        end_x, end_y = @path_length.point_at(@path_length.total_length)
        cursor.x = end_x
        cursor.y = document.sizing.output_height - end_y
      end

      renderer.render_calls(prawn, base_calls)
    end

    def transformable?
      false
    end

    private

    def anchor_component(children)
      children.each do |child|
        found = child.is_a?(Elements::TextNode) ? (child.component if child.chunks.any?) : anchor_component(child.children)
        return found if found
      end
      nil
    end

    def advance_along_path(prawn, children, size)
      children.sum do |child|
        if child.is_a?(Elements::TextNode)
          child.chunks.sum { |chunk| kerned_advances(prawn, child, chunk.text, chunk_fonts(chunk), size).sum }
        else
          child_size = child.computed_properties.numeric_font_size
          child.with_svg_fonts(prawn) { advance_along_path(prawn, child.children, child_size) }
        end
      end
    end

    def render_children_along_path(prawn, children, size, y_offset, current_distance)
      children.each do |child|
        case child
        when Elements::TextNode
          current_distance = render_text_node_along_path(prawn, child, size, y_offset, current_distance)
        when Elements::TextComponent
          prawn.save_graphics_state
          child_size = child.computed_properties.numeric_font_size
          child.with_svg_fonts(prawn) do
            child_y_offset = child.dominant_baseline_offset(prawn, child_size || prawn.font_size)
            current_distance = render_children_along_path(prawn, child.children, child_size, child_y_offset, current_distance)
          end
          prawn.restore_graphics_state
        end
      end

      current_distance
    end

    def render_text_node_along_path(prawn, text_node, size, y_offset, current_distance)
      text_node.chunks.each do |chunk|
        fonts = chunk_fonts(chunk)
        advances = kerned_advances(prawn, text_node, chunk.text, fonts, size)

        chunk.text.each_char.with_index do |char, i|
          char_width = text_node.width_of_text(prawn, char, runs(fonts[i], char), { size: size, kerning: false })
          midpoint = current_distance + (char_width / 2.0)
          current_distance += advances[i]
          point = @path_length.point_at(midpoint)
          next unless point

          mid_x, mid_y_svg, angle = point
          angle_rad = angle * Math::PI / 180.0
          half_width = char_width / 2.0

          # Offset back from midpoint to left edge along the tangent
          px = mid_x - (half_width * Math.cos(angle_rad))
          py_svg = mid_y_svg - (half_width * Math.sin(angle_rad))
          py = document.sizing.output_height - py_svg

          draw_opts = { size: size, at: [px, py + (y_offset || 0)] }
          draw_opts[:rotate] = -angle

          prawn.text_rendering_mode(text_node.component.text_rendering_mode) do
            text_node.render_text_directly(prawn, char, runs(fonts[i], char), draw_opts)
          end
        end
      end

      current_distance
    end

    # Compute the advance width for each character: its own width, plus any
    # kerning adjustment with the following character, plus letter and word spacing.
    def kerned_advances(prawn, text_node, text, fonts, size)
      opts_no_kern = { size: size, kerning: false }
      opts_kern = { size: size, kerning: true }
      letter_spacing = text_node.combined_kerning_and_letter_spacing || 0
      word_spacing = text_node.component.word_spacing_pixels || 0

      text.each_char.with_index.map do |char, i|
        font = fonts[i]
        char_width = text_node.width_of_text(prawn, char, runs(font, char), opts_no_kern)
        next_char = text[i + 1]

        if next_char && fonts[i + 1] == font
          pair_width = text_node.width_of_text(prawn, "#{char}#{next_char}", runs(font, "#{char}#{next_char}"), opts_kern)
          next_width = text_node.width_of_text(prawn, next_char, runs(font, next_char), opts_no_kern)
          char_width += pair_width - char_width - next_width
        end

        char_width + letter_spacing + (char == ' ' ? word_spacing : 0)
      end
    end

    def chunk_fonts(chunk)
      (chunk.font_runs || [[nil, chunk.text]]).flat_map { |font, text| [font] * text.length }
    end

    # Text in the primary font is drawn without runs, which are slower.
    def runs(font, text)
      [[font, text]] if font
    end

    def load_later_path(id)
      source = document.find_raw_element_by_id(id)
      return unless source&.name == 'path'

      Elements::Path.new(document, source, [], State.new.tap { |state| state.viewport_sizing = document.sizing }).tap(&:process)
    end

    def parse_start_offset
      value = attributes['startOffset']&.strip
      return 0.0 unless value

      if (percentage = Percentage.parse(value))
        @path_length.total_length * percentage.to_factor
      else
        x_pixels(value)
      end
    end
  end
end
