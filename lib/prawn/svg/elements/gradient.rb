class Prawn::SVG::Elements::Gradient < Prawn::SVG::Elements::Base
  attr_reader :parent_gradient
  attr_reader :x1, :y1, :x2, :y2, :cx, :cy, :r, :fx, :fy, :fr, :units, :stops, :transform_matrix, :wrap

  TAG_NAME_TO_TYPE = {
    'linearGradient' => :linear,
    'radialGradient' => :radial
  }.freeze

  def parse
    # A gradient tag without an ID is inaccessible and can never be used
    raise SkipElementQuietly if attributes['id'].nil?

    parent = document.gradients[href_attribute[1..]] if href_attribute && href_attribute[0] == '#'
    @parent_gradient = parent if parent.is_a?(Prawn::SVG::Elements::Gradient)
    @transform_matrix = Matrix.identity(3)
    @wrap = :pad

    load_gradient_configuration
    load_coordinates
    load_stops

    document.gradients[attributes['id']] = self

    raise SkipElementQuietly # we don't want anything pushed onto the call stack
  end

  def gradient_arguments(element)
    bbox = element.bounding_box

    stroke_width = element.stroke_width
    bbox_with_stroke = bbox&.zip([-stroke_width, stroke_width, stroke_width, -stroke_width])&.map(&:sum)

    matrix = matrix_for_bounding_box(bbox)

    # SVG ignores a gradient that can't be mapped onto the element, such as objectBoundingBox on a horizontal line.
    return solid_arguments(stops.last.merge(opacity: 0.0), bbox_with_stroke) if matrix.singular? || !matrix.all?(&:finite?)

    if type == :radial
      return solid_arguments(stops.last, bbox_with_stroke) unless r.positive?

      {
        from:         focal_point,
        r1:           fr,
        to:           [cx, cy],
        r2:           r,
        stops:        stops,
        matrix:       matrix,
        wrap:         wrap,
        bounding_box: bbox_with_stroke
      }
    else
      return solid_arguments(stops.last, bbox_with_stroke) if [x1, y1] == [x2, y2]

      {
        from:         [x1, y1],
        to:           [x2, y2],
        stops:        stops,
        matrix:       matrix,
        wrap:         wrap,
        bounding_box: bbox_with_stroke
      }
    end
  end

  def derive_attribute(name)
    attributes[name] || parent_gradient&.derive_attribute(name)
  end

  private

  def matrix_for_bounding_box(bbox)
    if bbox && units == :bounding_box
      bounding_x1, bounding_y1, bounding_x2, bounding_y2 = *bbox

      width = bounding_x2 - bounding_x1
      height = bounding_y1 - bounding_y2

      bounding_box_to_user_space_matrix = Matrix[
        [width, 0.0, bounding_x1],
        [0.0, height, document.sizing.output_height - bounding_y1],
        [0.0, 0.0, 1.0]
      ]

      svg_to_pdf_matrix * bounding_box_to_user_space_matrix * transform_matrix
    else
      svg_to_pdf_matrix * transform_matrix
    end
  end

  def solid_arguments(stop, bounding_box)
    { from: [0.0, 0.0], to: [1.0, 0.0], stops: [stop.merge(offset: 0.0), stop.merge(offset: 1.0)], bounding_box: bounding_box }
  end

  # SVG 1.1 13.2.3 moves a focal point outside the circle onto it.  Like browsers, move it just inside, where the
  # gradient is well defined.
  def focal_point
    distance = Math.hypot(fx - cx, fy - cy)
    max_distance = r * 0.999
    return [fx, fy] if distance <= max_distance

    angle = Math.atan2(fy - cy, fx - cx)
    [cx + (max_distance * Math.cos(angle)), cy + (max_distance * Math.sin(angle))]
  end

  def svg_to_pdf_matrix
    @svg_to_pdf_matrix ||= Matrix[[1.0, 0.0, 0.0], [0.0, -1.0, document.sizing.output_height], [0.0, 0.0, 1.0]]
  end

  def type
    TAG_NAME_TO_TYPE.fetch(name)
  end

  def load_gradient_configuration
    @units = derive_attribute('gradientUnits') == 'userSpaceOnUse' ? :user_space : :bounding_box

    if (transform = derive_attribute('gradientTransform'))
      @transform_matrix = parse_transform_attribute(transform, space: :svg)
    end

    if (spread_method = derive_attribute('spreadMethod'))
      spread_method = spread_method.to_sym
      @wrap = [:pad, :reflect, :repeat].include?(spread_method) ? spread_method : :pad
    end
  end

  def load_coordinates
    case [type, units]
    when [:linear, :bounding_box]
      @x1 = percentage_or_proportion(derive_attribute('x1'), 0.0)
      @y1 = percentage_or_proportion(derive_attribute('y1'), 0.0)
      @x2 = percentage_or_proportion(derive_attribute('x2'), 1.0)
      @y2 = percentage_or_proportion(derive_attribute('y2'), 0.0)

    when [:linear, :user_space]
      @x1 = x(derive_attribute('x1') || '0%')
      @y1 = y_pixels(derive_attribute('y1') || '0%')
      @x2 = x(derive_attribute('x2') || '100%')
      @y2 = y_pixels(derive_attribute('y2') || '0%')

    when [:radial, :bounding_box]
      @cx = percentage_or_proportion(derive_attribute('cx'), 0.5)
      @cy = percentage_or_proportion(derive_attribute('cy'), 0.5)
      @r = percentage_or_proportion(derive_attribute('r'), 0.5)
      @fx = percentage_or_proportion(derive_attribute('fx'), cx)
      @fy = percentage_or_proportion(derive_attribute('fy'), cy)
      @fr = percentage_or_proportion(derive_attribute('fr'), 0.0)

    when [:radial, :user_space]
      @cx = x(derive_attribute('cx') || '50%')
      @cy = y_pixels(derive_attribute('cy') || '50%')
      @r = pixels(derive_attribute('r') || '50%')
      @fx = derive_attribute('fx') ? x(derive_attribute('fx')) : cx
      @fy = derive_attribute('fy') ? y_pixels(derive_attribute('fy')) : cy
      @fr = pixels(derive_attribute('fr') || '0%')

    else
      raise 'unexpected type/unit system'
    end
  end

  def load_stops
    @stops = svg_child_elements.each_with_object([]) do |child, result|
      next unless child.name == 'stop'

      stop = Prawn::SVG::Elements::Stop.new(document, child, [], state.dup)
      stop.process
      offset = stop_offset(child.attributes['offset'])

      # Offsets must be strictly increasing (SVG 13.2.4)
      offset = result.last[:offset] if result.last && result.last[:offset] > offset

      opacity = stop.computed_properties.stop_opacity.clamp(0.0, 1.0) * stop.color.alpha
      result << { offset: offset, color: stop.color.value, opacity: opacity }
    end

    if stops.empty?
      if parent_gradient.nil? || parent_gradient.stops.empty?
        raise SkipElementError, 'gradient does not have any valid stops'
      end

      @stops = parent_gradient.stops
    else
      if stops.first[:offset].positive?
        start_stop = stops.first.dup
        start_stop[:offset] = 0
        stops.unshift(start_stop)
      end

      if stops.last[:offset] < 1
        end_stop = stops.last.dup
        end_stop[:offset] = 1
        stops.push(end_stop)
      end
    end
  end

  # A missing offset is zero, like in SVG 2 and browsers.  Figma leaves it out when it is zero.
  def stop_offset(value)
    return 0.0 unless value && Prawn::SVG::AttributeValue.valid?(:number_or_percentage, value)

    percentage_or_proportion(value).clamp(0.0, 1.0)
  end
end
