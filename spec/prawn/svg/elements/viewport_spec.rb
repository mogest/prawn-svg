require 'spec_helper'

describe Prawn::SVG::Elements::Viewport do
  let(:document) { Prawn::SVG::Document.new(svg, [800, 600], {}) }
  let(:element) { Prawn::SVG::Elements::Root.new(document, document.root, []) }

  [
    '<svg viewBox="0 0 0 10"><rect width="5" height="5"/></svg>',
    '<svg width="0"><circle r="10%"/></svg>',
    '<symbol id="s"><rect width="5" height="5"/></symbol><use href="#s" width="0"/>'
  ].each do |content|
    context "with zero size: #{content}" do
      let(:svg) { %(<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">#{content}</svg>) }

      it 'renders nothing' do
        element.process
        expect(flatten_calls(element.base_calls).map(&:first)).not_to include('rectangle', 'move_to', 'curve_to')
        expect(document.issues).to be_empty
      end
    end
  end

  ['width="-10"', 'viewBox="0 0 -1 5"'].each do |size|
    context "with a negative size: #{size}" do
      let(:svg) { %(<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><svg #{size}><rect width="5" height="5"/></svg></svg>) }

      it 'reports it once and renders nothing' do
        element.process
        expect(flatten_calls(element.base_calls).map(&:first)).not_to include('rectangle')
        expect(document.issues).to eq [Prawn::SVG::Issue.new(category: :invalid, message: 'Invalid attributes on tag svg; skipping tag')]
      end
    end
  end

  describe 'sizing without a width or height' do
    let(:content_box) { 'viewBox="0 0 10 10"><rect width="10" height="10"/>' }
    let(:svg) { %(<svg xmlns="http://www.w3.org/2000/svg" width="#{outer[0]}" height="#{outer[1]}">#{content}</svg>) }
    let(:calls) { flatten_calls(element.base_calls) }

    before { element.process }

    # Expected values are from Chrome: the viewport size, and where the 10x10 rect lands and its size.
    [
      ['a symbol with its own size', [200, 100], '<symbol id="s" width="50" height="50" %s</symbol><use href="#s"/>', [50, 50], [0, 0, 50]],
      ['a symbol with its own size, overridden by a use width', [200, 100], '<symbol id="s" width="50" height="50" %s</symbol><use href="#s" width="80"/>', [80, 50], [15, 0, 50]],
      ['a symbol without a size', [200, 100], '<symbol id="s" %s</symbol><use href="#s"/>', [200, 100], [50, 0, 100]],
      ['an inline svg in a wide viewport', [200, 100], '<svg %s</svg>', [200, 100], [50, 0, 100]],
      ['an inline svg in a tall viewport', [100, 200], '<svg %s</svg>', [100, 200], [0, 50, 100]],
      ['a used svg with only a use width', [200, 100], '<defs><svg id="s" %s</svg></defs><use href="#s" width="30"/>', [30, 100], [0, 35, 30]],
      ['a used svg with only a use width in a taller viewport', [200, 300], '<defs><svg id="s" %s</svg></defs><use href="#s" width="30"/>', [30, 300], [0, 135, 30]],
      ['an inline svg with an empty width', [200, 100], '<svg width="" %s</svg>', [200, 100], [50, 0, 100]],
      ['an inline svg with an invalid width', [200, 100], '<svg width="abc" %s</svg>', [200, 100], [50, 0, 100]],
      ['an inline svg with an invalid height', [100, 200], '<svg height="abc" %s</svg>', [100, 200], [0, 50, 100]],
      ['a symbol with an invalid width and a use width', [200, 100], '<symbol id="s" width="abc" height="50" %s</symbol><use href="#s" width="80"/>', [80, 50], [15, 0, 50]],
      ['a symbol with its own size and an invalid use width', [200, 100], '<symbol id="s" width="50" height="50" %s</symbol><use href="#s" width="abc"/>', [50, 50], [0, 0, 50]]
    ].each do |description, outer_size, markup, viewport, (x, y, size)|
      context description do
        let(:outer) { outer_size }
        let(:content) { format(markup, content_box) }

        it 'sizes and places the content as a browser does' do
          scale = size / 10.0
          expect(calls).to include(
            ['rectangle', [[0, outer[1]], *viewport], {}],
            ['transformation_matrix', [scale, 0, 0, scale, 0, 0], {}],
            ['transformation_matrix', [1, 0, 0, 1, x / scale, -y / scale], {}]
          )
        end
      end
    end
  end
end
