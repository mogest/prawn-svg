require 'spec_helper'

describe Prawn::SVG::Elements::TextPath do
  let(:document) do
    Prawn::SVG::Document.new(svg, [800, 600], {},
      font_registry: Prawn::SVG::FontRegistry.new('Helvetica' => { normal: nil }, 'Times-Roman' => { normal: nil }))
  end
  let(:element) { Prawn::SVG::Elements::Text.new(document, document.root.elements[2], [], fake_state) }

  let(:prawn) { Prawn::Document.new(margin: 0) }
  let(:renderer) { Prawn::SVG::Renderer.new(prawn, document, {}) }

  def process_and_render
    # Process the defs first to register elements_by_id
    defs = Prawn::SVG::Elements::Container.new(document, document.root.elements[1], [], fake_state)
    defs.process

    element.process
    element.render(prawn, renderer)
  end

  describe 'inside a clip path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 10,50 L 310,50"/></defs>
          <text stroke="red"><textPath href="#mypath">Hello</textPath></text>
        </svg>
      SVG
    end
    let(:element) { Prawn::SVG::Elements::Text.new(document, document.root.elements[2], [], fake_state.tap { |state| state.inside_clip_path = true }) }

    it 'fills the text in white' do
      allow(prawn).to receive(:text_rendering_mode).and_call_original
      expect(prawn).to receive(:fill_color).with('ffffff').and_call_original
      expect(prawn).not_to receive(:text_rendering_mode).with(:fill_stroke)

      process_and_render
    end
  end

  describe 'text along a straight horizontal path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs><path id="mypath" d="M 10,50 L 310,50"/></defs>
          <text font-size="16"><textPath href="#mypath">Hello</textPath></text>
        </svg>
      SVG
    end

    it 'renders characters along the path' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:at], opts[:rotate]]
        method.call(text, **opts)
      end

      process_and_render

      expect(drawn).not_to be_empty
      expect(drawn.map(&:first).join).to eq 'Hello'

      drawn.each do |_text, at, rotate|
        expect(at[1]).to be_within(20).of(550)
        expect(rotate).to be_within(0.1).of(0)
      end
    end
  end

  describe 'with a tspan' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 10,50 L 310,50"/></defs>
          <text><textPath href="#mypath">He<tspan fill="red">llo</tspan></textPath></text>
        </svg>
      SVG
    end

    it 'renders the tspan along the path' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      process_and_render

      expect(drawn.join).to eq 'Hello'
    end

    it 'draws the tspan in its own fill colour' do
      colours = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        colours << [text, prawn.fill_color]
        method.call(text, **opts)
      end

      process_and_render

      expect(colours).to eq [%w[H 000000], %w[e 000000], %w[l ff0000], %w[l ff0000], %w[o ff0000]]
    end

    it 'draws each glyph once per render' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      process_and_render
      element.render(prawn, renderer)

      expect(drawn.join).to eq 'HelloHello'
    end
  end

  describe 'with a transform on the referenced path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,0 L 100,0" transform="translate(20,100) scale(2) rotate(90)"/></defs>
          <text font-size="16"><textPath href="#mypath" startOffset="50%">A</textPath></text>
        </svg>
      SVG
    end

    it 'lays the text out along the transformed path' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [opts[:at], opts[:rotate]]
        method.call(text, **opts)
      end

      process_and_render

      (x, y), rotate = drawn.first
      expect(x).to be_within(0.01).of(20)
      expect(y).to be_within(0.01).of(600 - 200)
      expect(rotate).to be_within(0.01).of(-90)
    end
  end

  describe 'with dominant-baseline on a vertical path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 100,0 L 100,300"/></defs>
          <text font-size="10" dominant-baseline="hanging"><textPath href="#mypath">a</textPath></text>
        </svg>
      SVG
    end

    it 'offsets the glyphs perpendicular to the path' do
      drawn = []
      allow(prawn).to receive(:draw_text) { |_text, **opts| drawn << opts[:at] }

      process_and_render

      hanging = prawn.font.ascender / prawn.font_size * 10
      expect(drawn.first[0]).to be_within(0.01).of(100 - hanging)
      expect(drawn.first[1]).to be_within(0.01).of(600)
    end
  end

  describe 'with baseline-shift on the path and nested tspans' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,100 L 300,100"/></defs>
          <text font-size="10"><textPath href="#mypath" baseline-shift="2">a<tspan baseline-shift="8">b<tspan baseline-shift="-50%" font-size="6">c</tspan></tspan></textPath></text>
        </svg>
      SVG
    end

    it 'accumulates the shifts' do
      drawn = []
      allow(prawn).to receive(:draw_text) { |_text, **opts| drawn << opts[:at][1] }

      process_and_render

      expect(drawn).to eq [502, 510, 507]
    end
  end

  describe 'with text-decoration' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 100,0 L 100,300"/></defs>
          <text font-size="10" text-decoration="underline" letter-spacing="2"><textPath href="#mypath">ab</textPath></text>
        </svg>
      SVG
    end

    it 'underlines each glyph across its advance, rotated to the path' do
      polygons = []
      allow(prawn).to receive(:fill_polygon) { |*points| polygons << points.map { |point| point.map { |n| n.round(2) } } }

      process_and_render

      a, b = %w[a b].map { |char| prawn.width_of(char, size: 10) + 2 }
      # Glyphs face right along a downward path, so the underline is on the left of the path
      top = 99.3
      bottom = 98.3
      expect(polygons).to eq [
        [[top, 600], [top, (600 - a).round(2)], [bottom, (600 - a).round(2)], [bottom, 600]],
        [[top, (600 - a).round(2)], [top, (600 - a - b).round(2)], [bottom, (600 - a - b).round(2)], [bottom, (600 - a).round(2)]]
      ]
    end

    context 'when the text is stroked' do
      let(:svg) do
        <<~SVG
          <svg xmlns="http://www.w3.org/2000/svg">
            <defs><path id="mypath" d="M 0,100 L 300,100"/></defs>
            <text font-size="10" fill="none" stroke="black" text-decoration="underline"><textPath href="#mypath">ab</textPath></text>
          </svg>
        SVG
      end

      it 'strokes the underline under each glyph like the text, without filling it' do
        expect(prawn).to receive(:stroke_polygon).twice.and_call_original
        expect(prawn).not_to receive(:fill_polygon)

        process_and_render
      end
    end
  end

  describe 'with an underline and a line-through' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,100 L 300,100"/></defs>
          <text font-size="10" text-decoration="underline line-through"><textPath href="#mypath">a</textPath></text>
        </svg>
      SVG
    end

    it 'draws the underline under the glyph and the line-through over it' do
      calls = []
      allow(prawn).to receive(:fill_polygon) { |point, *| calls << point[1].round }
      allow(prawn).to receive(:draw_text) { |text, **| calls << text }

      process_and_render

      expect(calls).to eq [499, 'a', 504]
    end
  end

  describe 'with a link' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 100,0 L 100,300"/></defs>
          <text font-size="10"><textPath href="#mypath">a<a href="http://example.com">bc</a></textPath></text>
        </svg>
      SVG
    end

    it 'links each linked glyph over its rotated box' do
      links = []
      allow(prawn).to receive(:link_annotation) { |rect, options| links << [rect.map { |n| n.round(2) }, options[:A][:URI]] }

      process_and_render

      a, b, c = %w[a b c].map { |char| prawn.width_of(char, size: 10) }
      # Glyphs face right along a downward path, so their bottom (the descender) is on the left of the path
      x0 = (100 - (prawn.font.descender / prawn.font_size * 10)).round(2)
      x1 = (x0 + (prawn.font.height / prawn.font_size * 10)).round(2)

      expect(links).to eq [
        [[x0, (600 - a - b).round(2), x1, (600 - a).round(2)], 'http://example.com'],
        [[x0, (600 - a - b - c).round(2), x1, (600 - a - b).round(2)], 'http://example.com']
      ]
    end
  end

  describe 'with startOffset' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
          <text font-size="16"><textPath href="#mypath" startOffset="50">Hi</textPath></text>
        </svg>
      SVG
    end

    it 'starts text at the offset distance' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:at]]
        method.call(text, **opts)
      end

      process_and_render

      expect(drawn).not_to be_empty
      # First character should start at approximately x=50 + half char width
      expect(drawn.first[1][0]).to be > 40
    end
  end

  ['50%', ' 50% '].each do |start_offset|
    describe "with percentage startOffset '#{start_offset}'" do
      let(:svg) do
        <<~SVG
          <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <defs><path id="mypath" d="M 0,50 L 200,50"/></defs>
            <text font-size="16"><textPath href="#mypath" startOffset="#{start_offset}">A</textPath></text>
          </svg>
        SVG
      end

      it 'starts at the percentage of path length' do
        drawn = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          drawn << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        expect(drawn).not_to be_empty
        # 50% of 200 = 100, so first char midpoint at ~100
        expect(drawn.first[1][0]).to be_within(20).of(100)
      end
    end
  end

  describe 'with text-anchor' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
          <text text-anchor="middle"><textPath href="#mypath" startOffset="100">ab</textPath></text>
        </svg>
      SVG
    end

    it 'anchors the text along the path at the start offset' do
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }

      process_and_render

      expect(drawn).to eq [['a', 90.0], ['b', 100.0]]
    end
  end

  describe 'text-anchor width' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
          <text text-anchor="end"><textPath href="#mypath" startOffset="200" #{attributes}>cd</textPath></text>
        </svg>
      SVG
    end

    def drawn_x_positions
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }
      process_and_render
      drawn
    end

    context 'with textLength' do
      let(:attributes) { 'textLength="100"' }

      it 'spaces the glyphs out to fill it, and anchors that width' do
        expect(drawn_x_positions).to eq [['c', 100.0], ['d', 190.0]]
      end
    end

    context 'with letter-spacing' do
      let(:attributes) { 'letter-spacing="10"' }

      it 'spaces the letters and includes the spacing in the anchor width' do
        expect(drawn_x_positions).to eq [['c', 160.0], ['d', 180.0]]
      end
    end
  end

  describe 'positioning along the path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" #{path_attributes} d="M 0,50 L 300,50"/></defs>
          <text #{text_attributes}><textPath href="#mypath" #{attributes}>#{content}</textPath></text>
        </svg>
      SVG
    end
    let(:path_attributes) { '' }
    let(:text_attributes) { '' }
    let(:attributes) { '' }

    def drawn
      calls = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, rotate: 0, **| calls << [text, *at.map { |n| n.round(2) }, rotate.round(2)] }
      process_and_render
      calls
    end

    context 'with x, dx, dy and rotate' do
      let(:text_attributes) { 'x="20"' }
      let(:content) { 'a<tspan dx="5" dy="-4 2">bc</tspan><tspan x="100" rotate="30">d</tspan>e' }

      it 'treats x as a distance along the path, dx as a shift along it, dy as a shift across it, and adds rotate' do
        expect(drawn).to eq [['a', 20.0, 550.0, 0.0], ['b', 35.0, 554.0, 0.0], ['c', 45.0, 552.0, 0.0],
                             ['d', 100.0, 552.0, -30.0], ['e', 110.0, 552.0, 0.0]]
      end
    end

    context 'with an absolute x and text-anchor' do
      let(:text_attributes) { 'text-anchor="middle"' }
      let(:content) { 'ab<tspan x="100">cd</tspan>' }

      it 'anchors each chunk at its own x' do
        expect(drawn.map { |text, x| [text, x] }).to eq [['b', 0.0], ['c', 90.0], ['d', 100.0]]
      end
    end

    context 'with textLength on a tspan and text after it' do
      let(:content) { 'a<tspan textLength="50">bc</tspan>d' }

      it 'spreads the tspan over its textLength, with no space after its last glyph' do
        expect(drawn.map { |text, x| [text, x] }).to eq [['a', 0.0], ['b', 10.0], ['c', 50.0], ['d', 60.0]]
      end
    end

    context 'with spacingAndGlyphs' do
      let(:attributes) { 'textLength="60" lengthAdjust="spacingAndGlyphs"' }
      let(:content) { 'abc' }

      it 'stretches the glyphs and their advances' do
        scaling = []
        allow(prawn).to receive(:horizontal_text_scaling).and_wrap_original do |method, *args, &block|
          scaling << args.first unless args.empty?
          method.call(*args, &block)
        end

        expect(drawn.map { |text, x| [text, x] }).to eq [['a', 0.0], ['b', 20.0], ['c', 40.0]]
        expect(scaling.uniq).to eq [200.0]
      end
    end

    context 'with y values' do
      let(:text_attributes) { 'y="10 20"' }
      let(:content) { 'a<tspan y="30">b</tspan>' }

      it 'ignores them' do
        expect(drawn).to eq [['a', 0.0, 550.0, 0.0], ['b', 10.0, 550.0, 0.0]]
      end
    end

    context 'with spacingAndGlyphs over a zero-size tspan' do
      let(:attributes) { 'textLength="60" lengthAdjust="spacingAndGlyphs"' }
      let(:content) { 'a<tspan font-size="0">b</tspan>c' }

      it 'stretches the other glyphs around it' do
        calls = []
        allow(prawn).to receive(:width_of) { |text, size:, **| size.zero? ? 0.0 : text.length * 10.0 }
        allow(prawn).to receive(:draw_text) { |text, at:, **| calls << [text, at[0]] }

        process_and_render

        expect(calls).to eq [['a', 0.0], ['b', 30.0], ['c', 30.0]]
      end
    end

    context 'inside a text with a textLength' do
      let(:svg) do
        <<~SVG
          <svg xmlns="http://www.w3.org/2000/svg">
            <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
            <text textLength="100">ab<textPath href="#mypath">cd</textPath></text>
          </svg>
        SVG
      end

      it 'spaces the glyphs along the path too' do
        expect(drawn.map { |text, x| [text, x] }).to eq [['ab', 0.0], ['c', 0.0], ['d', 30.0]]
      end
    end

    context 'with a startOffset on a path with a pathLength' do
      let(:path_attributes) { 'pathLength="100"' }
      let(:attributes) { 'startOffset="50"' }
      let(:content) { 'a' }

      it 'scales the offset by the path length' do
        expect(drawn.map { |text, x| [text, x] }).to eq [['a', 150.0]]
      end
    end

    context 'with a percentage startOffset on a path with a pathLength' do
      let(:path_attributes) { 'pathLength="100"' }
      let(:attributes) { 'startOffset="10%"' }
      let(:content) { 'a' }

      it 'takes the percentage of the actual length' do
        expect(drawn.map { |text, x| [text, x] }).to eq [['a', 30.0]]
      end
    end
  end

  describe 'spacing along the path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
          <text><textPath href="#mypath" #{attributes}>#{content}</textPath></text>
        </svg>
      SVG
    end
    let(:content) { 'abc' }

    # Each character is 10 wide, and each kerned pair 2 narrower.
    def drawn_x_positions
      drawn = []
      allow(prawn).to receive(:width_of) { |text, kerning: false, **| (text.length * 10.0) - (kerning ? 2 * (text.length - 1) : 0) }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0].round(6)] }
      process_and_render
      drawn
    end

    context 'with default kerning' do
      let(:attributes) { '' }

      it 'applies pair kerning' do
        expect(drawn_x_positions).to eq [['a', 0.0], ['b', 8.0], ['c', 16.0]]
      end
    end

    context 'with font-kerning none' do
      let(:attributes) { 'font-kerning="none"' }

      it 'does not apply pair kerning' do
        expect(drawn_x_positions).to eq [['a', 0.0], ['b', 10.0], ['c', 20.0]]
      end
    end

    context 'with a kerning length' do
      let(:attributes) { 'kerning="5"' }

      it 'adds the length instead of pair kerning' do
        expect(drawn_x_positions).to eq [['a', 0.0], ['b', 15.0], ['c', 30.0]]
      end
    end

    context 'with percentage word-spacing' do
      let(:attributes) { 'font-kerning="none" font-size="20" word-spacing="25%"' }
      let(:content) { 'a b' }

      it 'resolves it against the font-size' do
        expect(drawn_x_positions).to eq [['a', 0.0], [' ', 10.0], ['b', 25.0]]
      end
    end

    context 'with negative letter-spacing' do
      let(:attributes) { 'font-kerning="none" letter-spacing="-2"' }

      it 'draws the letters closer together' do
        expect(drawn_x_positions).to eq [['a', 0.0], ['b', 8.0], ['c', 16.0]]
      end
    end

    context 'with word-spacing' do
      let(:attributes) { 'font-kerning="none" word-spacing="5"' }
      let(:content) { 'a b' }

      it 'adds the spacing after spaces' do
        expect(drawn_x_positions).to eq [['a', 0.0], [' ', 10.0], ['b', 25.0]]
      end
    end

    context 'with word-spacing and a no-break space' do
      let(:attributes) { 'font-kerning="none" word-spacing="5"' }
      let(:content) { "a\u00A0b" }

      it 'adds the spacing after it' do
        expect(drawn_x_positions).to eq [['a', 0.0], [' ', 10.0], ['b', 25.0]]
      end
    end

    context 'with a nested tspan with its own letter-spacing' do
      let(:attributes) { 'font-kerning="none"' }
      let(:content) { 'a<tspan letter-spacing="5">bc</tspan>d' }

      it 'spaces only the tspan letters' do
        expect(drawn_x_positions).to eq [['a', 0.0], ['b', 10.0], ['c', 25.0], ['d', 40.0]]
      end
    end

    context 'with percentage letter-spacing' do
      let(:attributes) { 'font-kerning="none" font-size="20" letter-spacing="25%"' }

      it 'resolves it against the font-size' do
        expect(drawn_x_positions).to eq [['a', 0.0], ['b', 15.0], ['c', 30.0]]
      end
    end
  end

  describe 'a combining character' do
    before do
      prawn.font_families.update('Open Sans' => { normal: File.expand_path('../../../sample_ttf/OpenSans-SemiboldItalic.ttf', __dir__) })
    end

    let(:document) do
      Prawn::SVG::Document.new(svg, [800, 600], {}, font_registry: Prawn::SVG::FontRegistry.new(prawn.font_families))
    end
    let(:font_family) { 'Open Sans' }
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="#{path}"/></defs>
          <text font-family="#{font_family}" font-kerning="none" letter-spacing="5"><textPath href="#mypath">x\u0301b</textPath></text>
        </svg>
      SVG
    end

    def drawn_text
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.delete("\u0301").length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at.map { |n| n.round(6) }, prawn.font.family] }
      process_and_render
      drawn
    end

    context 'with letter-spacing' do
      let(:path) { 'M 0,50 L 300,50' }

      # Open Sans draws U+0301 with its centre 2.49609375 left of the pen at 16px.
      it 'spaces each grapheme cluster once and centres the mark over its base' do
        expect(drawn_text.map { |text, at| [text, at[0]] }).to eq [['x', 0.0], ["\u0301", 7.496094], ['b', 15.0]]
      end
    end

    context 'on a vertical path' do
      let(:path) { 'M 100,0 L 100,500' }

      it 'draws the mark along the path' do
        expect(drawn_text.map { |text, at| [text, at] }).to eq [['x', [100.0, 600.0]], ["\u0301", [100.0, 592.503906]], ['b', [100.0, 585.0]]]
      end
    end

    context 'in a fallback font' do
      let(:path) { 'M 0,50 L 300,50' }
      let(:font_family) { "Helvetica, 'Open Sans'" }

      it 'draws each character in its own font' do
        expect(drawn_text.map { |text, _, family| [text, family] }).to eq [%w[x Helvetica], ["\u0301", 'Open Sans'], %w[b Helvetica]]
      end
    end
  end

  describe 'with text-anchor on a tspan inside the path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
          <text><textPath href="#mypath" startOffset="100"> <tspan text-anchor="end">cd</tspan>ef</textPath></text>
        </svg>
      SVG
    end

    it 'uses the anchor of the element containing the first character' do
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << (text + at[0].to_s) }

      process_and_render

      expect(drawn).to eq ['c60.0', 'd70.0', 'e80.0', 'f90.0']
    end
  end

  describe 'with text either side' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
          <text x="100" y="20" text-anchor="end">ab<textPath href="#mypath" startOffset="100">cd</textPath>ef</text>
        </svg>
      SVG
    end

    it 'anchors the text before the path alone and continues after it from the end of the path' do
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at] }

      process_and_render

      expect(drawn).to eq [['ab', [80.0, 580.0]], ['c', [80.0, 550.0]], ['d', [90.0, 550.0]], ['ef', [300.0, 550.0]]]
    end
  end

  describe 'when the referenced path is defined later' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs></defs>
          <text font-size="16"><textPath href="#later">Hello</textPath></text>
          <path id="later" d="M 10,50 L 310,50"/>
        </svg>
      SVG
    end

    it 'renders characters along the path' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      process_and_render

      expect(drawn.join).to eq 'Hello'
      expect(document.warnings).to be_empty
    end
  end

  describe 'when referenced path does not exist' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs></defs>
          <text font-size="16"><textPath href="#nonexistent">Hello</textPath></text>
        </svg>
      SVG
    end

    it 'warns and skips' do
      process_and_render
      expect(document.warnings).to include(match(/not a path element/))
    end
  end

  describe 'when href is missing' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs></defs>
          <text font-size="16"><textPath>Hello</textPath></text>
        </svg>
      SVG
    end

    it 'warns and skips' do
      process_and_render
      expect(document.warnings).to include(match(/must reference/))
    end
  end

  describe 'when the referenced path has no d attribute' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath"/></defs>
          <text font-size="16"><textPath href="#mypath">Hello</textPath></text>
        </svg>
      SVG
    end

    it 'renders nothing' do
      expect(prawn).not_to receive(:draw_text)
      process_and_render
    end
  end

  describe 'characters before path start' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <defs><path id="mypath" d="M 0,50 L 300,50"/></defs>
          <text text-anchor="middle"><textPath href="#mypath">cd</textPath></text>
        </svg>
      SVG
    end

    it 'skips them and renders the rest' do
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }

      process_and_render

      expect(drawn).to eq [['d', 0.0]]
    end
  end

  describe 'characters past path end' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs><path id="mypath" d="M 0,50 L 30,50"/></defs>
          <text font-size="16"><textPath href="#mypath">Hello World this is a long text</textPath></text>
        </svg>
      SVG
    end

    it 'stops rendering when past path end' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      process_and_render

      # Should render fewer characters than the full text
      rendered_text = drawn.join
      expect(rendered_text.length).to be < 'Hello World this is a long text'.length
    end
  end

  describe 'text along a curved path' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs><path id="mypath" d="M 0,100 C 50,0 150,0 200,100"/></defs>
          <text font-size="12"><textPath href="#mypath">Curved</textPath></text>
        </svg>
      SVG
    end

    it 'renders characters with varying angles' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:rotate]]
        method.call(text, **opts)
      end

      process_and_render

      expect(drawn).not_to be_empty
      # Characters along a curve should have different rotation angles
      angles = drawn.map { |_, r| r }.compact
      expect(angles.uniq.length).to be > 1 if angles.length > 1
    end
  end
end
