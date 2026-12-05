module Prawn::SVG::Attributes::Opacity
  def parse_opacity_attributes_and_call
    # The opacity property is not inherited, but the opacity applies to all children underneath the element.
    #
    # Having an opacity property on a parent, and again on a child, multiplies the parent and child's opacities
    # when drawing the children.
    #
    # The fill-opacity and stroke-opacity properties are inherited, but children which have a different value
    # are displayed at that opacity rather than multiplying the parent's fill/stroke opacity with the child's.
    #
    # opacity and fill/stroke opacity can both be applied to the same element, and they multiply together.

    # Clip shapes are only geometry, so a hidden one has to be left out. Clip text is drawn into a soft mask, so
    # it's handled below.
    if state.inside_clip_path && !is_a?(Prawn::SVG::Elements::DirectRenderBase)
      raise Prawn::SVG::Elements::Base::SkipElementQuietly if drawable? && computed_properties.visibility != 'visible'

      return
    end

    opacity = computed_properties.opacity&.to_f&.clamp(0, 1) unless state.inside_clip_path
    fill_opacity = paint_opacity(computed_properties.fill_opacity, computed_properties.fill)
    stroke_opacity = paint_opacity(computed_properties.stroke_opacity, computed_properties.stroke)

    state.opacity *= opacity if opacity

    fill_opacity *= state.opacity
    stroke_opacity *= state.opacity

    fill_opacity = stroke_opacity = 0 if computed_properties.visibility != 'visible'

    if state.last_fill_opacity != fill_opacity || state.last_stroke_opacity != stroke_opacity
      state.last_fill_opacity = fill_opacity
      state.last_stroke_opacity = stroke_opacity
      add_call_and_enter 'transparent', fill_opacity, stroke_opacity
    end
  end

  private

  def paint_opacity(opacity, paint)
    # Clip paths ignore paint, and images aren't painted with fill or stroke.
    return 1 if state.inside_clip_path || is_a?(Prawn::SVG::Elements::Image)

    color = paint.resolve(document.gradients, computed_properties.color, document.color_mode)
    opacity.to_f.clamp(0, 1) * (color.respond_to?(:alpha) ? color.alpha : 1)
  end
end
