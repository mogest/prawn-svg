module Prawn::SVG
  class Elements::Text < Elements::DirectRenderBase
    Cursor = Struct.new(:x, :y)

    def process
      @parent_state = state.dup
      super
    end

    def parse
      @root_component = Elements::TextComponent.new(document, source, [], @parent_state)
      @root_component.process

      reintroduce_trailing_and_leading_whitespace if @root_component.children
    end

    # Charged to the work budget each time a copy of the svg:render call is made.
    def work
      @work ||= [].tap { |text_nodes| build_text_node_queue(text_nodes, @root_component) }.sum { |node| node.text.length } + 1
    end

    def render(prawn, renderer)
      return unless @root_component.children

      origin_x = @root_component.x_values.first
      origin_y = @root_component.y_values.first

      @root_component.carried_offsets = nil
      @root_component.lay_out(prawn)
      anchor_text_chunks

      # Clip text is drawn into a soft mask, where white marks the clipping region.
      prawn.fill_color('ffffff') if @root_component.inside_clip_path

      cursor = Cursor.new(0, document.sizing.output_height)

      if vertical_writing_mode?
        render_vertical(prawn, renderer, cursor, origin_x, origin_y)
      else
        @root_component.render_component(prawn, renderer, cursor)
      end
    end

    private

    # The root text component processes the same source element and reports its issues
    def add_source_issue(category, message); end

    def vertical_writing_mode?
      wm = @root_component.computed_properties.writing_mode
      ['vertical-rl', 'vertical-lr', 'tb-rl', 'tb'].include?(wm)
    end

    def render_vertical(prawn, renderer, cursor, origin_x, origin_y)
      origin_x ||= 0
      origin_y ||= document.sizing.output_height

      prawn.rotate(-90, origin: [origin_x, origin_y]) do
        @root_component.render_component(prawn, renderer, cursor)
      end
    end

    # Each absolute x starts a new text chunk, anchored by the element containing its first character.
    # Text paths anchor themselves along their path, and text following one continues unanchored from the path's end.
    def anchor_text_chunks
      items = []
      build_text_node_queue(items, @root_component, stop_at: Elements::TextPath)
      chunks = items.flat_map do |item|
        item.is_a?(Elements::TextPath) ? [[nil, nil]] : item.chunks.map { |chunk| [item.component, chunk] }
      end

      chunks.slice_before { |_, chunk| chunk.nil? || chunk.x }.each do |group|
        component, first = group.first
        next unless first

        width = group.sum { |_, chunk| (chunk.fixed_width || chunk.base_width) + (chunk.dx || 0) } - (first.dx || 0)
        first.anchor_shift = component.text_anchor_shift(width)
      end
    end

    def reintroduce_trailing_and_leading_whitespace
      text_nodes = []
      build_text_node_queue(text_nodes, @root_component)

      remove_whitespace_only_text_nodes_and_start_and_end(text_nodes)
      remove_text_nodes_that_are_completely_empty(text_nodes)
      apportion_leading_and_trailing_spaces(text_nodes)
    end

    def build_text_node_queue(queue, component, stop_at: nil)
      return unless component.children

      component.children.each do |element|
        case element
        when Elements::TextNode, stop_at
          queue << element
        else
          build_text_node_queue(queue, element, stop_at: stop_at)
        end
      end
    end

    def remove_whitespace_only_text_nodes_and_start_and_end(text_nodes)
      text_nodes.pop   while text_nodes.last  && text_nodes.last.text.empty?
      text_nodes.shift while text_nodes.first && text_nodes.first.text.empty?
    end

    def remove_text_nodes_that_are_completely_empty(text_nodes)
      text_nodes.reject! do |text_node|
        text_node.text.empty? && !text_node.trailing_space? && !text_node.leading_space?
      end
    end

    def apportion_leading_and_trailing_spaces(text_nodes)
      text_nodes.each_cons(2) do |a, b|
        if a.text.empty?
          # Empty strings can only get a leading space from the previous non-empty text,
          # and never get a trailing space
        elsif a.trailing_space?
          a.text += ' '
        elsif b.leading_space?
          b.text = " #{b.text}"
        end
      end
    end
  end
end
