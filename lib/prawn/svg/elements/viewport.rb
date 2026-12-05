class Prawn::SVG::Elements::Viewport < Prawn::SVG::Elements::Base
  attr_writer :size_overrides

  DEFAULT_SIZE = { 'width' => '100%', 'height' => '100%' }.freeze

  def parse
    parent_dimensions = [state.viewport_sizing.viewport_width, state.viewport_sizing.viewport_height]

    @sizing = Prawn::SVG::Calculators::DocumentSizing.new(parent_dimensions, DEFAULT_SIZE.merge(attributes, @size_overrides || {}))
    @sizing.calculate
    raise SkipElementError, "Invalid attributes on tag #{name}; skipping tag" if @sizing.negative?
    raise SkipElementQuietly if @sizing.invalid?

    @x = x_pixels(attributes['x'] || 0)
    @y = y_pixels(attributes['y'] || 0)

    state.viewport_sizing = @sizing
  end

  def apply
    add_call 'transformation_matrix', 1, 0, 0, 1, @x, -@y if @x != 0 || @y != 0

    if overflow_hidden?
      add_call 'rectangle', [0, y(0)], @sizing.output_width, @sizing.output_height
      add_call 'clip'
    end

    add_call 'transformation_matrix', @sizing.x_scale, 0, 0, @sizing.y_scale, 0, 0
    add_call 'transformation_matrix', 1, 0, 0, 1, -@sizing.x_offset, @sizing.y_offset
  end

  def container?
    true
  end
end
