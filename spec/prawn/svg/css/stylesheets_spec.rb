require 'spec_helper'

RSpec.describe Prawn::SVG::CSS::Stylesheets do
  describe 'typical usage' do
    let(:svg) { <<-SVG }
      <svg>
        <style>
          #inner rect { fill: #0000ff; }
          #outer { fill: #220000; }
          .hero > rect { fill: #00ff00; }
          rect { fill: #ff0000; }
          rect ~ rect { fill: #330000; }
          rect + rect { fill: #440000; }
          rect:first-child:last-child { fill: #441234; }

          circle:first-child { fill: #550000; }
          circle:nth-child(2) { fill: #660000; }
          circle:last-child { fill: #770000; }

          square[chocolate] { fill: #880000; }
          square[abc=def] { fill: #990000; }
          square[abc^=ghi] { fill: #aa0000; }
          square[abc$=jkl] { fill: #bb0000; }
          square[abc*=mno] { fill: #cc0000; }
          square[abc~=pqr] { fill: #dd0000; }
          square[abc|=stu] { fill: #ee0000; }
        </style>

        <rect width="1" height="1" />
        <rect width="2" height="2" id="outer" />

        <g class="hero large">
          <rect width="3" height="3" />
          <rect width="4" height="4" style="fill: #777777;" />
          <rect width="5" height="5" />

          <g id="inner">
            <rect width="6" height="6" />
          </g>

          <circle width="100" />

          <g id="circles">
            <circle width="7" />
            <circle width="8" />
            <circle width="9" />
          </g>
        </g>

        <square width="10" chocolate="hi there" />
        <square width="11" abc="def" />
        <square width="12" abc="ghidef" />
        <square width="13" abc="aghidefjkl" />
        <square width="14" abc="agmnohidefjklx" />
        <square width="15" abc="aeo cnj pqr" />
        <square width="16" abc="stu-asd" />
        <square width="17" abc="eij-stu-asd" />
      </svg>
    SVG

    it 'associates styles with elements' do
      result = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root).load
      width_and_styles = result.map { |k, v| [k.attributes['width'].to_i, v] }.sort_by(&:first)

      expected = [
        [1, [['fill', '#ff0000', false]]],
        [2,
         [['fill', '#ff0000', false], ['fill', '#330000', false], ['fill', '#440000', false],
          ['fill', '#220000', false]]],
        [3, [['fill', '#ff0000', false], ['fill', '#00ff00', false]]],
        [4,
         [['fill', '#ff0000', false], ['fill', '#330000', false], ['fill', '#440000', false],
          ['fill', '#00ff00', false]]]
      ]

      expected << [5,
                   [['fill', '#ff0000', false], ['fill', '#330000', false], ['fill', '#440000', false],
                    ['fill', '#00ff00', false]]]

      expected.push(
        [6, [['fill', '#ff0000', false], ['fill', '#441234', false], ['fill', '#0000ff', false]]],
        [7, [['fill', '#550000', false]]],
        [8, [['fill', '#660000', false]]],
        [9, [['fill', '#770000', false]]],
        [10, [['fill', '#880000', false]]],
        [11, [['fill', '#990000', false]]],
        [12, [['fill', '#aa0000', false]]],
        [13, [['fill', '#bb0000', false]]],
        [14, [['fill', '#cc0000', false]]],
        [15, [['fill', '#dd0000', false]]],
        [16, [['fill', '#ee0000', false]]]
      )

      expect(width_and_styles).to eq(expected)
    end
  end

  describe '@font-face extraction' do
    let(:svg) do
      <<~SVG
        <svg>
          <style>
            @font-face {
              font-family: "CustomFont";
              src: url("custom.ttf") format("truetype");
              font-weight: bold;
            }
            rect { fill: red; }
          </style>
          <rect width="1" height="1" />
        </svg>
      SVG
    end

    it 'extracts @font-face rules separately from element styles' do
      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root)
      element_styles = stylesheets.load

      expect(stylesheets.font_face_rules.length).to eq(1)

      rule, base_url = stylesheets.font_face_rules.first
      expect(base_url).to be_nil
      decl_hash = {}
      rule.each { |name, value, _| decl_hash[name] = value }

      expect(decl_hash['font-family']).to eq('"CustomFont"')
      expect(decl_hash['src']).to eq('url("custom.ttf") format("truetype")')
      expect(decl_hash['font-weight']).to eq('bold')

      width_and_styles = element_styles.map { |k, v| [k.attributes['width'].to_i, v] }
      expect(width_and_styles).to eq([[1, [['fill', 'red', false]]]])
    end

    it 'handles multiple @font-face rules' do
      svg_with_two = <<~SVG
        <svg>
          <style>
            @font-face { font-family: "Font1"; src: url("font1.ttf"); }
            @font-face { font-family: "Font2"; src: url("font2.ttf"); font-weight: bold; }
          </style>
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg_with_two).root)
      stylesheets.load

      expect(stylesheets.font_face_rules.length).to eq(2)
    end
  end

  describe '@import' do
    let(:resource_loader) { instance_double(Prawn::SVG::ResourceLoader) }

    def load_stylesheets(svg)
      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root, resource_loader: resource_loader)
      [stylesheets, stylesheets.load.values.first]
    end

    it 'loads @import url() rules via the resource loader' do
      imported_css = 'rect { stroke: blue; }'
      allow(resource_loader).to receive(:load).with('external.css').and_return(imported_css)

      svg = <<~SVG
        <svg>
          <style>
            @import url("external.css");
            rect { fill: red; }
          </style>
          <rect width="1" height="1" />
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(
        CssParser::Parser.new, REXML::Document.new(svg).root,
        resource_loader: resource_loader
      )
      result = stylesheets.load

      styles = result.values.first
      expect(styles).to include(['stroke', 'blue', false])
      expect(styles).to include(['fill', 'red', false])
    end

    it 'reports invalid @import URLs' do
      allow(resource_loader).to receive(:load).with('external.css').and_return('@import url("http://x:-1/");')
      svg = '<svg><style>@import url("external.css");</style><style>@import url(":");</style></svg>'

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root, resource_loader: resource_loader)
      stylesheets.load

      expect(stylesheets.issues.map(&:message)).to eq [
        'stylesheet from external.css has an invalid @import URL: Invalid port number: "-1"',
        "stylesheet has an invalid @import URL: Cannot assemble URI string with ambiguous path: ':'"
      ]
    end

    it 'keeps the rest of a stylesheet that has an invalid @import URL' do
      allow(resource_loader).to receive(:load).with('external.css').and_return('@import url(":::"); circle { fill: blue; }')
      svg = <<~SVG
        <svg>
          <style>@import url(":::"); @import url("external.css"); rect { fill: red; }</style>
          <rect width="1" height="1"/>
          <circle r="1"/>
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root, resource_loader: resource_loader)
      result = stylesheets.load

      expect(result.values).to contain_exactly([['fill', 'red', false]], [['fill', 'blue', false]])
      expect(stylesheets.issues.map(&:category)).to eq %i[invalid invalid]
    end

    it 'does not join the text around a removed @import into a new @import' do
      svg = %(<svg><style>@im@import url(":::");port url(":::"); rect { fill: red; }</style><rect width="1" height="1"/></svg>)

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root, resource_loader: resource_loader)

      expect { stylesheets.load }.not_to raise_error
      expect(stylesheets.issues.map(&:category)).to eq %i[invalid]
    end

    it 'checks @import URLs in a binary stylesheet as css_parser will read them' do
      allow(resource_loader).to receive(:load).with('e.css').and_return(%(@import url("//a:b\xFF:80"); circle { fill: blue; }).b)
      svg = %(<svg><style>@import url("e.css");</style><circle r="1"/></svg>)

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root, resource_loader: resource_loader)

      expect { stylesheets.load }.not_to raise_error
      expect(stylesheets.issues.map(&:category)).to eq %i[invalid]
    end

    it 'ignores @import rules in comments, and invalid UTF-8' do
      allow(resource_loader).to receive(:load).with('a.css').and_return(+"/* \xFF */ circle { fill: blue; }")
      svg = %(<svg><style>/* @import url(":::"); */ /* @import :::*/ @import "a.css"; rect { fill: red; }</style><rect width="1" height="1"/></svg>)

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(CssParser::Parser.new, REXML::Document.new(svg).root, resource_loader: resource_loader)

      expect(stylesheets.load.values).to eq [[['fill', 'red', false]]]
      expect(stylesheets.issues).to be_empty
    end

    it 'loads @import with bare string syntax' do
      imported_css = 'circle { fill: green; }'
      allow(resource_loader).to receive(:load).with('styles.css').and_return(imported_css)

      svg = <<~SVG
        <svg>
          <style>
            @import "styles.css";
            rect { fill: red; }
          </style>
          <rect width="1" height="1" />
          <circle width="2" />
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(
        CssParser::Parser.new, REXML::Document.new(svg).root,
        resource_loader: resource_loader
      )
      result = stylesheets.load

      circle_styles = result.detect { |k, _| k.name == 'circle' }&.last
      expect(circle_styles).to include(['fill', 'green', false])
    end

    it 'handles nested @import rules' do
      allow(resource_loader).to receive(:load).with('base.css').and_return('@import url("nested.css"); rect { stroke: blue; }')
      allow(resource_loader).to receive(:load).with('nested.css').and_return('rect { stroke-width: 2; }')

      svg = <<~SVG
        <svg>
          <style>@import url("base.css");</style>
          <rect width="1" height="1" />
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(
        CssParser::Parser.new, REXML::Document.new(svg).root,
        resource_loader: resource_loader
      )
      result = stylesheets.load

      styles = result.values.first
      expect(styles).to include(['stroke-width', '2', false])
      expect(styles).to include(['stroke', 'blue', false])
    end

    it 'resolves local @import paths relative to the importing stylesheet, keeping leading ..' do
      allow(resource_loader).to receive(:load).with('../css/base.css').and_return('@import url("../shared/nested.css?v=a/../../x#f/.."); rect { stroke: blue; }')
      allow(resource_loader).to receive(:load).with('../shared/nested.css').and_return('@import "more/deep.css"; rect { stroke-width: 2; }')
      allow(resource_loader).to receive(:load).with('../shared/more/deep.css').and_return('rect { fill: red; }')
      allow(resource_loader).to receive(:load).with('file:///x/a.css').and_return('@import "../b.css";')
      allow(resource_loader).to receive(:load).with('file:///b.css').and_return('rect { opacity: 0.5; }')

      stylesheets, styles = load_stylesheets(
        '<svg><style>@import url("./sub/../../css/base.css"); @import "file:///x/a.css";</style><rect width="1" height="1"/></svg>'
      )

      expect(styles).to include(['stroke', 'blue', false], ['stroke-width', '2', false], ['fill', 'red', false], ['opacity', '0.5', false])
      expect(stylesheets.issues).to be_empty
    end

    it 'reports a null byte in a local @import path' do
      allow(resource_loader).to receive(:load).with('a.css').and_return(%(@import "b\0.css"; rect { fill: red; }))

      stylesheets, styles = load_stylesheets('<svg><style>@import "a.css";</style><rect width="1" height="1"/></svg>')

      expect(styles).to include(['fill', 'red', false])
      expect(stylesheets.issues.map(&:message)).to eq ["Failed to load @import CSS from b\0.css: pathname contains null byte"]
    end

    it 'loads a web @import from a local stylesheet' do
      allow(resource_loader).to receive(:load).with('css/a.css').and_return('@import "https://web.test/b.css";')
      allow(resource_loader).to receive(:load).with('https://web.test/b.css').and_return('rect { fill: red; }')

      stylesheets, styles = load_stylesheets('<svg><style>@import "css/a.css";</style><rect width="1" height="1"/></svg>')

      expect(styles).to include(['fill', 'red', false])
      expect(stylesheets.issues).to be_empty
    end

    it 'detects circular @import references written as different paths to the same file' do
      allow(resource_loader).to receive(:load).with('css/a.css').and_return('@import "./a.css"; @import "x/../a.css"; @import "../css/a.css"; rect { fill: red; }')

      stylesheets, styles = load_stylesheets('<svg><style>@import "css/a.css";</style><rect width="1" height="1"/></svg>')

      expect(resource_loader).to have_received(:load).once
      expect(styles).to include(['fill', 'red', false])
      expect(stylesheets.issues).to be_empty
    end

    it 'stops @import nesting that the circular reference check cannot detect' do
      allow(resource_loader).to receive(:load).and_return('@import "x/%2e%2e/a.css";')

      stylesheets, = load_stylesheets('<svg><style>@import "a.css";</style></svg>')

      depth = Prawn::SVG::CSS::Stylesheets::MAX_IMPORT_DEPTH
      expect(resource_loader).to have_received(:load).exactly(depth).times
      expect(stylesheets.issues.map(&:message)).to eq [
        "@import of #{(['x/%2e%2e'] * depth).join('/')}/a.css is nested more than #{depth} deep"
      ]
    end

    it 'refuses local @import paths that leave the file_requests root' do
      root = File.expand_path('../../../sample_css', __dir__)
      svg = %(<svg xmlns="http://www.w3.org/2000/svg"><style>@import "import_base.css"; @import "../spec_helper.rb"; @import "x/../../../README.md";</style></svg>)

      pdf = Prawn::Document.new
      issues = pdf.svg(svg, file_requests: root)[:issues]

      expect(issues.map(&:message)).to eq [
        "Failed to load @import CSS from ../spec_helper.rb: file path is not inside the root path of #{root}",
        "Failed to load @import CSS from ../../README.md: file path is not inside the root path of #{root}"
      ]
    end

    it 'prevents circular @import references' do
      allow(resource_loader).to receive(:load).with('a.css').and_return('@import url("b.css"); rect { fill: red; }')
      allow(resource_loader).to receive(:load).with('b.css').and_return('@import url("a.css"); rect { stroke: blue; }')

      svg = <<~SVG
        <svg>
          <style>@import url("a.css");</style>
          <rect width="1" height="1" />
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(
        CssParser::Parser.new, REXML::Document.new(svg).root,
        resource_loader: resource_loader
      )
      result = stylesheets.load

      styles = result.values.first
      expect(styles).to include(['fill', 'red', false])
      expect(styles).to include(['stroke', 'blue', false])
    end

    it 'warns and continues when @import fails to load' do
      allow(resource_loader).to receive(:load).with('missing.css').and_raise(Prawn::SVG::Requests::Error, 'not found')

      svg = <<~SVG
        <svg>
          <style>
            @import url("missing.css");
            rect { fill: red; }
          </style>
          <rect width="1" height="1" />
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(
        CssParser::Parser.new, REXML::Document.new(svg).root,
        resource_loader: resource_loader
      )
      result = stylesheets.load

      expect(stylesheets.issues).to include(Prawn::SVG::Issue.new(category: :resource, message: 'Failed to load @import CSS from missing.css: not found'))
      styles = result.values.first
      expect(styles).to include(['fill', 'red', false])
    end

    it 'does not attempt @import when no resource loader is provided' do
      svg = <<~SVG
        <svg>
          <style>
            @import url("external.css");
            rect { fill: red; }
          </style>
          <rect width="1" height="1" />
        </svg>
      SVG

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(
        CssParser::Parser.new, REXML::Document.new(svg).root
      )
      result = stylesheets.load

      styles = result.values.first
      expect(styles).to include(['fill', 'red', false])
    end
  end

  describe ':lang() pseudo-class' do
    it 'matches elements by xml:lang attribute' do
      svg = <<~SVG
        <svg xml:lang="en">
          <rect width="1" height="1" />
          <g xml:lang="fr">
            <rect width="2" height="2" />
          </g>
        </svg>
      SVG

      css_parser = CssParser::Parser.new
      css_parser.add_block!('rect:lang(en) { fill: red; } rect:lang(fr) { fill: blue; }')

      result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
      width_and_styles = result.map { |k, v| [k.attributes['width'].to_i, v] }.sort_by(&:first)

      expect(width_and_styles).to eq([
                                       [1, [['fill', 'red', false]]],
                                       [2, [['fill', 'blue', false]]]
                                     ])
    end

    it 'matches with prefix matching (en matches en-US)' do
      svg = <<~SVG
        <svg xml:lang="en-US">
          <rect width="1" height="1" />
        </svg>
      SVG

      css_parser = CssParser::Parser.new
      css_parser.add_block!('rect:lang(en) { fill: red; }')

      result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
      styles = result.values.first

      expect(styles).to eq([['fill', 'red', false]])
    end

    it 'inherits language from ancestors' do
      svg = <<~SVG
        <svg xml:lang="en">
          <g>
            <rect width="1" height="1" />
          </g>
        </svg>
      SVG

      css_parser = CssParser::Parser.new
      css_parser.add_block!('rect:lang(en) { fill: red; }')

      result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
      styles = result.values.first

      expect(styles).to eq([['fill', 'red', false]])
    end
  end

  describe ':link pseudo-class' do
    it 'matches elements with href attribute' do
      svg = <<~SVG
        <svg xmlns:xlink="http://www.w3.org/1999/xlink">
          <a href="http://example.com"><rect width="1" height="1" /></a>
          <a xlink:href="http://example.com"><rect width="2" height="2" /></a>
          <a><rect width="3" height="3" /></a>
        </svg>
      SVG

      css_parser = CssParser::Parser.new
      css_parser.add_block!('a:link { fill: red; }')

      result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
      matched = result.map { |k, _| k.name }.sort

      expect(matched).to eq(%w[a a])
    end
  end

  describe ':visited, :hover, :active, :focus pseudo-classes' do
    %w[visited hover active focus].each do |pc|
      it ":#{pc} never matches any elements" do
        svg = <<~SVG
          <svg>
            <a href="http://example.com"><rect width="1" height="1" /></a>
            <rect width="2" height="2" />
          </svg>
        SVG

        css_parser = CssParser::Parser.new
        css_parser.add_block!("a:#{pc} { fill: red; }")

        result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
        expect(result).to be_empty
      end
    end
  end

  describe 'unknown pseudo-classes' do
    it 'does not match any elements for unknown pseudo-classes' do
      svg = <<~SVG
        <svg>
          <rect width="1" height="1" />
          <rect width="2" height="2" />
        </svg>
      SVG

      css_parser = CssParser::Parser.new
      css_parser.add_block!('rect:bogus { fill: red; }')

      result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
      expect(result).to be_empty
    end
  end

  describe 'quotes and backslashes in selectors' do
    it 'matches attribute values containing them' do
      svg = <<~SVG
        <svg>
          <rect width="1" a='x"y' />
          <rect width="2" a="x'y" />
          <rect width="3" a="x'&quot;y" />
          <rect width="4" a="x\\y" />
          <rect width="5" a="other" xml:lang='"' />
        </svg>
      SVG

      css_parser = CssParser::Parser.new
      css_parser.add_block!(%(rect[a='x"y'], rect[a="x'y"], rect[a="x'\\"y"], rect[a="x\\\\y"], rect:lang(") { fill: red; }))

      result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
      expect(result.keys.map { |element| element.attributes['width'] }).to eq %w[1 2 3 4 5]
    end
  end

  describe 'brackets in selector values' do
    it 'matches attribute and language values containing them' do
      svg = <<~SVG
        <svg>
          <rect width="1" a="[" />
          <rect width="2" a="x]" />
          <rect width="3" xml:lang="[']" />
        </svg>
      SVG

      css_parser = CssParser::Parser.new
      css_parser.add_block!(%(rect[a="["], rect[a="x]"], rect:lang([']) { fill: red; }))

      stylesheets = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root)
      result = stylesheets.load
      expect(result.keys.map { |element| element.attributes['width'] }).to eq %w[1 2 3]
      expect(stylesheets.issues).to be_empty
    end
  end

  describe ':nth-child() formula syntax' do
    let(:svg) do
      <<~SVG
        <svg>
          <g>
            <rect width="1" height="1" />
            <rect width="2" height="2" />
            <rect width="3" height="3" />
            <rect width="4" height="4" />
            <rect width="5" height="5" />
            <rect width="6" height="6" />
          </g>
        </svg>
      SVG
    end

    def matched_widths(css_rule)
      css_parser = CssParser::Parser.new
      css_parser.add_block!(css_rule)
      result = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
      result.map { |k, _| k.attributes['width'].to_i }.sort
    end

    it 'handles odd keyword' do
      expect(matched_widths('rect:nth-child(odd) { fill: red; }')).to eq([1, 3, 5])
    end

    it 'handles even keyword' do
      expect(matched_widths('rect:nth-child(even) { fill: red; }')).to eq([2, 4, 6])
    end

    it 'handles bare number' do
      expect(matched_widths('rect:nth-child(3) { fill: red; }')).to eq([3])
    end

    it 'handles 2n+1 formula' do
      expect(matched_widths('rect:nth-child(2n+1) { fill: red; }')).to eq([1, 3, 5])
    end

    it 'handles 2n formula (every 2nd)' do
      expect(matched_widths('rect:nth-child(2n) { fill: red; }')).to eq([2, 4, 6])
    end

    it 'handles 3n formula' do
      expect(matched_widths('rect:nth-child(3n) { fill: red; }')).to eq([3, 6])
    end

    it 'handles n+3 formula (from 3rd onward)' do
      expect(matched_widths('rect:nth-child(n+3) { fill: red; }')).to eq([3, 4, 5, 6])
    end

    it 'handles -n+3 formula (first 3)' do
      expect(matched_widths('rect:nth-child(-n+3) { fill: red; }')).to eq([1, 2, 3])
    end

    it 'handles 3n+2 formula' do
      expect(matched_widths('rect:nth-child(3n+2) { fill: red; }')).to eq([2, 5])
    end
  end

  describe 'combinators' do
    def matched_widths(svg, css)
      css_parser = CssParser::Parser.new
      css_parser.add_block!(css)
      Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load.keys.map { |element| element.attributes['width'].to_i }
    end

    it 'applies pseudo-classes to an element\'s position among all its siblings' do
      svg = '<svg><circle/><rect width="1"/><rect width="2"/><rect width="3"/></svg>'

      expect(matched_widths(svg, 'rect + rect:nth-child(3) { fill: red; }')).to eq [2]
      expect(matched_widths(svg, 'circle ~ rect:last-child { fill: red; }')).to eq [3]
    end

    it 'matches deeply nested descendants in linear time' do
      svg = %(<svg>#{'<g>' * 50}<rect width="1"/>#{'</g>' * 50}</svg>)

      expect(matched_widths(svg, 'g g g g g g g g g g rect { fill: red; }')).to eq [1]
      expect(matched_widths(svg, 'g > g g > g g rect, svg > rect { fill: red; }')).to eq [1]
    end

    it 'matches :lang() in deeply nested documents in linear time' do
      svg = %(<svg xml:lang="en-NZ">#{'<g>' * 150}#{'<rect width="1"/>' * 1000}#{'</g>' * 150}</svg>)

      expect(matched_widths(svg, "rect#{':lang(EN)' * 50} { fill: red; }").length).to eq 1000
    end

    it 'matches attributes by namespace' do
      svg = <<~SVG
        <svg xmlns:xlink="http://www.w3.org/1999/xlink" xmlns:s="http://www.w3.org/2000/svg" xmlns:f="urn:f">
          <rect width="1" xlink:href="#a"/>
          <rect width="2" f:class="a"/>
          <s:rect width="3" class="a" f:class="b"/>
        </svg>
      SVG

      expect(matched_widths(svg, '[href], .a { fill: red; }')).to eq [3]
    end

    it 'ignores the case of :nth-child() keywords' do
      expect(matched_widths('<svg><rect width="1"/><rect width="2"/></svg>', 'rect:nth-child(EVEN) { fill: red; }')).to eq [2]
    end
  end

  describe 'selectors that cannot be matched' do
    it 'reports selectors it cannot parse and silently ignores at-rules' do
      css_parser = CssParser::Parser.new
      css_parser.add_block!('5 { fill: red; } rect > { fill: red; } . { fill: red; } @keyframes spin { from { opacity: 0; } }')
      stylesheets = Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new('<svg><rect/></svg>').root)

      expect(stylesheets.load).to be_empty
      expect(stylesheets.issues.map(&:message)).to eq ["CSS selector '5' could not be parsed", "CSS selector 'rect >' could not be parsed", "CSS selector '.' could not be parsed"]
      expect(stylesheets.issues.map(&:category).uniq).to eq [:unsupported]
    end
  end

  describe 'style tag parsing' do
    let(:svg) do
      <<~SVG
        <svg>
          <some-tag>
            <style>a
          before&gt;
          x <![CDATA[ y
          inside <>&gt;
          k ]]> j
          after
        z</style>
          </some-tag>

          <other-tag>
            <more-tag>
              <style>hello</style>
            </more-tag>
          </other-tag>
        </svg>
      SVG
    end

    it 'scans the document for style tags and adds the style information to the css parser' do
      css_parser = instance_double(CssParser::Parser)

      expect(css_parser).to receive(:add_block!).with("a\n  before>\n  x  y\n  inside <>&gt;\n  k  j\n  after\nz")
      expect(css_parser).to receive(:add_block!).with('hello')
      allow(css_parser).to receive(:each_rule_set)

      Prawn::SVG::CSS::Stylesheets.new(css_parser, REXML::Document.new(svg).root).load
    end
  end
end
