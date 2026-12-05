class Prawn::SVG::Elements::Path < Prawn::SVG::Elements::Base
  include Prawn::SVG::Calculators::ArcToBezierCurve
  include Prawn::SVG::Pathable

  INSIDE_SPACE_REGEXP = /[ \t\r\n,]*/.freeze
  OUTSIDE_SPACE_REGEXP = /[ \t\r\n]*/.freeze
  INSIDE_REGEXP = /#{INSIDE_SPACE_REGEXP}(?>([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:(?<=[0-9])[eE][+-]?[0-9]+)?))/.freeze
  FLAG_REGEXP = /#{INSIDE_SPACE_REGEXP}([01])/.freeze
  COMMAND_REGEXP = /\A#{OUTSIDE_SPACE_REGEXP}([A-Za-z])((?:#{INSIDE_REGEXP})*)#{OUTSIDE_SPACE_REGEXP}/.freeze

  A_PARAMETERS_REGEXP = /\A#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{FLAG_REGEXP}#{FLAG_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}/.freeze
  ONE_PARAMETER_REGEXP = /\A#{INSIDE_REGEXP}/.freeze
  TWO_PARAMETER_REGEXP = /\A#{INSIDE_REGEXP}#{INSIDE_REGEXP}/.freeze
  FOUR_PARAMETER_REGEXP = /\A#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}/.freeze
  SIX_PARAMETER_REGEXP = /\A#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}#{INSIDE_REGEXP}/.freeze

  COMMAND_MATCH_MAP = {
    'A' => A_PARAMETERS_REGEXP,
    'C' => SIX_PARAMETER_REGEXP,
    'H' => ONE_PARAMETER_REGEXP,
    'L' => TWO_PARAMETER_REGEXP,
    'M' => TWO_PARAMETER_REGEXP,
    'Q' => FOUR_PARAMETER_REGEXP,
    'S' => FOUR_PARAMETER_REGEXP,
    'T' => TWO_PARAMETER_REGEXP,
    'V' => ONE_PARAMETER_REGEXP
  }.freeze

  FLOAT_ERROR_DELTA = 1e-10

  attr_reader :commands

  def parse
    @commands = []
    require_attributes 'd'

    @last_point = nil

    data = attributes['d'].gsub(/#{OUTSIDE_SPACE_REGEXP}$/, '')

    matched_commands, remainder = match_all(data, COMMAND_REGEXP)

    raise SkipElementError, 'Path data must begin with a moveto' unless matched_commands.empty? || matched_commands[0][0].upcase == 'M'

    valid = matched_commands.all? { |command, parameters| parse_command(command, parameters) }
    add_issue(:invalid, 'Invalid path data; rendering the path up to the error') unless valid && remainder.empty?
  end

  def apply
    apply_commands
    apply_markers
  end

  protected

  # Returns false if the command's parameters are invalid, after parsing as much of the command as possible
  def parse_command(command, parameters)
    if command.upcase == 'Z'
      parse_path_command(command, [])
      return parameters.empty?
    end

    regexp = COMMAND_MATCH_MAP[command.upcase] or return false
    matched_values, remainder = match_all(parameters, regexp)
    values = matched_values
             .map { |value| value.map { |number| Prawn::SVG::Number.parse(number.chomp('.')) } }
             .take_while { |value| !value.include?(nil) }
    return false if values.empty?

    valid = values.length == matched_values.length && remainder.empty?
    parse_path_command(command, values)
    valid
  end

  def parse_path_command(command, values)
    upcase_command = command.upcase
    relative = command != upcase_command

    case upcase_command
    when 'M' # moveto
      x, y = values.shift

      if relative && @last_point
        x += @last_point.first
        y += @last_point.last
      end

      @subpath_initial_point = [x, y]
      push_command Prawn::SVG::Pathable::Move.new(@subpath_initial_point)

      return parse_path_command(relative ? 'l' : 'L', values) if values.any?

    when 'Z' # closepath
      push_command Prawn::SVG::Pathable::Close.new(@subpath_initial_point)

    when 'L' # lineto
      while values.any?
        x, y = values.shift
        if relative
          x += @last_point.first
          y += @last_point.last
        end

        push_command Prawn::SVG::Pathable::Line.new([x, y])
      end

    when 'H' # horizontal lineto
      while values.any?
        x = values.shift.first
        x += @last_point.first if relative
        push_command Prawn::SVG::Pathable::Line.new([x, @last_point.last])
      end

    when 'V' # vertical lineto
      while values.any?
        y = values.shift.first
        y += @last_point.last if relative
        push_command Prawn::SVG::Pathable::Line.new([@last_point.first, y])
      end

    when 'C' # curveto
      while values.any?
        x1, y1, x2, y2, x, y = values.shift

        if relative
          x += @last_point.first
          x1 += @last_point.first
          x2 += @last_point.first
          y += @last_point.last
          y1 += @last_point.last
          y2 += @last_point.last
        end

        @previous_control_point = [x2, y2]
        push_command Prawn::SVG::Pathable::Curve.new([x, y], [x1, y1], [x2, y2])
      end

    when 'S' # shorthand/smooth curveto
      while values.any?
        x2, y2, x, y = values.shift

        if relative
          x += @last_point.first
          x2 += @last_point.first
          y += @last_point.last
          y2 += @last_point.last
        end

        if @previous_control_point
          x1 = (2 * @last_point.first) - @previous_control_point.first
          y1 = (2 * @last_point.last) - @previous_control_point.last
        else
          x1, y1 = @last_point
        end

        @previous_control_point = [x2, y2]
        push_command Prawn::SVG::Pathable::Curve.new([x, y], [x1, y1], [x2, y2])
      end

    when 'Q', 'T' # quadratic curveto
      while values.any?
        if (shorthand = upcase_command == 'T')
          x, y = values.shift
        else
          x1, y1, x, y = values.shift
        end

        if relative
          x += @last_point.first
          x1 += @last_point.first if x1
          y += @last_point.last
          y1 += @last_point.last if y1
        end

        if shorthand
          if @previous_quadratic_control_point
            x1 = (2 * @last_point.first) - @previous_quadratic_control_point.first
            y1 = (2 * @last_point.last) - @previous_quadratic_control_point.last
          else
            x1, y1 = @last_point
          end
        end

        # convert from quadratic to cubic
        cx1 = @last_point.first + ((x1 - @last_point.first) * 2 / 3.0)
        cy1 = @last_point.last + ((y1 - @last_point.last) * 2 / 3.0)
        cx2 = cx1 + ((x - @last_point.first) / 3.0)
        cy2 = cy1 + ((y - @last_point.last) / 3.0)

        @previous_quadratic_control_point = [x1, y1]

        push_command Prawn::SVG::Pathable::Curve.new([x, y], [cx1, cy1], [cx2, cy2])
      end

    when 'A'
      while values.any?
        rx, ry, phi, fa, fs, x2, y2 = values.shift

        x1, y1 = @last_point

        if relative
          x2 += x1
          y2 += y1
        end

        # Normalise values as per F.6.2
        rx = rx.abs
        ry = ry.abs
        phi = (phi % 360) * 2 * Math::PI / 360.0

        # F.6.2: If the endpoints (x1, y1) and (x2, y2) are identical, then this is equivalent to omitting the elliptical arc segment entirely.
        next if within_float_delta?(x1, x2) && within_float_delta?(y1, y2)

        # F.6.2: If rx = 0 or ry = 0 then this arc is treated as a straight line segment (a "lineto") joining the endpoints.
        if within_float_delta?(rx, 0) || within_float_delta?(ry, 0)
          push_command Prawn::SVG::Pathable::Line.new([x2, y2])
          next
        end

        # We need to get the center co-ordinates, as well as the angles from the X axis to the start and end
        # points.  To do this, we use the algorithm documented in the SVG specification section F.6.5.

        # F.6.5.1
        xp1 = (Math.cos(phi) * ((x1 - x2) / 2.0)) + (Math.sin(phi) * ((y1 - y2) / 2.0))
        yp1 = (-Math.sin(phi) * ((x1 - x2) / 2.0)) + (Math.cos(phi) * ((y1 - y2) / 2.0))

        # F.6.6.2
        r2x = rx * rx
        r2y = ry * ry
        hat = (xp1 * xp1 / r2x) + (yp1 * yp1 / r2y)
        if hat > 1
          rx *= Math.sqrt(hat)
          ry *= Math.sqrt(hat)
        end

        # F.6.5.2
        r2x = rx * rx
        r2y = ry * ry
        square = ((r2x * r2y) - (r2x * yp1 * yp1) - (r2y * xp1 * xp1)) / ((r2x * yp1 * yp1) + (r2y * xp1 * xp1))
        square = 0 if square.negative? && square > -FLOAT_ERROR_DELTA # catch rounding errors
        base = Math.sqrt(square)
        base *= -1 if fa == fs
        cpx = base * rx * yp1 / ry
        cpy = base * -ry * xp1 / rx

        # F.6.5.3
        cx = (Math.cos(phi) * cpx) + (-Math.sin(phi) * cpy) + ((x1 + x2) / 2)
        cy = (Math.sin(phi) * cpx) + (Math.cos(phi) * cpy) + ((y1 + y2) / 2)

        # F.6.5.5 - compute the eccentric anomaly (eta) of the start point
        vx = (xp1 - cpx) / rx
        vy = (yp1 - cpy) / ry
        eta_1 = Math.atan2(vy, vx)

        # F.6.5.6 - compute the sweep angle between start and end points
        ux = vx
        uy = vy
        vx = (-xp1 - cpx) / rx
        vy = (-yp1 - cpy) / ry

        d_eta = Math.atan2((ux * vy) - (uy * vx), (ux * vx) + (uy * vy))

        # Adjust range
        if fs.zero?
          d_eta -= 2 * Math::PI if d_eta.positive?
        elsif d_eta.negative?
          d_eta += 2 * Math::PI
        end

        eta_2 = eta_1 + d_eta

        calculate_bezier_curve_points_for_arc(cx, cy, rx, ry, eta_1, eta_2, phi).each do |points|
          push_command Prawn::SVG::Pathable::Curve.new(points[:p2], points[:q1], points[:q2])
        end
      end
    end

    @previous_control_point = nil unless %w[C S].include?(upcase_command)
    @previous_quadratic_control_point = nil unless %w[Q T].include?(upcase_command)
  end

  def within_float_delta?(a, b)
    (a - b).abs < FLOAT_ERROR_DELTA
  end

  # regexp must start with \A.  Returns the captures of each match and the unmatched remainder of the string.
  def match_all(string, regexp)
    result = []
    while string != '' && (matches = string.match(regexp))
      result << matches.captures
      string = matches.post_match
    end
    [result, string]
  end

  def push_command(command)
    @commands << command
    @last_point = command.destination
  end
end
