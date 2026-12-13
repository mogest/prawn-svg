module Prawn::SVG
  class Elements::TextNode
    Chunk = Struct.new(:text, :x, :y, :dx, :dy, :rotate, :base_width, :offset, :fixed_width, :font_runs, :anchor_shift, :length_spacing, :widths, :advances)

    attr_reader :component, :chunks
    attr_accessor :text

    def initialize(component, text, leading_space, trailing_space)
      @component = component
      @text = text
      @leading_space = leading_space
      @trailing_space = trailing_space
    end

    def leading_space?
      @leading_space
    end

    def trailing_space?
      @trailing_space
    end

    def total_flexible_and_fixed_width
      flexible = fixed = 0
      chunks.each do |chunk|
        if chunk.fixed_width.nil?
          flexible += chunk.base_width
          fixed += chunk.offset
        else
          fixed += chunk.offset + chunk.fixed_width
        end
      end
      [flexible, fixed]
    end

    def lay_out(prawn)
      # Prawn applies word spacing to U+0020 only, so draw no-break spaces as spaces.
      remaining_text = component.word_spacing_pixels ? @text.tr("\u00A0", ' ') : @text
      @chunks = []

      root = components.last

      while remaining_text != ''
        # A grapheme cluster is drawn as one glyph. As for a ligature in SVG 1.1, it takes its first character's
        # x, y and rotate, and the dx and dy of its other characters move the character after it, which may be in
        # another text node.
        cluster = remaining_text[/\X/]
        x, y, dx, dy, rotate = shift_position_values
        carried_dx, carried_dy = root.positions.carried_offsets
        dx = sum_offsets([dx, carried_dx])
        dy = sum_offsets([dy, carried_dy])
        carried_dx = carried_dy = nil
        (cluster.length - 1).times do
          _, _, other_dx, other_dy = shift_position_values
          carried_dx = sum_offsets([carried_dx, other_dx])
          carried_dy = sum_offsets([carried_dy, other_dy])
        end
        root.positions.carried_offsets = [carried_dx, carried_dy]

        remaining = carried_dx || carried_dy || rotate&.nonzero? || position_values_remaining?
        rotate = (-rotate if rotate&.nonzero?)

        # Precomposed characters draw better than combining marks and Hangul jamo, which prawn doesn't position.  Only
        # runs that can compose are normalised, as NFC also replaces singletons like CJK compatibility ideographs.
        text_to_draw = (remaining ? cluster : remaining_text).gsub(/.[\p{M}\u1161-\u11C2]+/) { |chars| chars.unicode_normalize(:nfc) }

        kerning = component.kerning_enabled?
        opts = { size: component.computed_properties.numeric_font_size, kerning: kerning }

        fallback_fonts = component.fallback_fonts || []
        if fallback_fonts.any? || !prawn.font.unicode?
          font_runs = split_into_font_runs(prawn, text_to_draw, fallback_fonts)
          text_to_draw = font_runs.map(&:last).join
          font_runs = nil if font_runs.none?(&:first)
        end

        spacing = combined_kerning_and_letter_spacing
        character_spacing = spacing ? spacing * text_to_draw.grapheme_clusters.length : 0
        word_spacing = (component.word_spacing_pixels || 0) * text_to_draw.count(' ')
        base_width = width_of_text(prawn, text_to_draw, font_runs, opts) + character_spacing + word_spacing

        offset = dx ? [0, dx].max : 0

        @chunks << Chunk.new(text_to_draw, x, y, dx, dy, rotate, base_width, offset, nil, font_runs)

        if remaining
          remaining_text = remaining_text[cluster.length..]
        else
          # The last rotation in a list applies to the characters after it, so shift out those just drawn.
          shift = remaining_text.length - cluster.length
          components.each do |comp|
            count = [shift, comp.positions.rotation.length - 1].min
            comp.positions.rotation.shift(count) if count.positive?
          end

          break
        end
      end
    end

    def render(prawn, size, cursor, y_offset)
      paint = decoration_paint
      under_text, over_text = decoration_lines(prawn, size).partition { |*, over| !over }

      chunks.each do |chunk|
        cursor.x = chunk.x if chunk.x
        cursor.x += chunk.anchor_shift if chunk.anchor_shift
        cursor.x += chunk.dx if chunk.dx
        cursor.y = chunk.y if chunk.y
        cursor.y -= chunk.dy if chunk.dy

        width = chunk.fixed_width || chunk.base_width

        render_decorations(prawn, paint, under_text, cursor, y_offset, width)
        render_link_annotation(prawn, size, cursor, y_offset, width) unless component.inside_clip_path

        kerning = component.kerning_enabled?
        opts = { size: size, at: [cursor.x, cursor.y + (y_offset || 0)], kerning: kerning }
        opts[:rotate] = chunk.rotate if chunk.rotate

        scaling = chunk.fixed_width && !chunk.length_spacing ? chunk.fixed_width * 100 / chunk.base_width : 100

        spacing = combined_kerning_and_letter_spacing
        spacing = (spacing || 0) + chunk.length_spacing if chunk.length_spacing

        prawn.horizontal_text_scaling(scaling) do
          prawn.character_spacing(spacing || prawn.character_spacing) do
            prawn.word_spacing(component.word_spacing_pixels || prawn.word_spacing) do
              prawn.text_rendering_mode(component.text_rendering_mode) do
                render_text_directly(prawn, chunk.text, chunk.font_runs, opts)
              end
            end
          end
        end

        render_decorations(prawn, paint, over_text, cursor, y_offset, width)

        cursor.x += chunk.fixed_width || chunk.base_width
      end
    end

    def width_of_text(prawn, text, font_runs, opts)
      if font_runs.nil?
        prawn.width_of(text, **opts)
      else
        font_runs.sum(0.0) do |font_name, run_text|
          if font_name
            width = nil
            prawn.font(font_name) { width = prawn.width_of(run_text, **opts) }
            width
          else
            prawn.width_of(run_text, **opts)
          end
        end
      end
    end

    def render_text_directly(prawn, text, font_runs, opts)
      return prawn.draw_text(text, **opts) if font_runs.nil? && text.grapheme_clusters.length == text.length

      segments = cluster_segments(font_runs || [[nil, text]])

      x, y = opts[:at]
      angle = (opts[:rotate] || 0) * Math::PI / 180
      scale = prawn.horizontal_text_scaling / 100.0
      at = ->(distance) { [x + (distance * scale * Math.cos(angle)), y + (distance * scale * Math.sin(angle))] }
      width = ->(s) { prawn.width_of(s, size: opts[:size], kerning: opts[:kerning]) }
      pen = base_centre = 0

      segments.each do |font_name, segment_text, ends_cluster|
        draw = lambda do
          mark_centre = nonspacing_mark_centre(prawn, segment_text, opts[:size])

          if mark_centre
            prawn.draw_text(segment_text, **opts.merge(at: at.call(base_centre - mark_centre)))
            pen += width.call(segment_text)
          else
            prawn.draw_text(segment_text, **opts.merge(at: at.call(pen)))
            # width_of omits word spacing, and the character spacing drawn after the segment's last character
            pen += width.call(segment_text) + (prawn.word_spacing * segment_text.count(' '))
            base_centre = pen - (width.call(segment_text[-1]) / 2.0)
          end
          pen += prawn.character_spacing if ends_cluster
        end
        font_name ? prawn.font(font_name, &draw) : draw.call
      end
    end

    # Splits font runs around each character inside a grapheme cluster, marking whether each segment ends one.
    # Prawn adds character spacing after every character, but it belongs once per cluster.
    def cluster_segments(runs)
      starts = runs.map(&:last).join.grapheme_clusters.flat_map { |cluster| [true] + ([false] * (cluster.length - 1)) }
      offset = 0

      runs.flat_map do |font_name, run_text|
        start = offset
        offset += run_text.length
        run_text.each_char.with_index(start).slice_when { |(_, i), _| !starts[i] || !starts[i + 1] }.map do |pairs|
          [font_name, pairs.map(&:first).join, starts[pairs.last.last + 1] != false]
        end
      end
    end

    # Prawn doesn't position combining marks, so like HarfBuzz's fallback, they're centred over their base character.
    # Returns the horizontal centre of a nonspacing mark's glyph, or nil if it isn't one or its outline is unknown.
    def nonspacing_mark_centre(prawn, text, size)
      return unless text.match?(/\A\p{Mn}\z/) && prawn.font.respond_to?(:ttf) && prawn.font.ttf.glyph_outlines.exists?

      ttf = prawn.font.ttf
      glyph_id = ttf.cmap.unicode.first[text.ord]
      outline = ttf.glyph_outlines.for(glyph_id) unless glyph_id.zero?
      outline && ((outline.x_min + outline.x_max) / 2.0 * size / ttf.header.units_per_em)
    end

    def split_into_font_runs(prawn, text, fallback_fonts)
      primary_font = prawn.font
      runs = []
      current_font = nil
      current_text = +''

      prawn.save_font do
        text.each_char do |char|
          font_for_char = font_for_glyph(prawn, char, primary_font, fallback_fonts)
          if font_for_char == :none
            font_for_char = nil
            char = undrawable_character(primary_font) unless primary_font.unicode?
          end

          if font_for_char != current_font && !current_text.empty?
            runs << [current_font, current_text]
            current_text = +''
          end
          current_font = font_for_char
          current_text << char
        end
      end

      runs << [current_font, current_text] unless current_text.empty?
      runs
    end

    # Prawn's built-in fonts can't encode characters outside Windows-1252 at all, so they're replaced.
    def undrawable_character(font)
      component.add_issue(:unsupported, "text contains characters that the built-in font '#{font.family}' can't draw; use a TTF font")
      '?'
    end

    def font_for_glyph(prawn, char, primary_font, fallback_fonts)
      return nil if primary_font.glyph_present?(char)

      fallback_fonts.each do |fb|
        prawn.font(fb)
        return fb if prawn.font.glyph_present?(char)
      end

      :none
    end

    DECORATION_METRICS = { 'underline' => :underline_metrics, 'overline' => :overline_metrics, 'line-through' => :strikethrough_metrics }.freeze

    # Each decoration line's top edge above the baseline, its thickness, and whether it's painted over the text.
    # Line-throughs are painted over it, and underlines and overlines under it.
    def decoration_lines(prawn, size)
      return [] if decoration_paint.empty?

      decoration = component.computed_properties.text_decoration

      DECORATION_METRICS.filter_map do |name, metrics|
        next unless decoration.include?(name)

        offset, thickness = FontMetrics.public_send(metrics, prawn, size)
        [offset + (thickness / 2.0), thickness, name == 'line-through']
      end
    end

    # Filling and stroking separately, as the renderer does for paths, as PDFium mishandles stroke opacity otherwise.
    DECORATION_PAINT = { fill: %w[fill], stroke: %w[stroke], fill_stroke: %w[fill stroke] }.freeze

    # Decorations are painted like their text: filled, stroked or both.  These are prefixes of prawn's shape methods.
    def decoration_paint
      component.inside_clip_path ? [] : DECORATION_PAINT.fetch(component.text_rendering_mode, [])
    end

    def render_decorations(prawn, paint, lines, cursor, y_offset, width)
      lines.product(paint).each do |(top, thickness), operation|
        prawn.public_send "#{operation}_rectangle", [cursor.x, cursor.y + (y_offset || 0) + top], width, thickness
      end
    end

    def render_link_annotation(prawn, size, cursor, y_offset, width)
      href = component.state.anchor_href
      return unless href

      text_bottom = cursor.y + (y_offset || 0) - scaled_font_size(prawn, :descender, size)
      font_height = scaled_font_size(prawn, :height, size)

      LinkRenderer.new(href, [cursor.x, text_bottom + font_height, cursor.x + width, text_bottom]).render(prawn)
    end

    def scaled_font_size(prawn, method_name, size)
      (prawn.font.public_send(method_name) / prawn.font_size) * size
    end

    def components
      @components ||= [component].tap do |comps|
        comps << comps.last.parent_component while comps.last.parent_component
      end
    end

    # Each component's lists hold values for its characters in turn, and the innermost component's value is used.
    def shift_position_values
      x = y = dx = dy = rotate = nil
      components.map(&:positions).each do |positions|
        shifted = positions.x.shift
        x ||= shifted
        shifted = positions.y.shift
        y ||= shifted
        shifted = positions.dx.shift
        dx ||= shifted
        shifted = positions.dy.shift
        dy ||= shifted
        shifted = positions.rotation.length > 1 ? positions.rotation.shift : positions.rotation.first
        rotate ||= shifted
      end
      [x, y, dx, dy, rotate]
    end

    def position_values_remaining?
      lists = components.map(&:positions)
      rotation = lists.map(&:rotation).find(&:any?)
      (rotation && rotation != [0]) || lists.any? { |positions| [positions.x, positions.y, positions.dx, positions.dy].any?(&:any?) }
    end

    def sum_offsets(offsets)
      offsets.compact.reduce(:+)
    end

    def combined_kerning_and_letter_spacing
      kerning = component.kerning_pixels
      letter = component.letter_spacing_pixels

      if kerning && letter
        kerning + letter
      else
        kerning || letter
      end
    end
  end
end
