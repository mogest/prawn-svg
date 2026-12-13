require "#{File.dirname(__FILE__)}/../../../spec_helper"

describe Prawn::SVG::Elements::Text do
  let(:document) do
    Prawn::SVG::Document.new(svg, [800, 600], {},
      font_registry: Prawn::SVG::FontRegistry.new('Helvetica' => { normal: nil }, 'Courier' => { normal: nil }, 'Times-Roman' => { normal: nil }))
  end
  let(:element) { Prawn::SVG::Elements::Text.new(document, document.root, [], fake_state) }

  let(:prawn) { Prawn::Document.new(margin: 0) }
  let(:renderer) { Prawn::SVG::Renderer.new(prawn, document, {}) }

  def process_and_render
    element.process
    element.render(prawn, renderer)
  end

  describe 'non-rendering children' do
    let(:svg) { '<text>Hi<title>a</title><desc>b</desc><metadata/><tspan><title>c</title>there</tspan></text>' }

    it 'ignores them without an issue' do
      element.process
      expect(document.issues).to be_empty
    end
  end

  describe 'rendering the same element twice' do
    let(:svg) { '<text opacity="0.5">a<tspan fill="red">b</tspan></text>' }

    it 'draws each glyph once per render' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      element.process
      2.times { element.render(prawn, renderer) }

      expect(drawn).to eq %w[a b a b]
    end
  end

  describe 'rendering text with position lists twice' do
    let(:svg) { %(<text x="10 20" y="30" dx="1 2 3 0 0 0 0 7" rotate="5 6">ab<tspan x="40" dy="4">cd</tspan>efe\u0301</text>) }

    it 'positions the glyphs the same way each time' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:at], opts[:rotate]]
        method.call(text, **opts)
      end

      element.process
      2.times { element.render(prawn, renderer) }

      expect(drawn.length).to eq 14
      expect(drawn.last(7)).to eq drawn.first(7)
    end
  end

  describe 'rendering scaled text twice' do
    let(:svg) { '<text transform="scale(2)">a</text>' }

    it 'applies the same transformation each time' do
      matrices = []
      allow(prawn).to receive(:transformation_matrix).and_wrap_original do |method, *args, &block|
        matrices << args
        method.call(*args, &block)
      end

      element.process
      2.times { element.render(prawn, renderer) }

      expect(matrices).to eq [[2.0, 0.0, 0.0, 2.0, 0.0, -792.0]] * 2
    end
  end

  describe 'rendering a tspan with a mask twice' do
    let(:svg) do
      '<svg><mask id="m"><rect width="10" height="10" fill="white"/></mask><text id="t">a<tspan mask="url(#m)">b</tspan></text></svg>'
    end

    it 'draws the mask content on every render' do
      Prawn::SVG::Elements::Root.new(document, document.root, []).process
      text = document.elements_by_id['t']
      expect(prawn).to receive(:rectangle).twice.and_call_original

      2.times { text.render(prawn, renderer) }
    end
  end

  describe 'coordinate lists' do
    let(:svg) { '<text x=" 10, 20 " y="  30">Hi</text>' }

    it 'ignores surrounding whitespace' do
      element.process
      root = element.instance_variable_get(:@root_component)
      expect(root.x_values).to eq [10.0, 20.0]
      expect(root.y_values).to eq [570.0]
    end
  end

  describe 'basic text rendering' do
    let(:svg) { '<text>Hello World</text>' }

    it 'renders simple text' do
      expect(prawn).to receive(:draw_text).with(anything, hash_including(:size, :at)).and_call_original

      process_and_render
    end

    it 'lays out the text during rendering' do
      allow(prawn).to receive(:width_of).and_call_original
      expect(prawn).to receive(:save_font).at_least(:once).and_call_original
      expect(prawn).to receive(:width_of).with('Hello World', hash_including(:kerning)).and_call_original

      process_and_render
    end
  end

  describe 'xml:space preserve' do
    let(:svg) { %(<text#{attributes}>some\n\t  text</text>) }

    context 'when xml:space is preserve' do
      let(:attributes) { ' xml:space="preserve"' }

      it 'converts newlines and tabs to spaces, and preserves spaces' do
        allow(prawn).to receive(:width_of).and_call_original
        allow(prawn).to receive(:draw_text).and_call_original
        expect(prawn).to receive(:width_of).with('some    text', hash_including(:kerning, :size)).and_call_original

        process_and_render
      end
    end

    context 'when xml:space is unspecified' do
      let(:attributes) { '' }

      it 'strips space' do
        allow(prawn).to receive(:width_of).and_call_original
        allow(prawn).to receive(:draw_text).and_call_original
        expect(prawn).to receive(:width_of).with('some text', hash_including(:kerning, :size)).and_call_original

        process_and_render
      end
    end
  end

  describe 'conventional whitespace handling' do
    let(:drawn_texts) { [] }

    before do
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn_texts << text
        method.call(text, **opts)
      end
    end

    let(:svg) do
      <<~SVG
        <text>
          <tspan>
          </tspan>
          Some text here
          <tspan>More text</tspan>
        Even more
        <tspan></tspan>
        <tspan>
          leading goodness
          </tspan>
          ok
              <tspan>
              </tspan>
        </text>
      SVG
    end

    it 'correctly apportions white space between the tags' do
      process_and_render
      expect(drawn_texts).to eq ['Some text here ', 'More text', 'Even more', ' leading goodness ', 'ok']
    end

    context 'with whitespace-only text between elements' do
      let(:svg) { "<text>a<tspan> </tspan> b<tspan>c</tspan>\n  <tspan>d</tspan></text>" }

      it 'collapses it to one space' do
        process_and_render
        expect(drawn_texts).to eq ['a', ' ', 'b', 'c', ' ', 'd']
      end
    end

    context 'with a space after preserved white space' do
      let(:svg) { '<text>x<tspan xml:space="preserve">y </tspan> z</text>' }

      it 'keeps both' do
        process_and_render
        expect(drawn_texts).to eq ['x', 'y ', ' z']
      end
    end
  end

  describe 'when text-anchor is specified' do
    let(:svg) { '<g text-anchor="middle" font-size="12"><text x="50" y="14">Text</text></g>' }
    let(:element) { Prawn::SVG::Elements::Container.new(document, document.root, [], fake_state) }

    it 'should inherit text-anchor from parent element' do
      allow(prawn).to receive(:width_of).and_return(40.0)
      expect(prawn).to receive(:draw_text).with('Text', hash_including(at: [30.0, 586.0])).and_call_original

      element.process
      renderer.render_calls(prawn, element.calls)
    end
  end

  describe 'text-anchor per text chunk' do
    def drawn_x_positions
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }
      process_and_render
      drawn
    end

    context 'with an anchor inherited by tspans that each have an x' do
      let(:svg) { '<text x="150" text-anchor="middle"><tspan x="150">First</tspan><tspan x="150" dy="20">Second</tspan></text>' }

      it 'anchors each line separately' do
        expect(drawn_x_positions).to eq [['First', 125.0], ['Second', 120.0]]
      end
    end

    context 'with the anchor on the tspans' do
      let(:svg) { '<text><tspan x="150" text-anchor="middle">First</tspan><tspan x="150" text-anchor="end">Second</tspan></text>' }

      it 'uses the anchor of each tspan' do
        expect(drawn_x_positions).to eq [['First', 125.0], ['Second', 90.0]]
      end
    end

    context 'with mixed anchors inside a chunk' do
      let(:svg) { '<text x="100" text-anchor="end">ab<tspan text-anchor="start">cd</tspan></text>' }

      it 'uses the anchor of the element containing the first character' do
        expect(drawn_x_positions).to eq [['ab', 60.0], ['cd', 80.0]]
      end
    end

    context 'with a list of x values' do
      let(:svg) { '<text x="100 120 140" text-anchor="middle">abc</text>' }

      it 'centres each glyph on its own x' do
        expect(drawn_x_positions).to eq [['a', 95.0], ['b', 115.0], ['c', 135.0]]
      end
    end

    context 'with no x' do
      let(:svg) { '<text text-anchor="end">abc</text>' }

      it 'anchors the text at the origin' do
        expect(drawn_x_positions).to eq [['abc', -30.0]]
      end
    end

    context 'with a dx on the first character' do
      let(:svg) { '<text x="100" dx="5" text-anchor="end">abc</text>' }

      it 'applies the dx after anchoring' do
        expect(drawn_x_positions).to eq [['abc', 75.0]]
      end
    end

    context 'with a tspan that has a y but no x' do
      let(:svg) { '<text x="100" text-anchor="middle">ab<tspan y="20">cdef</tspan></text>' }

      it 'anchors the tspan separately, from where the text before it ends before that text is anchored' do
        expect(drawn_x_positions).to eq [['ab', 90.0], ['cdef', 100.0]]
      end
    end

    context 'with a list of y values and one x' do
      let(:svg) { '<text x="100" y="10 20 30" text-anchor="middle">abc</text>' }

      it 'centres each glyph where it would start unanchored' do
        expect(drawn_x_positions).to eq [['a', 95.0], ['b', 105.0], ['c', 115.0]]
      end
    end
  end

  describe 'letter-spacing after the last character' do
    def drawn_x_positions
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }
      process_and_render
      drawn
    end

    context 'with text-anchor end' do
      let(:svg) { '<text x="200" text-anchor="end" letter-spacing="10">ab</text>' }

      it 'includes it in the anchored width' do
        expect(drawn_x_positions).to eq [['ab', 160.0]]
      end
    end

    context 'before a sibling' do
      let(:svg) { '<text letter-spacing="10">a<tspan>b</tspan>c</text>' }

      it 'advances past it' do
        expect(drawn_x_positions).to eq [['a', 0.0], ['b', 20.0], ['c', 40.0]]
      end
    end
  end

  describe 'em letter-spacing inherited by a larger tspan' do
    let(:svg) { '<text font-size="20" letter-spacing="1em">a<tspan font-size="40">b</tspan>c</text>' }

    it 'keeps the spacing computed at the text element' do
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }
      process_and_render

      expect(drawn).to eq [['a', 0.0], ['b', 30.0], ['c', 60.0]]
    end
  end

  describe 'percentage letter-spacing' do
    let(:svg) { '<text font-size="20" letter-spacing="50%">a<tspan font-size="40">b</tspan>c</text>' }

    it "resolves it against each element's own font-size" do
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }
      process_and_render

      expect(drawn).to eq [['a', 0.0], ['b', 20.0], ['c', 50.0]]
    end
  end

  describe 'word-spacing with a no-break space' do
    let(:svg) { "<text word-spacing=\"10\" text-anchor=\"end\" x=\"100\">a\u00A0b</text>" }

    it 'applies it as to a space' do
      drawn = []
      allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0], prawn.word_spacing] }
      process_and_render

      expect(drawn).to eq [['a b', 60.0, 10]]
    end
  end

  describe 'combining characters' do
    def drawn_text
      drawn = []
      allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }
      process_and_render
      drawn
    end

    context 'with a precomposed form' do
      let(:svg) { "<text>cafe\u0301</text>" }

      it 'draws the precomposed character' do
        expect(drawn_text).to eq [["caf\u00E9", 0]]
      end
    end

    context 'with a list of x positions' do
      let(:svg) { "<text x=\"0 100 200\">e\u0301b</text>" }

      it 'assigns the positions to the characters as written' do
        expect(drawn_text.last).to eq ['b', 200.0]
      end
    end

    context 'without a precomposed form' do
      before do
        prawn.font_families.update('Open Sans' => { normal: File.expand_path('../../../sample_ttf/OpenSans-SemiboldItalic.ttf', __dir__) })
      end

      let(:document) do
        Prawn::SVG::Document.new(svg, [800, 600], {}, font_registry: Prawn::SVG::FontRegistry.new(prawn.font_families))
      end

      def drawn_text
        drawn = []
        allow(prawn).to receive(:width_of) { |text, **| text.delete("\u0301").length * 10.0 }
        allow(prawn).to receive(:draw_text) { |text, at:, rotate: nil, **| drawn << [text, at[0].round, rotate] }
        process_and_render
        drawn
      end

      context 'with lists of x and rotate values' do
        let(:svg) { "<text font-family=\"Open Sans\" x=\"0 100 200 300\" rotate=\"10 20 30 40\">ax\u0301bc</text>" }

        it "draws the cluster at its first character's values and ignores the others" do
          expect(drawn_text).to eq [['a', 0, -10.0], ['x', 100, -20.0], ["\u0301", 107, -20.0], ['b', 300, -40.0], ['c', 310, -40.0]]
        end
      end

      context 'with a list of dx values' do
        let(:svg) { "<text font-family=\"Open Sans\" dx=\"0 0 50\">ax\u0301bc</text>" }

        it 'moves the character after the cluster by the dx of its other characters' do
          expect(drawn_text).to eq [['a', 0, nil], ['x', 10, nil], ["\u0301", 17, nil], ['bc', 70, nil]]
        end
      end

      context 'with a character that NFC replaces' do
        let(:svg) { "<text font-family=\"Open Sans\">\u2126</text>" }

        it 'draws it as written' do
          expect(drawn_text).to eq [["\u2126", 0, nil]]
        end
      end

      context 'with decomposed Hangul' do
        let(:svg) { "<text font-family=\"Open Sans\">\u1100\u1161\u11A8</text>" }

        it 'draws the composed syllable' do
          expect(drawn_text.map(&:first)).to eq ["\uAC01"]
        end
      end

      context 'with a combining character starting a tspan' do
        let(:svg) { "<text font-family=\"Open Sans\">x<tspan>\u0301</tspan></text>" }

        it 'draws it at the pen position, as it has no base character to centre over' do
          expect(drawn_text).to eq [['x', 0, nil], ["\u0301", 10, nil]]
        end
      end

      context 'with a list of dx values reaching into a cluster that ends a tspan' do
        let(:svg) { "<text font-family=\"Open Sans\" dx=\"0 0 50\"><tspan>ax\u0301</tspan>b</text>" }

        it 'moves the text after the tspan' do
          expect(drawn_text).to eq [['a', 0, nil], ['x', 10, nil], ["\u0301", 17, nil], ['b', 70, nil]]
        end
      end

      context 'with lists of x and dx values reaching into a cluster that ends a tspan' do
        let(:svg) { "<text font-family=\"Open Sans\" x=\"0 100 200 300\" dx=\"0 0 50\"><tspan>ax\u0301</tspan>b</text>" }

        it 'moves the character after the tspan from its absolute position' do
          expect(drawn_text.last).to eq ['b', 350, nil]
        end
      end

      context 'with rotate and letter-spacing' do
        let(:svg) { "<text font-family=\"Open Sans\" font-kerning=\"none\" rotate=\"5\" letter-spacing=\"10\">x\u0301b</text>" }

        it 'spaces the cluster as one character' do
          expect(drawn_text).to eq [['x', 0, -5.0], ["\u0301", 7, -5.0], ['b', 20, -5.0]]
        end
      end
    end
  end

  describe 'percentage word-spacing' do
    let(:svg) { '<text font-size="20" word-spacing="50%">a b<tspan font-size="40"> c</tspan></text>' }

    it "resolves it against each element's own font-size" do
      drawn = []
      allow(prawn).to receive(:draw_text) { |text, **| drawn << [text, prawn.word_spacing] }
      process_and_render

      expect(drawn).to eq [['a b', 10.0], [' c', 20.0]]
    end
  end

  describe 'relative font-size and font-weight' do
    let(:svg) { '<text font-size="2em" font-weight="bolder">Hi</text>' }

    it 'applies them once' do
      element.process
      root = element.instance_variable_get(:@root_component)
      expect(root.computed_properties.numeric_font_size).to eq 32
      expect(root.computed_properties.font_weight).to eq '700'
    end
  end

  describe 'textLength with lengthAdjust spacing across a tspan' do
    let(:svg) { '<text textLength="100">ab<tspan>cd</tspan>e</text>' }

    it 'spaces every character evenly and ends at the text length' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:at][0], prawn.character_spacing]
        method.call(text, **opts)
      end

      process_and_render

      width = ->(text) { prawn.width_of(text, size: 16, kerning: true) }
      gap = (100 - width.call('ab') - width.call('cd') - width.call('e')) / 4
      expect(drawn.map(&:first)).to eq %w[ab cd e]
      expect(drawn.map { |_, x, _| x }).to eq [0, width.call('ab') + (2 * gap), width.call('ab') + width.call('cd') + (4 * gap)]
      expect(drawn.map(&:last)).to all(be_within(1e-9).of(gap))
      expect(drawn.last[1] + width.call('e')).to be_within(1e-9).of(100)
    end
  end

  describe 'textLength with lengthAdjust spacing and a leading dx' do
    let(:svg) { '<text dx="10" textLength="100">ab</text>' }

    it 'starts the text length after the dx' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:at][0], prawn.character_spacing]
        method.call(text, **opts)
      end

      process_and_render

      expect(drawn).to eq [['ab', 10, 100 - prawn.width_of('ab', size: 16, kerning: true)]]
    end
  end

  describe 'textLength with lengthAdjust spacing on a tspan inside another' do
    let(:svg) { '<text textLength="200">ab<tspan textLength="50">cd</tspan>ef</text>' }

    it 'fits the tspan to its own length and spreads the rest over the outer characters' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:at][0], prawn.character_spacing]
        method.call(text, **opts)
      end

      process_and_render

      width = ->(text) { prawn.width_of(text, size: 16, kerning: true) }
      inner_gap = 50 - width.call('cd')
      outer_gap = (200 - 50 - width.call('ab') - width.call('ef')) / 3
      expect(drawn.map(&:first)).to eq %w[ab cd ef]
      expect(drawn[1][1]).to be_within(1e-9).of(width.call('ab') + (2 * outer_gap))
      expect(drawn[2][1]).to be_within(1e-9).of(drawn[1][1] + 50)
      expect(drawn.map(&:last)).to eq [outer_gap, inner_gap, outer_gap]
      expect(drawn[2][1] + width.call('ef') + outer_gap).to be_within(1e-9).of(200)
    end
  end

  describe 'textLength with lengthAdjust spacingAndGlyphs and dx' do
    let(:drawn) { [] }
    let(:width) { ->(text) { prawn.width_of(text, size: 16, kerning: true) } }

    before do
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:at][0], prawn.horizontal_text_scaling]
        method.call(text, **opts)
      end
    end

    context 'with a dx between the characters' do
      let(:svg) { '<text dx="10" textLength="200" lengthAdjust="spacingAndGlyphs">ab<tspan dx="20">cd</tspan></text>' }

      it 'stretches the dx gap along with the glyphs, and starts the text length after the leading dx' do
        process_and_render

        scale = 200 / (width.call('ab') + 20 + width.call('cd'))
        expect(drawn.map(&:first)).to eq %w[ab cd]
        expect(drawn[0][1]).to eq 10
        expect(drawn[1][1]).to be_within(1e-9).of(10 + ((width.call('ab') + 20) * scale))
        expect(drawn.map(&:last)).to all(be_within(1e-9).of(scale * 100))
        expect(drawn[1][1] + (width.call('cd') * scale)).to be_within(1e-9).of(210)
      end
    end

    context 'with a negative dx' do
      let(:svg) { '<text textLength="200" lengthAdjust="spacingAndGlyphs">ab<tspan dx="-5">cd</tspan></text>' }

      it 'shrinks the overlap along with the glyphs' do
        process_and_render

        scale = 200 / (width.call('ab') - 5 + width.call('cd'))
        expect(drawn[1][1]).to be_within(1e-9).of((width.call('ab') - 5) * scale)
        expect(drawn[1][1] + (width.call('cd') * scale)).to be_within(1e-9).of(200)
      end
    end
  end

  describe 'letter-spacing' do
    let(:svg) { '<text letter-spacing="5">spaced</text>' }

    it 'calls character_spacing with the requested size' do
      allow(prawn).to receive(:font).and_call_original
      allow(prawn).to receive(:character_spacing).and_call_original
      expect(prawn).to receive(:font).with('Helvetica', style: :normal).at_least(:once).and_call_original
      expect(prawn).to receive(:character_spacing).with(5.0).at_least(:once).and_call_original
      expect(prawn).to receive(:draw_text).with(anything, hash_including(size: 16, at: anything)).and_call_original

      process_and_render
    end
  end

  describe 'word-spacing' do
    let(:svg) { '<text word-spacing="10">hello world</text>' }

    it 'calls word_spacing with the requested size' do
      allow(prawn).to receive(:word_spacing).and_call_original
      expect(prawn).to receive(:word_spacing).with(10.0).at_least(:once).and_call_original
      expect(prawn).to receive(:draw_text).with(anything, hash_including(size: 16, at: anything)).and_call_original

      process_and_render
    end

    context 'when set to normal' do
      let(:svg) { '<text word-spacing="normal">hello world</text>' }

      it 'uses default word spacing' do
        allow(prawn).to receive(:word_spacing).and_call_original
        expect(prawn).to receive(:word_spacing).with(0).at_least(:once).and_call_original
        allow(prawn).to receive(:draw_text).and_call_original

        process_and_render
      end
    end

    context 'with negative value' do
      let(:svg) { '<text word-spacing="-3">hello world test</text>' }

      it 'accepts negative values' do
        allow(prawn).to receive(:word_spacing).and_call_original
        expect(prawn).to receive(:word_spacing).with(-3.0).at_least(:once).and_call_original
        allow(prawn).to receive(:draw_text).and_call_original

        process_and_render
      end
    end

    context 'inherited by tspan' do
      let(:svg) { '<text word-spacing="8">hello <tspan>world</tspan></text>' }

      it 'inherits word-spacing to child elements' do
        allow(prawn).to receive(:word_spacing).and_call_original
        expect(prawn).to receive(:word_spacing).with(8.0).at_least(:once).and_call_original
        allow(prawn).to receive(:draw_text).and_call_original

        process_and_render
      end
    end
  end

  describe 'kerning' do
    context 'when set to auto (default)' do
      let(:svg) { '<text>kerned text</text>' }

      it 'enables font kerning' do
        allow(prawn).to receive(:width_of).and_call_original
        expect(prawn).to receive(:width_of).with('kerned text', hash_including(kerning: true)).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(kerning: true)).and_call_original

        process_and_render
      end
    end

    context 'when set to 0' do
      let(:svg) { '<text kerning="0">no kerning</text>' }

      it 'disables font kerning' do
        allow(prawn).to receive(:width_of).and_call_original
        expect(prawn).to receive(:width_of).with('no kerning', hash_including(kerning: false)).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(kerning: false)).and_call_original

        process_and_render
      end
    end

    context 'when set to a length value' do
      let(:svg) { '<text kerning="3">spaced</text>' }

      it 'disables font kerning and applies kerning as character spacing' do
        allow(prawn).to receive(:width_of).and_call_original
        allow(prawn).to receive(:character_spacing).and_call_original
        expect(prawn).to receive(:width_of).with('spaced', hash_including(kerning: false)).and_call_original
        expect(prawn).to receive(:character_spacing).with(3.0).at_least(:once).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(kerning: false)).and_call_original

        process_and_render
      end
    end

    context 'when combined with letter-spacing' do
      let(:svg) { '<text kerning="2" letter-spacing="3">combined</text>' }

      it 'adds kerning value to letter-spacing' do
        allow(prawn).to receive(:width_of).and_call_original
        allow(prawn).to receive(:character_spacing).and_call_original
        expect(prawn).to receive(:character_spacing).with(5.0).at_least(:once).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(kerning: false)).and_call_original

        process_and_render
      end
    end

    context 'inherited by tspan' do
      let(:svg) { '<text kerning="4">hello <tspan>world</tspan></text>' }

      it 'inherits kerning to child elements' do
        allow(prawn).to receive(:width_of).and_call_original
        allow(prawn).to receive(:character_spacing).and_call_original
        expect(prawn).to receive(:character_spacing).with(4.0).at_least(:once).and_call_original
        allow(prawn).to receive(:draw_text).and_call_original

        process_and_render
      end
    end

    context 'with font-kerning="none" (SVG 2)' do
      let(:svg) { '<text font-kerning="none">no kerning</text>' }

      it 'disables font kerning' do
        allow(prawn).to receive(:width_of).and_call_original
        expect(prawn).to receive(:width_of).with('no kerning', hash_including(kerning: false)).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(kerning: false)).and_call_original

        process_and_render
      end
    end

    context 'with font-kerning="normal" (SVG 2)' do
      let(:svg) { '<text font-kerning="normal">kerned</text>' }

      it 'enables font kerning' do
        allow(prawn).to receive(:width_of).and_call_original
        expect(prawn).to receive(:width_of).with('kerned', hash_including(kerning: true)).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(kerning: true)).and_call_original

        process_and_render
      end
    end

    context 'when kerning property overrides font-kerning' do
      let(:svg) { '<text kerning="2" font-kerning="normal">overridden</text>' }

      it 'uses the kerning property value' do
        allow(prawn).to receive(:width_of).and_call_original
        allow(prawn).to receive(:character_spacing).and_call_original
        expect(prawn).to receive(:character_spacing).with(2.0).at_least(:once).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(kerning: false)).and_call_original

        process_and_render
      end
    end
  end

  describe 'text-decoration' do
    describe 'underline' do
      let(:svg) { '<text text-decoration="underline">underlined</text>' }

      it 'draws an underline' do
        allow(prawn).to receive(:width_of).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(:size, :at)).and_call_original
        expect(prawn).to receive(:width_of).with('underlined', hash_including(:kerning, :size)).at_least(:once).and_call_original

        expect(prawn).to receive(:fill_rectangle).with(
          [0, be_within(1).of(598.56)], be_within(0.5).of(75), be_within(0.5).of(0.96)
        ).and_call_original

        process_and_render
      end
    end

    describe 'overline' do
      let(:svg) { '<text text-decoration="overline">overlined</text>' }

      it 'draws an overline above the text' do
        expect(prawn).to receive(:fill_rectangle).with(
          [0, be_within(2).of(616)], be_within(1).of(65), be_within(0.5).of(0.96)
        ).and_call_original

        process_and_render
      end
    end

    describe 'line-through' do
      let(:svg) { '<text text-decoration="line-through">struck</text>' }

      it 'draws a line through the text' do
        expect(prawn).to receive(:fill_rectangle).with(
          [0, be_within(2).of(605)], be_within(0.5).of(43), be_within(0.5).of(0.96)
        ).and_call_original

        process_and_render
      end
    end

    describe 'on stroked text' do
      let(:svg) { '<text fill="red" stroke="blue" text-decoration="underline">a</text>' }

      it 'fills and strokes the line like the text' do
        expect(prawn).to receive(:fill_rectangle).once.and_call_original
        expect(prawn).to receive(:stroke_rectangle).once.and_call_original

        process_and_render
      end
    end

    describe 'on unfilled stroked text' do
      let(:svg) { '<text fill="none" stroke="blue" text-decoration="underline">a</text>' }

      it 'only strokes the line' do
        expect(prawn).to receive(:stroke_rectangle).once.and_call_original
        expect(prawn).not_to receive(:fill_rectangle)

        process_and_render
      end
    end

    describe 'multiple decorations' do
      let(:svg) { '<text text-decoration="underline line-through">decorated</text>' }

      it 'draws the underline under the text and the line-through over it' do
        calls = []
        allow(prawn).to receive(:fill_rectangle) { |point, *| calls << point[1].round }
        allow(prawn).to receive(:draw_text) { |text, **| calls << text }

        process_and_render

        expect(calls).to eq [599, 'decorated', 605]
      end
    end
  end

  describe 'link' do
    let(:fake_state) do
      state = super()
      state.anchor_href = 'http://example.com'
      state
    end

    let(:svg) { '<text>a link</text>' }

    it 'marks the element to be underlined' do
      expect(prawn).to receive(:link_annotation).with(
        [0.0, 596.688, 37.344, 615.184],
        {
          A:      {
            S:    :URI,
            Type: :Action,
            URI:  'http://example.com'
          },
          Border: [0, 0, 0]
        }
      )

      process_and_render
    end
  end

  describe 'an a element inside the text' do
    let(:svg) do
      '<text>Click <a href="http://example.com" transform="translate(50)" x="200" dy="10" textLength="300">' \
        '<tspan fill="red">here</tspan></a> or <a>not</a></text>'
    end

    it 'draws its text in line, ignoring positioning and transforms, and links only the text with an href' do
      expect(prawn).not_to receive(:transformation_matrix)
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, *opts[:at].map { |n| n.round(3) }]
        method.call(text, **opts)
      end
      links = []
      allow(prawn).to receive(:link_annotation) { |rect, options| links << [rect.map { |n| n.round(3) }, options[:A][:URI]] }

      process_and_render

      expect(drawn.map(&:first)).to eq ['Click ', 'here', ' or ', 'not']
      expect(drawn.map(&:last).uniq).to eq [600.0]
      expect(drawn.map { |d| d[1] }).to eq drawn.map { |d| d[1] }.sort
      expect(drawn[1][1]).to be < 50
      expect(links).to eq [[[drawn[1][1], 596.688, drawn[2][1], 615.184], 'http://example.com']]
      expect(document.issues.map(&:message)).to eq ["Unknown attribute 'x' on <a>", "Unknown attribute 'dy' on <a>", "Unknown attribute 'textLength' on <a>"]
    end
  end

  describe 'fill/stroke modes' do
    context 'with a stroke and no fill' do
      let(:svg) { '<text stroke="red" fill="none">stroked</text>' }

      it 'calls text_rendering_mode with the requested options' do
        element.process

        calls_flat = flatten_calls(element.base_calls)
        expect(calls_flat).to include(['stroke_color', ['ff0000'], {}])

        allow(prawn).to receive(:font).and_call_original
        allow(prawn).to receive(:text_rendering_mode).and_call_original
        expect(prawn).to receive(:font).with('Helvetica', style: :normal).at_least(:once).and_call_original
        expect(prawn).to receive(:text_rendering_mode).with(:stroke).at_least(:once).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(size: 16, at: anything)).and_call_original

        element.render(prawn, renderer)
      end
    end

    context 'with a zero stroke width' do
      let(:svg) { '<text stroke="red" stroke-width="0">filled <tspan>child</tspan></text>' }

      it 'only fills' do
        element.process

        allow(prawn).to receive(:text_rendering_mode).and_call_original
        expect(prawn).to receive(:text_rendering_mode).with(:fill).at_least(:once).and_call_original
        expect(prawn).not_to receive(:text_rendering_mode).with(:fill_stroke)

        element.render(prawn, renderer)
      end
    end

    context 'with a stroke width on the text overriding an inherited zero width' do
      let(:svg) { '<text stroke="red" stroke-width="2">stroked <tspan>child</tspan></text>' }
      let(:element) { Prawn::SVG::Elements::Text.new(document, document.root, [], fake_state.tap { |state| state.stroke_width = 0 }) }

      it 'strokes the children too' do
        element.process

        allow(prawn).to receive(:text_rendering_mode).and_call_original
        expect(prawn).not_to receive(:text_rendering_mode).with(:fill)

        element.render(prawn, renderer)
      end
    end

    context 'with a fill opacity on the text and a different one on a child' do
      let(:svg) { '<text fill-opacity="0.5">half <tspan fill-opacity="1">full</tspan></text>' }

      it 'draws the child at its own opacity' do
        element.process

        allow(prawn).to receive(:transparent).and_call_original
        expect(prawn).to receive(:transparent).with(1, 1).and_call_original

        element.render(prawn, renderer)
      end
    end

    context 'with a mixture of everything' do
      let(:svg) do
        '<text stroke="red" fill="none">stroked <tspan fill="black">both</tspan><tspan stroke="none">neither</tspan></text>'
      end

      it 'calls text_rendering_mode with the requested options' do
        element.process

        calls_flat = flatten_calls(element.base_calls)
        expect(calls_flat).to include(['stroke_color', ['ff0000'], {}])

        allow(prawn).to receive(:text_rendering_mode).and_call_original
        expect(prawn).to receive(:text_rendering_mode).with(:stroke).at_least(:once).and_call_original
        expect(prawn).to receive(:text_rendering_mode).with(:fill_stroke).at_least(:once).and_call_original
        expect(prawn).to receive(:text_rendering_mode).with(:invisible).at_least(:once).and_call_original
        allow(prawn).to receive(:draw_text).and_call_original
        expect(prawn).to receive(:save_graphics_state).at_least(:once).and_call_original
        expect(prawn).to receive(:restore_graphics_state).at_least(:once).and_call_original

        element.render(prawn, renderer)
      end
    end
  end

  describe 'font finding' do
    context 'with a font that exists' do
      let(:svg) { '<text font-family="monospace">hello</text>' }

      it 'finds the font and uses it' do
        allow(prawn).to receive(:font).and_call_original
        expect(prawn).to receive(:font).with('Courier', style: :normal).at_least(:once).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(size: 16, at: anything)).and_call_original

        process_and_render
      end
    end

    context "with a font that doesn't exist" do
      let(:svg) { '<text font-family="does not exist">hello</text>' }

      it 'uses the fallback font' do
        allow(prawn).to receive(:font).and_call_original
        expect(prawn).to receive(:font).with('Times-Roman', style: :normal).at_least(:once).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(size: 16, at: anything)).and_call_original

        process_and_render
      end

      context 'when there is no fallback font' do
        before { document.font_registry.installed_fonts.delete('Times-Roman') }

        it "doesn't call the font method and logs a warning" do
          process_and_render

          expect(document.warnings.first).to include 'is not a known font'
        end
      end
    end
  end

  describe 'fallback fonts' do
    before do
      ttf = File.expand_path('../../../sample_ttf/OpenSans-SemiboldItalic.ttf', __dir__)
      prawn.font_families.update('Open Sans' => { normal: ttf })
    end

    let(:document) do
      Prawn::SVG::Document.new(svg, [800, 600], {}, font_registry: Prawn::SVG::FontRegistry.new(prawn.font_families))
    end

    context 'when text contains characters unsupported by the primary built-in font' do
      let(:svg) { "<text font-family=\"sans-serif, 'Open Sans'\">Hello \u0167</text>" }

      it 'uses the fallback font for unsupported characters' do
        drawn = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          drawn << [text, prawn.font.family]
          method.call(text, **opts)
        end

        process_and_render

        expect(drawn).to include(['Hello ', 'Helvetica'])
        expect(drawn).to include(["\u0167", 'Open Sans'])
      end
    end

    context 'with letter-spacing' do
      let(:svg) { "<text font-family=\"sans-serif, 'Open Sans'\" letter-spacing=\"10\">ab\u0167</text>" }

      it 'starts each run after the spacing following the previous run' do
        drawn = []
        allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }

        process_and_render

        ab_width = prawn.font('Helvetica').compute_width_of('ab', size: 16, kerning: true)
        expect(drawn).to eq [['ab', 0], ["\u0167", ab_width + 20]]
      end
    end

    context 'with letter-spacing and a combining character' do
      let(:svg) { "<text font-family=\"'Open Sans'\" x=\"100\" text-anchor=\"end\" letter-spacing=\"10\">x\u0301b</text>" }

      # The mark has no width, and Open Sans draws U+0301 with its centre 2.49609375 left of the pen at 16px.
      it 'spaces each grapheme cluster once and centres the mark over its base' do
        drawn = []
        allow(prawn).to receive(:width_of) { |text, **| text.delete("\u0301").length * 10.0 }
        allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }

        process_and_render

        expect(drawn).to eq [['x', 60.0], ["\u0301", 67.49609375], ['b', 80.0]]
      end
    end

    context 'with a combining character the font lacks' do
      let(:svg) { "<text font-family=\"'Open Sans'\">x\u0302b</text>" }

      it "draws it in line rather than centring the font's missing glyph box over the base" do
        drawn = []
        allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
        allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }

        process_and_render

        expect(drawn).to eq [['x', 0], ["\u0302", 10.0], ['b', 20.0]]
      end
    end

    context 'with a combining character in a font without TrueType outlines' do
      let(:svg) { "<text font-family=\"'Open Sans'\">x\u0301b</text>" }

      it 'draws it in line' do
        allow_any_instance_of(TTFunk::Table::Glyf).to receive(:exists?).and_return(false)
        drawn = []
        allow(prawn).to receive(:width_of) { |text, **| text.length * 10.0 }
        allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }

        process_and_render

        expect(drawn).to eq [['x', 0], ["\u0301", 10.0], ['b', 20.0]]
      end
    end

    context 'with lengthAdjust spacingAndGlyphs and a combining character' do
      let(:svg) { "<text font-family=\"'Open Sans'\" textLength=\"60\" lengthAdjust=\"spacingAndGlyphs\">x\u0301b</text>" }

      it 'scales the advance between the drawn pieces' do
        drawn = []
        allow(prawn).to receive(:width_of) { |text, **| text.delete("\u0301").length * 10.0 }
        allow(prawn).to receive(:draw_text) { |text, at:, **| drawn << [text, at[0]] }

        process_and_render

        expect(drawn).to eq [['x', 0], ["\u0301", 7.49609375 * 3], ['b', 30.0]]
      end
    end

    context "when a fallback font family's normal font is unusable" do
      let(:broken_font) do
        Tempfile.new(['broken', '.ttf']).tap do |file|
          file.write('not a font')
          file.close
        end
      end
      let(:svg) { "<text font-family=\"sans-serif, Mixed, 'Open Sans'\">Hello \u0167</text>" }

      before do
        prawn.font_families.update('Mixed' => { normal: broken_font.path, bold: prawn.font_families['Open Sans'][:normal] })
      end

      after { broken_font.unlink }

      it 'skips that family' do
        drawn = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          drawn << [text, prawn.font.family]
          method.call(text, **opts)
        end

        process_and_render

        expect(drawn).to include(["\u0167", 'Open Sans'])
      end
    end
  end

  describe 'characters a built-in font cannot encode' do
    let(:pdf) { Prawn::Document.new }
    let(:message) { "text contains characters that the built-in font 'Courier' can't draw; use a TTF font" }

    def drawn_text(svg)
      drawn = []
      allow(pdf).to(receive(:draw_text).and_wrap_original { |method, text, **opts| (drawn << text) && method.call(text, **opts) })
      [pdf.svg(svg)[:issues], drawn]
    end

    it 'replaces them and reports an issue' do
      issues, drawn = drawn_text(%(<svg xmlns="http://www.w3.org/2000/svg"><text font-family="Courier" y="10">a\u6f22b</text></svg>))

      expect(issues).to eq [Prawn::SVG::Issue.new(category: :unsupported, message: message)]
      expect(drawn).to eq ['a?b']
    end

    it 'replaces them on a text path, drawing others with the fallback font' do
      pdf.font_families.update('Open Sans' => { normal: File.expand_path('../../../sample_ttf/OpenSans-SemiboldItalic.ttf', __dir__) })
      svg = <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg"><path id="p" d="M0 10 H500"/>
          <text font-family="Courier, 'Open Sans'"><textPath href="#p">a\u0167\u6f22</textPath></text>
        </svg>
      SVG

      issues, drawn = drawn_text(svg)

      expect(issues).to eq [Prawn::SVG::Issue.new(category: :unsupported, message: message)]
      expect(drawn).to eq ['a', "\u0167", '?']
    end
  end

  describe '<tref>' do
    let(:svg) { '<svg xmlns:xlink="http://www.w3.org/1999/xlink"><defs><text id="ref" fill="green">my reference text</text></defs><text x="10"><tref xlink:href="#ref" fill="red" /></text></svg>' }
    let(:element) { Prawn::SVG::Elements::Root.new(document, document.root, [], fake_state) }

    it 'references the text' do
      element.process

      expect(element.calls.any? { |call| call[0] == 'svg:render' }).to be true
    end
  end

  describe '<tref> to a missing id' do
    let(:svg) { '<svg xmlns="http://www.w3.org/2000/svg"><text>a<tref href="#missing"/></text></svg>' }

    it 'renders nothing for the tref and reports an issue' do
      expect(prawn.svg(svg)[:issues]).to eq [Prawn::SVG::Issue.new(category: :invalid, message: "tref tag references '#missing' which could not be resolved")]
    end
  end

  describe '<tref> to character data in markup' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <text id="ref">a<tspan>b<title>t</title></tspan><tref href="#ref"/></text>
        </svg>
      SVG
    end

    it 'renders the character data, without following trefs' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      prawn.svg(svg)

      expect(drawn.join).to eq 'abab'
    end
  end

  describe '<tref> to a later element that is not a <text>' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg">
          <text><tref href="#later"/></text>
          <defs><g id="later">Hello<desc>d</desc></g></defs>
        </svg>
      SVG
    end

    it 'renders its character data' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      prawn.svg(svg)

      expect(drawn.join).to eq 'Hello'
    end
  end

  describe 'tspans nested too deeply' do
    let(:svg) do
      %(<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
        <text id="t">#{'<tspan>' * 8}x#{'</tspan>' * 8}</text><use xlink:href="#t"/></svg>)
    end

    it 'skips the deepest and reports an issue' do
      stub_const('Prawn::SVG::Document::MAX_ELEMENT_DEPTH', 10)
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << text
        method.call(text, **opts)
      end

      expect(prawn.svg(svg)[:warnings]).to eq ['elements are nested too deeply']
      expect(drawn).to eq ['x']
    end
  end

  describe 'dx and dy attributes' do
    let(:svg) { '<text x="10 20" dx="30 50 80" dy="2">Hi there, this is a good test</text>' }

    it 'correctly calculates the positions of the text' do
      expect(prawn).to receive(:draw_text).with(anything, hash_including(at: [40.0, anything])).and_call_original # 10 + 30
      expect(prawn).to receive(:draw_text).with(anything, hash_including(at: [70.0, anything])).and_call_original # 20 + 50
      allow(prawn).to receive(:draw_text).and_call_original

      process_and_render
    end
  end

  describe 'rotate attribute' do
    let(:svg) { '<text rotate="10 20 30 40 50 60 70 80 90 100">Hi <tspan rotate="0">this</tspan> ok!</text>' }

    it 'correctly processes rotated text' do
      drawn = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        drawn << [text, opts[:rotate]]
        method.call(text, **opts)
      end

      process_and_render

      expect(drawn).to include(['H', -10.0])
      expect(drawn).to include(['i', -20.0])
      expect(drawn).to include([' ', -30.0])
      expect(drawn).to include(['o', -90.0])
      expect(drawn).to include(['k', -100.0])
      this_entry = drawn.find { |text, _| text == 'this' }
      expect(this_entry[1]).to be_nil
    end
  end

  describe "when there's a comment inside the text element" do
    let(:svg) { '<text>Hi <!-- comment --> there</text>' }

    it 'ignores the comment' do
      expect(renderer).to receive(:render_calls).with(prawn, anything).and_call_original
      expect(prawn).to receive(:width_of).at_least(:once).and_call_original

      process_and_render
    end
  end

  describe 'baseline-shift' do
    let(:svg) do
      <<~SVG
        <text font-size="20">Normal<tspan baseline-shift="super">super</tspan>after</text>
      SVG
    end

    it 'shifts superscript text upward' do
      positions = []
      allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
        positions << [text, opts[:at]]
        method.call(text, **opts)
      end

      process_and_render

      normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
      super_y = positions.find { |t, _| t == 'super' }[1][1]
      after_y = positions.find { |t, _| t == 'after' }[1][1]

      expect(super_y).to be > normal_y
      expect(after_y).to eq normal_y
    end

    context 'with sub' do
      let(:svg) do
        <<~SVG
          <text font-size="20">Normal<tspan baseline-shift="sub">sub</tspan>after</text>
        SVG
      end

      it 'shifts subscript text downward' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        sub_y = positions.find { |t, _| t == 'sub' }[1][1]
        after_y = positions.find { |t, _| t == 'after' }[1][1]

        expect(sub_y).to be < normal_y
        expect(after_y).to eq normal_y
      end
    end

    context 'with a percentage value' do
      let(:svg) do
        <<~SVG
          <text font-size="20">Normal<tspan baseline-shift="50%" font-size="10">shifted</tspan>after</text>
        SVG
      end

      it "shifts text by the percentage of the element's own font size" do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        shifted_y = positions.find { |t, _| t == 'shifted' }[1][1]

        expect(shifted_y - normal_y).to be_within(0.01).of(5.0)
      end
    end

    context 'with a negative length value' do
      let(:svg) do
        <<~SVG
          <text font-size="20">Normal<tspan baseline-shift="-5px">shifted</tspan>after</text>
        SVG
      end

      it 'shifts text down by the specified amount' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        shifted_y = positions.find { |t, _| t == 'shifted' }[1][1]

        expect(shifted_y - normal_y).to be_within(0.01).of(-5.0)
      end
    end

    context 'with nested baseline-shifts' do
      let(:svg) do
        <<~SVG
          <text font-size="20">Normal<tspan baseline-shift="super"><tspan baseline-shift="super">double</tspan></tspan>after</text>
        SVG
      end

      it 'accumulates shifts' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        double_y = positions.find { |t, _| t == 'double' }[1][1]

        # Both tspans inherit 20px font-size; shift = ascender_ratio * 20 / 1.2 each
        single_shift = (prawn.font.ascender / prawn.font_size) * 20 / 1.2
        expect(double_y - normal_y).to be_within(0.1).of(single_shift * 2)
      end
    end
  end

  describe 'alignment-baseline' do
    context 'with middle value on a tspan' do
      let(:svg) { '<text font-size="20">Normal<tspan alignment-baseline="middle">mid</tspan>after</text>' }

      it 'shifts text when alignment-baseline is set' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        mid_y = positions.find { |t, _| t == 'mid' }[1][1]
        after_y = positions.find { |t, _| t == 'after' }[1][1]

        expect(mid_y).to be < normal_y
        expect(after_y).to eq normal_y
      end
    end

    context 'with auto value' do
      let(:svg) { '<text font-size="20">Normal<tspan alignment-baseline="auto">same</tspan></text>' }

      it 'does not shift text' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        same_y = positions.find { |t, _| t == 'same' }[1][1]

        expect(same_y).to eq normal_y
      end
    end

    context 'when overriding dominant-baseline' do
      let(:svg) { '<text font-size="20" dominant-baseline="hanging">Hanging<tspan alignment-baseline="alphabetic">alpha</tspan></text>' }

      it 'uses alignment-baseline instead of inherited dominant-baseline' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        hanging_y = positions.find { |t, _| t == 'Hanging' }[1][1]
        alpha_y = positions.find { |t, _| t == 'alpha' }[1][1]

        expect(alpha_y).to be > hanging_y
      end
    end

    context 'with hanging value' do
      let(:svg) { '<text font-size="20">Normal<tspan alignment-baseline="hanging">hang</tspan></text>' }

      it 'shifts text entirely below the baseline' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        hang_y = positions.find { |t, _| t == 'hang' }[1][1]

        # hanging shifts down by the full ascender (same as text-before-edge)
        expect(hang_y).to be < normal_y
        ascender_shift = (prawn.font.ascender / prawn.font_size) * 20
        expect(normal_y - hang_y).to be_within(0.01).of(ascender_shift)
      end
    end

    context 'with mathematical value' do
      let(:svg) { '<text font-size="20">Normal<tspan alignment-baseline="mathematical">math</tspan></text>' }

      it 'shifts text down by half the em box height' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        math_y = positions.find { |t, _| t == 'math' }[1][1]

        # mathematical = (ascender + descender) / 2
        expected_shift = ((prawn.font.ascender + prawn.font.descender) / prawn.font_size) * 20 / 2.0
        expect(normal_y - math_y).to be_within(0.01).of(expected_shift)
      end
    end

    context 'with ideographic value' do
      let(:svg) { '<text font-size="20">Normal<tspan alignment-baseline="ideographic">ideo</tspan></text>' }

      it 'shifts text up so all glyphs are above the baseline' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        normal_y = positions.find { |t, _| t == 'Normal' }[1][1]
        ideo_y = positions.find { |t, _| t == 'ideo' }[1][1]

        # ideographic shifts up by descender amount
        expect(ideo_y).to be > normal_y
      end
    end

    context 'when not inherited by child elements' do
      let(:svg) { '<text font-size="20"><tspan alignment-baseline="middle">parent<tspan>child</tspan></tspan></text>' }

      it 'does not apply to nested children' do
        positions = []
        allow(prawn).to receive(:draw_text).and_wrap_original do |method, text, **opts|
          positions << [text, opts[:at]]
          method.call(text, **opts)
        end

        process_and_render

        parent_y = positions.find { |t, _| t == 'parent' }[1][1]
        child_y = positions.find { |t, _| t == 'child' }[1][1]

        expect(child_y).to_not eq parent_y
      end
    end
  end

  describe 'writing-mode' do
    context 'with vertical-rl' do
      let(:svg) { '<text writing-mode="vertical-rl" x="50" y="100">Vertical</text>' }

      it 'rotates the text 90 degrees clockwise around the text origin' do
        expect(prawn).to receive(:rotate).with(-90, origin: [50.0, 500.0]).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(:at)).and_call_original

        process_and_render
      end
    end

    context 'with vertical-lr' do
      let(:svg) { '<text writing-mode="vertical-lr" x="50" y="100">Vertical</text>' }

      it 'rotates the text 90 degrees clockwise' do
        expect(prawn).to receive(:rotate).with(-90, origin: [50.0, 500.0]).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(:at)).and_call_original

        process_and_render
      end
    end

    context 'with the SVG 1.1 value tb-rl' do
      let(:svg) { '<text writing-mode="tb-rl" x="50" y="100">Vertical</text>' }

      it 'rotates the text 90 degrees clockwise' do
        expect(prawn).to receive(:rotate).with(-90, origin: [50.0, 500.0]).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(:at)).and_call_original

        process_and_render
      end
    end

    context 'with horizontal-tb (default)' do
      let(:svg) { '<text x="50" y="100">Horizontal</text>' }

      it 'does not rotate the text' do
        expect(prawn).not_to receive(:rotate)
        expect(prawn).to receive(:draw_text).with(anything, hash_including(:at)).and_call_original

        process_and_render
      end
    end

    context 'inherited from parent' do
      let(:svg) { '<g writing-mode="vertical-rl"><text x="50" y="100">Inherited</text></g>' }
      let(:element) { Prawn::SVG::Elements::Container.new(document, document.root, [], fake_state) }

      it 'inherits writing-mode and rotates the text' do
        element.process

        expect(prawn).to receive(:rotate).with(-90, origin: [50.0, 500.0]).and_call_original
        expect(prawn).to receive(:draw_text).with(anything, hash_including(:at)).and_call_original

        renderer.render_calls(prawn, element.calls)
      end
    end
  end

  describe 'when a use element references a tspan element' do
    let(:svg) do
      <<~SVG
        <svg>
          <defs>
            <text>
              <tspan id="tspan-element">Referenced text</tspan>
            </text>
          </defs>
          <use href="#tspan-element"/>
        </svg>
      SVG
    end
    let(:element) { Prawn::SVG::Elements::Root.new(document, document.root, [], fake_state) }

    it 'emits a warning that tspan cannot be used' do
      element.process
      expect(document.warnings).to include('attempted to <use> a component inside a text element, this is not supported')
    end
  end

  describe 'when a use element references a text element' do
    let(:svg) do
      <<~SVG
        <svg>
          <defs>
            <text id="text-element"><tspan>Referenced text</tspan></text>
          </defs>
          <use href="#text-element"/>
        </svg>
      SVG
    end
    let(:element) { Prawn::SVG::Elements::Root.new(document, document.root, [], fake_state) }

    it 'processes the referenced text element' do
      element.process
      expect(document.warnings).to eq []
      expect(flatten_calls(element.base_calls).map(&:first)).to include 'svg:render'
    end
  end

  describe 'a SkipElementError' do
    let(:pdf) { Prawn::Document.new }
    let(:svg) { '<svg xmlns="http://www.w3.org/2000/svg"><text y="10">Hi</text></svg>' }
    let(:error) { Prawn::SVG::Elements::Base::SkipElementError.new('bad text', :invalid) }

    it 'skips the element when raised while parsing' do
      allow_any_instance_of(Prawn::SVG::Elements::Text).to receive(:parse).and_raise(error)
      expect(pdf).not_to receive(:draw_text)
      expect(pdf.svg(svg)[:issues]).to eq [Prawn::SVG::Issue.new(category: :invalid, message: 'bad text')]
    end

    it 'is reported when raised while rendering' do
      allow_any_instance_of(Prawn::SVG::Elements::Text).to receive(:render).and_raise(error)
      expect(pdf.svg(svg)[:issues]).to eq [Prawn::SVG::Issue.new(category: :invalid, message: 'bad text')]
    end
  end
end
