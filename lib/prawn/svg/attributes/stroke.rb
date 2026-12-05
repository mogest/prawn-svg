module Prawn::SVG::Attributes::Stroke
  CAP_STYLE_TRANSLATIONS = { 'butt' => :butt, 'round' => :round, 'square' => :projecting_square }.freeze
  JOIN_STYLE_TRANSLATIONS = { 'miter' => :miter, 'round' => :round, 'bevel' => :bevel }.freeze

  def parse_stroke_attributes_and_call
    if (width_string = properties.stroke_width) && width_string != 'inherit'
      width = pixels(width_string)
      state.stroke_width = width
      add_call('line_width', width)
    end

    if (linecap = properties.stroke_linecap) && linecap != 'inherit'
      add_call('cap_style', CAP_STYLE_TRANSLATIONS.fetch(linecap, :butt))
    end

    if (linejoin = properties.stroke_linejoin) && linejoin != 'inherit'
      add_call('join_style', JOIN_STYLE_TRANSLATIONS.fetch(linejoin, :miter))
    end

    if (miterlimit = properties.stroke_miterlimit) && miterlimit != 'inherit'
      add_call('miter_limit', miterlimit)
    end

    # A dashoffset on its own re-applies the inherited dasharray with the new offset
    return unless properties.stroke_dasharray || properties.stroke_dashoffset

    dasharray = computed_properties.stroke_dasharray
    values = dasharray == 'none' ? [] : dasharray.map { |value| pixels(value) }
    values *= 2 if values.length.odd?

    if values.sum.zero?
      add_call('undash')
    else
      add_call('dash', values, phase: pixels(computed_properties.stroke_dashoffset))
    end
  end
end
