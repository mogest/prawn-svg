require 'spec_helper'

describe Prawn::SVG::Elements::Use do
  let(:document) { Prawn::SVG::Document.new(svg, [800, 600], options) }
  let(:element) { Prawn::SVG::Elements::Root.new(document, document.root, []) }
  let(:options) { {} }
  let(:flattened_calls) { flatten_calls(element.base_calls) }

  describe 'local references' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs>
            <rect id="r1" width="50" height="50" fill="red"/>
          </defs>
          <use xlink:href="#r1" x="10" y="10"/>
        </svg>
      SVG
    end

    before { element.process }

    it 'renders the referenced element' do
      expect(flattened_calls).to include ['fill_color', ['ff0000'], {}]
    end

    it 'applies the x/y translation' do
      expect(flattened_calls).to include ['translate', [10.0, -10.0], {}]
    end
  end

  describe 'local reference to symbol' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs>
            <symbol id="s1" viewBox="0 0 100 100">
              <rect width="100" height="100" fill="blue"/>
            </symbol>
          </defs>
          <use xlink:href="#s1" width="50" height="50"/>
        </svg>
      SVG
    end

    before { element.process }

    it 'renders the symbol as a viewport' do
      expect(flattened_calls).to include ['fill_color', ['0000ff'], {}]
    end
  end

  describe 'local reference to symbol with an unusable width' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs>
            <symbol id="s1" viewBox="0 0 100 100">
              <rect width="100" height="100" fill="blue"/>
            </symbol>
          </defs>
          <use xlink:href="#s1" width="2no" height="50"/>
        </svg>
      SVG
    end

    before { element.process }

    it 'reports the width once, and renders the symbol at full width' do
      expect(document.warnings).to eq ["Invalid value '2no' for attribute 'width' on <use>"]
      expect(flattened_calls).to include ['fill_color', ['0000ff'], {}]
    end
  end

  describe 'local reference to svg' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs>
            <svg id="s1" width="50" height="50" viewBox="0 0 10 10">
              <rect width="10" height="10"/>
            </svg>
          </defs>
          #{uses}
        </svg>
      SVG
    end

    before { element.process }

    context 'without a width or height on the use' do
      let(:uses) { '<use xlink:href="#s1"/>' }

      it "keeps the svg's own size" do
        expect(flattened_calls).to include ['rectangle', [[0, 200.0], 50.0, 50.0], {}]
      end
    end

    context 'with a width and height on the use' do
      let(:uses) { '<use xlink:href="#s1" width="80" height="80"/>' }

      it "overrides the svg's size" do
        expect(flattened_calls).to include ['rectangle', [[0, 200.0], 80.0, 80.0], {}]
      end
    end

    context 'with only a width on the use' do
      let(:uses) { '<use xlink:href="#s1" width="80"/>' }

      it "overrides only the svg's width" do
        expect(flattened_calls).to include ['rectangle', [[0, 200.0], 80.0, 50.0], {}]
      end
    end

    context 'used twice, first with a width and height' do
      let(:uses) { '<use xlink:href="#s1" width="80" height="80"/><use xlink:href="#s1"/>' }

      it "doesn't carry the first use's size over to the second" do
        expect(flattened_calls).to include ['rectangle', [[0, 200.0], 80.0, 80.0], {}]
        expect(flattened_calls).to include ['rectangle', [[0, 200.0], 50.0, 50.0], {}]
      end
    end
  end

  describe 'forward reference to svg with a width and height on the use' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <use xlink:href="#s1" width="80" height="80"/>
          <svg id="s1" width="50" height="50" viewBox="0 0 10 10">
            <rect width="10" height="10"/>
          </svg>
        </svg>
      SVG
    end

    before { element.process }

    it 'renders the svg itself at its own size' do
      expect(flattened_calls).to include ['rectangle', [[0, 200.0], 80.0, 80.0], {}]
      expect(flattened_calls).to include ['rectangle', [[0, 200.0], 50.0, 50.0], {}]
    end
  end

  describe 'local reference to symbol without a width or height' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="100" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <defs>
            <symbol id="s1" width="50" height="50" viewBox="0 0 10 10" overflow="hidden">
              <rect width="10" height="10"/>
            </symbol>
          </defs>
          <use xlink:href="#s1"/>
        </svg>
      SVG
    end

    before { element.process }

    it 'sizes the symbol to 100% of the viewport' do
      expect(flattened_calls).to include ['rectangle', [[0, 100.0], 200.0, 100.0], {}]
    end
  end

  describe 'missing local reference' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
          <use xlink:href="#nonexistent"/>
        </svg>
      SVG
    end

    before { element.process }

    it 'emits a warning' do
      expect(document.warnings.any? { |w| w.include?('nonexistent') }).to be true
    end
  end

  describe 'missing href' do
    let(:svg) do
      <<~SVG
        <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg">
          <use/>
        </svg>
      SVG
    end

    before { element.process }

    it 'emits a warning about missing href' do
      expect(document.warnings).to include 'use tag must have an href or xlink:href'
    end
  end

  describe 'external references' do
    let(:external_svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
          <style>
            .external-styled { fill: green; }
          </style>
          <defs>
            <rect id="ext-rect" class="external-styled" width="80" height="80"/>
            <symbol id="ext-symbol" viewBox="0 0 100 100">
              <circle cx="50" cy="50" r="40" fill="blue"/>
            </symbol>
          </defs>
          <g id="ext-group">
            <rect width="30" height="30" fill="orange"/>
            <circle cx="50" cy="50" r="20" fill="purple"/>
          </g>
        </svg>
      SVG
    end

    describe 'referencing an element from an external SVG' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <use xlink:href="http://use-test.invalid/icons.svg#ext-rect"/>
          </svg>
        SVG
      end

      before do
        document.url_loader.cache['http://use-test.invalid/icons.svg'] = external_svg
        element.process
      end

      it 'renders the external element' do
        expect(document.warnings).to be_empty
        expect(flattened_calls.any? { |c| c[0] == 'rectangle' }).to be true
      end

      it 'applies CSS styles from the external document' do
        expect(flattened_calls).to include ['fill_color', ['008000'], {}]
      end
    end

    describe 'referencing a symbol from an external SVG' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <use xlink:href="http://use-test.invalid/icons.svg#ext-symbol" width="80" height="80"/>
          </svg>
        SVG
      end

      before do
        document.url_loader.cache['http://use-test.invalid/icons.svg'] = external_svg
        element.process
      end

      it 'renders the external symbol as a viewport' do
        expect(document.warnings).to be_empty
        expect(flattened_calls.any? { |c| c[0] == 'circle' }).to be true
      end
    end

    describe 'referencing a group from an external SVG' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <use xlink:href="http://use-test.invalid/icons.svg#ext-group" x="20" y="20"/>
          </svg>
        SVG
      end

      before do
        document.url_loader.cache['http://use-test.invalid/icons.svg'] = external_svg
        element.process
      end

      it 'renders all children of the external group' do
        expect(document.warnings).to be_empty
        expect(flattened_calls.any? { |c| c[0] == 'rectangle' }).to be true
        expect(flattened_calls.any? { |c| c[0] == 'circle' }).to be true
      end

      it 'applies the x/y translation' do
        expect(flattened_calls).to include ['translate', [20.0, -20.0], {}]
      end
    end

    describe 'external href without fragment identifier' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <use xlink:href="http://use-test.invalid/icons.svg"/>
          </svg>
        SVG
      end

      before do
        document.url_loader.cache['http://use-test.invalid/icons.svg'] = external_svg
        element.process
      end

      it 'emits a warning about missing fragment' do
        expect(document.warnings.any? { |w| w.include?('fragment') }).to be true
      end
    end

    describe 'external href with nonexistent element ID' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <use xlink:href="http://use-test.invalid/icons.svg#nonexistent"/>
          </svg>
        SVG
      end

      before do
        document.url_loader.cache['http://use-test.invalid/icons.svg'] = external_svg
        element.process
      end

      it 'emits a warning' do
        expect(document.warnings.any? { |w| w.include?('nonexistent') }).to be true
      end
    end

    ['a[', 'a]', 'a"b'].each do |id|
      describe "external href with element ID #{id}" do
        let(:svg) do
          <<~SVG
            <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
              <use xlink:href="http://use-test.invalid/icons.svg##{id.encode(xml: :attr)[1...-1]}"/>
            </svg>
          SVG
        end

        before do
          document.url_loader.cache['http://use-test.invalid/icons.svg'] =
            %(<svg xmlns="http://www.w3.org/2000/svg"><rect id=#{id.encode(xml: :attr)} width="5" height="5"/></svg>)
          element.process
        end

        it 'renders the external element' do
          expect(document.warnings).to be_empty
          expect(flattened_calls.any? { |c| c[0] == 'rectangle' }).to be true
        end
      end
    end

    describe 'external href with unreachable URL' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <use xlink:href="http://use-test.invalid/missing.svg#something"/>
          </svg>
        SVG
      end

      before { element.process }

      it 'emits a warning about load failure' do
        expect(document.warnings.any? { |w| w.include?('could not load') }).to be true
      end
    end

    describe 'caching external SVG documents' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
            <use xlink:href="http://use-test.invalid/icons.svg#ext-rect" x="0" y="0"/>
            <use xlink:href="http://use-test.invalid/icons.svg#ext-group" x="100" y="0"/>
          </svg>
        SVG
      end

      before do
        document.url_loader.cache['http://use-test.invalid/icons.svg'] = external_svg
        element.process
      end

      it 'caches the parsed external document' do
        expect(document.external_svg_cache).to have_key('http://use-test.invalid/icons.svg')
      end

      it 'renders both elements without errors' do
        expect(document.warnings).to be_empty
        expect(flattened_calls.select { |c| c[0] == 'rectangle' }.length).to be >= 2
      end
    end

    describe 'using href attribute instead of xlink:href' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200" xmlns="http://www.w3.org/2000/svg">
            <use href="http://use-test.invalid/icons.svg#ext-rect"/>
          </svg>
        SVG
      end

      before do
        document.url_loader.cache['http://use-test.invalid/icons.svg'] = external_svg
        element.process
      end

      it 'renders the external element' do
        expect(document.warnings).to be_empty
        expect(flattened_calls.any? { |c| c[0] == 'rectangle' }).to be true
      end
    end
  end

  describe 'recursive references' do
    it 'stops a local reference to itself' do
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><g id="x"><rect width="1" height="1"/><use href="#x"/></g></svg>)
      result = Prawn::Document.new.svg(svg)

      expect(result[:issues].map(&:category)).to eq [:invalid]
      expect(result[:warnings]).to eq ["use tag references '#x', which contains it"]
    end

    it 'stops a reference to an element that contains a use tag that led to it' do
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><defs><g id="a"><use href="#b"/></g><g id="b"><use href="#a"/></g></defs><use href="#a"/></svg>)

      expect(Prawn::Document.new.svg(svg)[:warnings]).to contain_exactly("use tag references '#a', which contains it", "use tag references '#b', which contains it")
    end

    it 'stops use tags referencing each other' do
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><use id="a" href="#b"/><use id="b" href="#a"/></svg>)

      expect(Prawn::Document.new.svg(svg)[:warnings]).to contain_exactly("use tag references '#a', which contains it", "use tag references '#b', which contains it")
    end

    it 'follows a long chain of references that does not loop' do
      groups = (0...60).map { |n| %(<g id="g#{n}"><use href="#g#{n + 1}"/></g>) }.join
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><defs>#{groups}<rect id="g60" width="1" height="1"/></defs><use href="#g0"/></svg>)
      pdf = Prawn::Document.new

      expect(pdf.svg(svg)[:warnings]).to be_empty
      expect(pdf.render.scan(/\bre\b/).length).to eq 1
    end

    it 'stops external SVGs referencing each other' do
      requested = []
      web = {
        'https://use.test/a.svg' => %(<svg xmlns="http://www.w3.org/2000/svg"><g id="x"><use href="b.svg#x"/></g></svg>),
        'https://use.test/b.svg' => %(<svg xmlns="http://www.w3.org/2000/svg"><g id="x"><use href="a.svg#x"/></g></svg>)
      }
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><use href="https://use.test/a.svg#x"/></svg>)

      result = Prawn::Document.new.svg(svg, web_requests: ->(uri) { (requested << uri.to_s) && web.fetch(uri.to_s) })

      expect(requested).to eq ['https://use.test/a.svg', 'https://use.test/b.svg']
      expect(result[:warnings]).to eq ["use tag references 'https://use.test/a.svg#x', which contains it"]
    end

    it 'counts use tags that fan out towards the work budget' do
      groups = (0...10).map { |n| %(<g id="g#{n}"><use href="#g#{n + 1}"/><use href="#g#{n + 1}"/></g>) }.join
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><defs>#{groups}<rect id="g10" width="1" height="1"/></defs><use href="#g0"/></svg>)

      expect(Prawn::Document.new.svg(svg, max_work: 50_000)[:warnings]).to be_empty
      expect { Prawn::Document.new.svg(svg, max_work: 10_000) }.to raise_error Prawn::SVG::WorkLimitExceeded
    end

    it 'limits how deeply elements are nested through use tags' do
      stub_const('Prawn::SVG::Document::MAX_ELEMENT_DEPTH', 20)
      groups = (0...5).map { |n| %(<g id="g#{n}">#{'<g>' * 5}<use href="#g#{n + 1}"/>#{'</g>' * 5}</g>) }.join
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><defs>#{groups}<rect id="g5"/></defs><use href="#g0"/></svg>)

      expect(Prawn::Document.new.svg(svg)[:warnings]).to include 'elements are nested too deeply'
    end

    it 'counts external SVGs that fan out towards the work budget' do
      requests = 0
      svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><use href="https://use.test/0.svg#x"/></svg>)
      web_requests = lambda do |uri|
        n = uri.path[/\d+/].to_i
        requests += 1
        %(<svg xmlns="http://www.w3.org/2000/svg"><g id="x"><use href="#{n + 1}.svg#x"/><use href="#{n + 1000}.svg#x"/></g></svg>)
      end

      expect { Prawn::Document.new.svg(svg, web_requests: web_requests, max_work: 10_000) }.to raise_error Prawn::SVG::WorkLimitExceeded
      expect(requests).to be <= 100
    end
  end
end
