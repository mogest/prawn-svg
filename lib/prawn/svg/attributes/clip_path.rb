module Prawn::SVG::Attributes::ClipPath
  GEOMETRY_CALLS = %w[
    move_to line_to curve_to close_path rectangle rounded_rectangle circle circle_at ellipse ellipse_at
  ].freeze
  PATH_CONSTRUCTION_CALLS = GEOMETRY_CALLS + %w[save restore]

  def parse_clip_path_attribute_and_call
    clip_path_element = extract_element_from_url_id_reference(properties.clip_path, 'clipPath', 'clip-path')

    if clip_path_element
      clip_calls = clip_path_element.build_clip_calls(self)
      return if clip_calls.nil?

      # PDF ignores a clip with no path, but SVG clips everything away.
      return set_display_none unless contains_call?(clip_calls) { |call| GEOMETRY_CALLS.include?(call) || call == 'svg:render' }

      add_call_and_enter 'save_graphics_state'

      if contains_call?(clip_calls) { |call| call == 'svg:render' }
        # Text in clip paths is implemented using a PDF soft mask. The text
        # renders in white fill inside the mask to define the visible region.
        # This correctly unions multiple text elements, unlike PDF text
        # rendering mode 7 which intersects separate text objects.
        @calls << ['soft_mask', [], {}, clip_calls]
      else
        # PDF doesn't allow q and Q while a path is being built, but they can only be dropped when nothing else
        # changes the graphics state.
        clip_calls = without_save_and_restore(clip_calls) if only_path_construction?(clip_calls)
        @calls.concat clip_calls

        # SVG's clip-rule applies per-element (determining each shape's interior),
        # then elements are unioned. PDF's W* applies even-odd to the entire combined
        # path, which incorrectly creates holes between separate shapes. Only use W*
        # when there's a single child element, where self-intersection matters.
        if clip_path_element.drawn_child_count == 1 && clip_path_element.computed_properties.clip_rule == 'evenodd'
          add_call 'clip', clip_rule: :even_odd
        else
          add_call 'clip'
        end
      end
    end
  end

  private

  def contains_call?(calls, &block)
    calls.any? do |call, _arguments, _kwarguments, children|
      yield(call) || contains_call?(children, &block)
    end
  end

  def only_path_construction?(calls)
    !contains_call?(calls) { |call| !PATH_CONSTRUCTION_CALLS.include?(call) }
  end

  def without_save_and_restore(calls)
    calls.filter_map do |call, arguments, kwarguments, children|
      [call, arguments, kwarguments, without_save_and_restore(children)] unless %w[save restore].include?(call)
    end
  end
end
