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

      @path_length = Calculators::PathLength.new(path_commands)

      raise SkipElementQuietly if @path_length.total_length <= 0

      @start_offset = parse_start_offset

      super
    end

    def render_component(prawn, renderer, cursor, accumulated_baseline_shift = 0)
      render_base_calls(prawn, renderer) do
        size = computed_properties.numeric_font_size

        with_svg_fonts(prawn) do
          total_baseline_shift = accumulated_baseline_shift + baseline_shift_offset(prawn, size)

          anchor_chunks(measure_chunks(prawn, children, size))
          position = Elements::Text::Cursor.new(@start_offset, 0)
          render_children_along_path(prawn, renderer, children, size, total_baseline_shift, position)
        end

        end_x, end_y = @path_length.point_at(@path_length.total_length)
        cursor.x = end_x
        cursor.y = document.sizing.output_height - end_y
      end
    end

    def transformable?
      false
    end

    private

    # Each chunk along the path, with the component of its text and its advance.
    def measure_chunks(prawn, children, size)
      children.flat_map do |child|
        if child.is_a?(Elements::TextNode)
          child.chunks.map do |chunk|
            clusters = chunk_clusters(chunk)
            chunk.widths = clusters.map { |cluster, cluster_runs| child.width_of_text(prawn, cluster, cluster_runs, { size: size, kerning: false }) }
            chunk.advances = chunk_advances(prawn, child, chunk, clusters, size)
            [child.component, chunk, chunk.advances.sum]
          end
        else
          child_size = child.computed_properties.numeric_font_size
          child.with_svg_fonts(prawn) { measure_chunks(prawn, child.children, child_size) }
        end
      end
    end

    # The path's start and each absolute x along it start a new text chunk, anchored by the element containing its
    # first character.
    def anchor_chunks(measured)
      measured.slice_before { |_, chunk| chunk.x }.each do |group|
        component, first = group.first
        width = group.sum { |_, chunk, advance| advance + (chunk.dx || 0) } - (first.dx || 0)
        first.anchor_shift = component.text_anchor_shift { width }
      end
    end

    # The position's x is the distance along the path, and its y the distance above it.
    def render_children_along_path(prawn, renderer, children, size, baseline_shift, position)
      children.each do |child|
        case child
        when Elements::TextNode
          y_offset = (child.component.dominant_baseline_offset(prawn, size || prawn.font_size) || 0) + baseline_shift
          render_text_node_along_path(prawn, child, size, y_offset, position)
        when Elements::TextComponent
          prawn.save_graphics_state
          child.render_base_calls(prawn, renderer) do
            child_size = child.computed_properties.numeric_font_size
            child.with_svg_fonts(prawn) do
              child_shift = baseline_shift + child.baseline_shift_offset(prawn, child_size)
              render_children_along_path(prawn, renderer, child.children, child_size, child_shift, position)
            end
          end
          prawn.restore_graphics_state
        end
      end
    end

    def render_text_node_along_path(prawn, text_node, size, y_offset, position)
      component = text_node.component
      paint = text_node.decoration_paint
      under_edges, over_edges = text_node.decoration_lines(prawn, size).map do |top, thickness, over|
                                  [top + y_offset, top + y_offset - thickness, over]
                                end.partition { |*, over| !over }
      linked = !inside_clip_path && component.state.anchor_href

      text_node.chunks.each do |chunk|
        position.x = @start_offset + chunk.x if chunk.x
        position.x += chunk.anchor_shift if chunk.anchor_shift
        position.x += chunk.dx if chunk.dx
        position.y -= chunk.dy if chunk.dy

        clusters = chunk_clusters(chunk)
        advances = chunk.advances
        scaling = chunk.fixed_width && !chunk.length_spacing ? chunk.fixed_width / chunk.base_width : 1

        clusters.each_with_index do |(cluster, cluster_runs), i|
          char_width = chunk.widths[i] * scaling
          midpoint = position.x + (char_width / 2.0)
          position.x += advances[i]
          point = @path_length.point_at(midpoint)
          next unless point

          mid_x, mid_y_svg, angle = point
          angle_rad = angle * Math::PI / 180.0
          sin = Math.sin(angle_rad)
          cos = Math.cos(angle_rad)
          half_width = char_width / 2.0

          # Offset back from midpoint to left edge along the tangent
          px = mid_x - (half_width * cos)
          py = document.sizing.output_height - (mid_y_svg - (half_width * sin))
          along = ->(x, y) { [px + (x * cos) + ((y + position.y) * sin), py - (x * sin) + ((y + position.y) * cos)] }

          paint_decorations(prawn, paint, under_edges, along, advances[i])

          if linked
            prawn.rotate(-angle, origin: [px, py]) do
              text_node.render_link_annotation(prawn, size, Elements::Text::Cursor.new(px, py), y_offset + position.y, char_width)
            end
          end

          draw_opts = { size: size, at: along.call(0, y_offset), rotate: (chunk.rotate || 0) - angle }

          prawn.horizontal_text_scaling(scaling * 100) do
            prawn.text_rendering_mode(component.text_rendering_mode) do
              text_node.render_text_directly(prawn, cluster, cluster_runs, draw_opts)
            end
          end

          paint_decorations(prawn, paint, over_edges, along, advances[i])
        end
      end
    end

    def paint_decorations(prawn, paint, edges, along, advance)
      edges.product(paint).each do |(top, bottom), operation|
        prawn.public_send "#{operation}_polygon", along.call(0, top), along.call(advance, top), along.call(advance, bottom), along.call(0, bottom)
      end
    end

    # Each cluster's advance, spaced out or scaled to fit a textLength.  The last chunk under a textLength has no
    # spacing after its last character.
    def chunk_advances(prawn, text_node, chunk, clusters, size)
      advances = kerned_advances(prawn, text_node, clusters, chunk.widths, size)
      return advances unless chunk.fixed_width
      return advances.map { |advance| advance * chunk.fixed_width / chunk.base_width } unless chunk.length_spacing

      advances.map! { |advance| advance + chunk.length_spacing }
      advances[-1] += chunk.fixed_width - chunk.base_width - (chunk.length_spacing * advances.length)
      advances
    end

    # Compute the advance width for each grapheme cluster: its own width, adjusted by any
    # pair kerning with the following cluster, plus letter and word spacing.
    def kerned_advances(prawn, text_node, clusters, widths, size)
      kerning = text_node.component.kerning_enabled?
      letter_spacing = text_node.combined_kerning_and_letter_spacing || 0
      word_spacing = text_node.component.word_spacing_pixels || 0

      font_of = ->(cluster_runs) { cluster_runs && (cluster_runs.length == 1 ? cluster_runs[0][0] : :mixed) }

      clusters.each_with_index.map do |(cluster, cluster_runs), i|
        next_cluster, next_runs = clusters[i + 1]
        font = font_of.call(cluster_runs)

        advance =
          if kerning && next_cluster && font != :mixed && font == font_of.call(next_runs)
            pair = "#{cluster}#{next_cluster}"
            text_node.width_of_text(prawn, pair, runs(font, pair), { size: size, kerning: true }) - widths[i + 1]
          else
            widths[i]
          end

        advance + letter_spacing + (cluster == ' ' ? word_spacing : 0)
      end
    end

    # Each grapheme cluster with its font runs, or nil runs if it's all in the primary font.
    def chunk_clusters(chunk)
      return chunk.text.grapheme_clusters.map { |cluster| [cluster, nil] } unless chunk.font_runs

      chars = chunk.font_runs.flat_map { |font, text| text.chars.map { |char| [font, char] } }

      chunk.text.grapheme_clusters.map do |cluster|
        cluster_runs = chars.shift(cluster.length).chunk_while { |a, b| a[0] == b[0] }.map { |run| [run[0][0], run.map(&:last).join] }
        [cluster, (cluster_runs if cluster_runs.any?(&:first))]
      end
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

    def path_commands
      transform = @path_element.attributes['transform']
      return @path_element.commands unless transform

      matrix = parse_transform_attribute(transform, space: :svg)
      @path_element.commands.map do |command|
        command.class.new(*command.to_a.map { |point| (matrix * Vector[*point, 1.0]).to_a.first(2) })
      end
    end

    def parse_start_offset
      value = attributes['startOffset']&.strip
      return 0.0 unless value

      if (percentage = Percentage.parse(value))
        @path_length.total_length * percentage.to_factor
      else
        x_pixels(value) * path_length_scale
      end
    end

    # Distances along a path with a pathLength are in proportion to it.
    def path_length_scale
      path_length = Number.parse(@path_element.attributes['pathLength'].to_s)
      path_length&.positive? ? @path_length.total_length / path_length : 1
    end
  end
end
