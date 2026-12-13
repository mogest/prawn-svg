require 'spec_helper'

RSpec.describe Prawn::SVG::Properties do
  subject { Prawn::SVG::Properties.new }

  describe '#load_default_stylesheet' do
    it 'loads in the defaults and returns self' do
      expect(subject.load_default_stylesheet).to eq subject
      expect(subject.font_family).to eq 'sans-serif'
    end
  end

  describe '#set' do
    it 'sets a property' do
      result = subject.set('color', 'red')
      expect(result).to be
      expect(subject.color).to eq Prawn::SVG::Color::RGB.new('ff0000')
    end

    it 'handles property names that are not lower case' do
      result = subject.set('COLor', 'red')
      expect(result).to be
      expect(subject.color).to eq Prawn::SVG::Color::RGB.new('ff0000')
    end

    it 'right-cases and strips keywords' do
      subject.set('stroke-linecap', ' Round ')
      expect(subject.stroke_linecap).to eq 'round'
    end

    it 'returns false for a rejected value and nil for an unknown property' do
      expect(subject.set('display', 'invalid')).to be false
      expect(subject.set('unknown', 'value')).to be nil
    end

    it 'returns true when the value is valid but overridden by an earlier !important value' do
      subject.set('color', 'red', important: true)
      expect(subject.set('color', 'blue')).to be true
      expect(subject.color).to eq Prawn::SVG::Color::RGB.new('ff0000')
    end

    it 'accepts CSS display values' do
      %w[block inline-block flex table-cell].each do |value|
        expect(subject.set('display', value)).to be true
      end
    end

    it 'ignores invalid values, retaining any previously set value' do
      subject.set('display', 'invalid')
      expect(subject.display).to be nil
      subject.set('display', 'none')
      expect(subject.display).to eq 'none'
      subject.set('display', 'invalid')
      expect(subject.display).to eq 'none'
    end

    context 'when setting the font shorthand property' do
      it 'sets font style, weight, size, and family' do
        subject.set('font', 'italic bold 12px/30px "New Font", sans-serif')
        expect(subject.font_style).to eq 'italic'
        expect(subject.font_weight).to eq 'bold'
        expect(subject.font_variant).to eq 'normal'
        expect(subject.font_size).to eq Prawn::SVG::Length.parse('12px')
        expect(subject.font_family).to eq '"New Font", sans-serif'
      end

      it 'sets font style, weight, variant, size, and family' do
        subject.set('font', 'italic small-caps bold 12px/30px "New Font", sans-serif')
        expect(subject.font_style).to eq 'italic'
        expect(subject.font_weight).to eq 'bold'
        expect(subject.font_variant).to eq 'small-caps'
        expect(subject.font_size).to eq Prawn::SVG::Length.parse('12px')
        expect(subject.font_family).to eq '"New Font", sans-serif'
      end

      it 'sets size and family, defaulting everything else to normal' do
        subject.set('font-weight', 'bold')
        subject.set('font-style', 'italic')
        subject.set('font-variant', 'small-caps')
        subject.set('font-stretch', 'condensed')

        subject.set('font', '12px fontname')
        expect(subject.font_style).to eq 'normal'
        expect(subject.font_weight).to eq 'normal'
        expect(subject.font_variant).to eq 'normal'
        expect(subject.font_stretch).to eq 'normal'
        expect(subject.font_size).to eq Prawn::SVG::Length.parse('12px')
        expect(subject.font_family).to eq 'fontname'
      end

      it 'suports the inherit keyword' do
        subject.set('font', 'inherit')
        expect(subject.font_style).to eq 'inherit'
        expect(subject.font_weight).to eq 'inherit'
        expect(subject.font_variant).to eq 'inherit'
        expect(subject.font_stretch).to eq 'inherit'
        expect(subject.font_size).to eq 'inherit'
        expect(subject.font_family).to eq 'inherit'
      end

      it 'supports the standard font keyword, menu' do
        subject.set('font', 'menu')
        expect(subject.font_style).to eq 'normal'
        expect(subject.font_weight).to eq 'normal'
        expect(subject.font_variant).to eq 'normal'
        expect(subject.font_stretch).to eq 'normal'
        expect(subject.font_size).to eq 'medium'
        expect(subject.font_family).to eq 'sans-serif'
      end

      it 'returns whether the value was accepted' do
        expect(subject.set('font', '12px fontname')).to be true
        expect(subject.set('font', 'menu')).to be true
        expect(subject.set('font', 'inherit')).to be true
        expect(subject.set('font', 'invalid')).to be false
        expect(subject.set('font', '23bad sans-serif')).to be false
      end

      it 'applies !important to each property it sets' do
        subject.set('font', 'bold 12px Arial', important: true)
        subject.set('font-weight', 'normal')
        subject.set('font-family', 'Times')
        expect(subject.font_weight).to eq 'bold'
        expect(subject.font_family).to eq 'Arial'
      end

      it 'does nothing if an unrecognised keyword is used' do
        subject.set('font', 'invalid')
        expect(subject.font_style).to be nil
        expect(subject.font_weight).to be nil
        expect(subject.font_variant).to be nil
        expect(subject.font_size).to be nil
        expect(subject.font_family).to be nil
      end

      it 'does nothing if the font size is not valid' do
        subject.set('font', '23bad sans-serif')
        expect(subject.font_style).to be nil
        expect(subject.font_weight).to be nil
        expect(subject.font_variant).to be nil
        expect(subject.font_size).to be nil
        expect(subject.font_family).to be nil
      end

      it 'does nothing if one of the font keywords is not recognised' do
        subject.set('font', 'italic invalid bold 12px/30px "New Font", sans-serif')
        expect(subject.font_style).to be nil
        expect(subject.font_weight).to be nil
        expect(subject.font_variant).to be nil
        expect(subject.font_size).to be nil
        expect(subject.font_family).to be nil
      end
    end

    context 'when setting the marker shorthand property' do
      it 'sets marker-start, marker-mid, and marker-end to the same value' do
        subject.set('marker', 'url(#arrow)')
        expected = Prawn::SVG::FuncIRI.new('#arrow')
        expect(subject.marker_start).to eq expected
        expect(subject.marker_mid).to eq expected
        expect(subject.marker_end).to eq expected
      end

      it 'sets all three to none' do
        subject.set('marker-start', 'url(#arrow)')
        subject.set('marker', 'none')
        expect(subject.marker_start).to eq 'none'
        expect(subject.marker_mid).to eq 'none'
        expect(subject.marker_end).to eq 'none'
      end

      it 'does nothing for invalid values' do
        expect(subject.set('marker', 'invalid')).to be false
        expect(subject.marker_start).to be nil
        expect(subject.marker_mid).to be nil
        expect(subject.marker_end).to be nil
      end
    end
  end

  describe 'color' do
    it 'treats currentColor as inherit' do
      expect(subject.set('color', 'currentColor')).to be true
      expect(subject.color).to eq 'inherit'
    end
  end

  describe 'writing-mode' do
    it 'accepts the SVG 1.1 values' do
      %w[lr-tb lr rl-tb rl tb-rl tb].each do |value|
        expect(subject.set('writing-mode', value)).to be true
      end
    end
  end

  describe 'dominant-baseline' do
    it 'accepts mathematical and ideographic' do
      expect(subject.set('dominant-baseline', 'mathematical')).to be true
      expect(subject.set('dominant-baseline', 'ideographic')).to be true
    end
  end

  describe 'text-decoration' do
    it 'accepts blink but does not render it' do
      expect(subject.set('text-decoration', 'underline blink')).to be true
      expect(subject.text_decoration).to eq 'underline'
      subject.set('text-decoration', 'blink')
      expect(subject.text_decoration).to eq 'none'
    end
  end

  describe '.presentation_attribute?' do
    it 'is true for properties, shorthands and other presentation attributes, case-sensitively' do
      expect(described_class.presentation_attribute?('fill')).to be true
      expect(described_class.presentation_attribute?('Fill')).to be false
      expect(described_class.presentation_attribute?('font')).to be true
      expect(described_class.presentation_attribute?('filter')).to be true
      expect(described_class.presentation_attribute?('x')).to be false
    end
  end

  describe '.issue_category' do
    it 'is nil for properties with no effect, vendor-prefixed properties and custom properties' do
      expect(described_class.issue_category('cursor', 'pointer')).to be nil
      expect(described_class.issue_category('-inkscape-font-specification', 'Sans')).to be nil
      expect(described_class.issue_category('--colour', 'red')).to be nil
      expect(described_class.issue_category('margin-top', '1px')).to be nil
      expect(described_class.issue_category('transition-duration', '1s')).to be nil
    end

    it 'is nil for unsupported properties with values that have no effect' do
      expect(described_class.issue_category('mix-blend-mode', ' Normal ')).to be nil
      expect(described_class.issue_category('paint-order', 'fill  stroke')).to be nil
      expect(described_class.issue_category('overflow-x', 'hidden')).to be nil
      expect(described_class.issue_category('overflow-y', 'Hidden')).to be nil
    end

    it 'is :unsupported for other values of unsupported properties' do
      expect(described_class.issue_category('mix-blend-mode', 'multiply')).to eq :unsupported
      expect(described_class.issue_category('filter', 'blur(2px)')).to eq :unsupported
      expect(described_class.issue_category('text-shadow', '1px 1px red')).to eq :unsupported
      expect(described_class.issue_category('animation', 'spin 1s')).to eq :unsupported
    end

    it 'is :unknown for anything else' do
      expect(described_class.issue_category('zIndex', '1')).to eq :unknown
    end
  end

  describe '#load_hash' do
    it 'uses #set to load in a hash of properties' do
      subject.load_hash({ 'stroke' => 'blue', 'fill' => 'green', 'stroke-linecap' => 'Round' })
      expect(subject.stroke).to eq Prawn::SVG::Paint.new(Prawn::SVG::Color::RGB.new('0000ff'))
      expect(subject.fill).to eq Prawn::SVG::Paint.new(Prawn::SVG::Color::RGB.new('008000'))
      expect(subject.stroke_linecap).to eq 'round'
    end
  end

  describe '#compute_properties' do
    let(:other) { Prawn::SVG::Properties.new }

    it 'auto-inherits inheritable properties when the property is not supplied' do
      subject.set('color', 'green')
      subject.compute_properties(other)
      expect(subject.color).to eq Prawn::SVG::Color::RGB.new('008000')
    end

    it "doesn't auto-inherit non-inheritable properties" do
      subject.set('display', 'none')
      subject.compute_properties(other)
      expect(subject.display).to eq 'inline'
    end

    it 'inherits non-inheritable properties when specifically asked to' do
      subject.set('display', 'none')
      other.set('display', 'inherit')
      subject.compute_properties(other)
      expect(subject.display).to eq 'none'
    end

    it 'uses the new property value' do
      subject.set('color', 'green')
      other.set('color', 'red')
      subject.compute_properties(other)
      expect(subject.color).to eq Prawn::SVG::Color::RGB.new('ff0000')
    end

    it "adds a descendant's text-decoration to its ancestor's" do
      subject.set('text-decoration', 'underline')
      other.set('text-decoration', 'line-through')
      subject.compute_properties(other)
      expect(subject.text_decoration).to eq 'line-through underline'
    end

    it "keeps an ancestor's text-decoration when a descendant's is none" do
      subject.set('text-decoration', 'overline')
      other.set('text-decoration', 'none')
      subject.compute_properties(other)
      expect(subject.text_decoration).to eq 'overline'
    end

    it "doesn't let an ancestor's !important value override a descendant's value" do
      parent = Prawn::SVG::Properties.new
      parent.set('fill', 'red', important: true)
      subject.compute_properties(parent)

      other.set('fill', 'none')
      subject.compute_properties(other)
      expect(subject.fill).to eq Prawn::SVG::Paint.parse('none')
    end

    it 'computes font-relative spacing at the declaring font-size, so descendants inherit it as is' do
      parent = Prawn::SVG::Properties.new
      parent.load_hash({ 'font-size' => '20', 'letter-spacing' => '1em', 'word-spacing' => '1ex', 'kerning' => '0.5em' })
      subject.compute_properties(parent)

      other.set('font-size', '40')
      subject.compute_properties(other)

      expect(subject.letter_spacing.to_pixels(nil, 40)).to eq 20
      expect(subject.word_spacing.to_pixels(nil, 40)).to eq 10
      expect(subject.kerning.to_pixels(nil, 40)).to eq 10
    end
  end

  describe '#numeric_font_size' do
    def calculate
      properties = Prawn::SVG::Properties.new
      properties.compute_properties(subject)
      properties.numeric_font_size
    end

    cases =
      {
        Prawn::SVG::Length.parse('18.5pt') => 18.5,
        Prawn::SVG::Percentage.new(120)    => 19.2,
        19.5                               => 19.5,
        'larger'                           => 20,
        'smaller'                          => 12,
        nil                                => 16,
        'inherit'                          => 16,
        'x-large'                          => 24
      }

    cases.each do |font_size, expected|
      context "when the font size is #{font_size.inspect}" do
        before { subject.font_size = font_size }

        it 'returns the correct number' do
          expect(calculate).to eq expected
        end
      end
    end

    context 'with a font-size of 1.2em, under a parent with a font size of x-large' do
      it 'returns 24 * 1.2' do
        a = Prawn::SVG::Properties.new
        a.set('font-size', 'x-large')

        b = Prawn::SVG::Properties.new
        b.set('font-size', '1.2em')

        properties = Prawn::SVG::Properties.new
        properties.compute_properties(a)
        properties.compute_properties(b)

        expect(properties.numeric_font_size.round(1)).to eq 28.8
      end
    end
  end

  describe 'font-weight bolder/lighter' do
    it 'accepts bolder and lighter' do
      subject.set('font-weight', 'bolder')
      expect(subject.font_weight).to eq 'bolder'

      subject.set('font-weight', 'lighter')
      expect(subject.font_weight).to eq 'lighter'
    end

    context 'bolder keyword' do
      {
        'normal' => '700', '100' => '400', '200' => '400', '300' => '400',
        '400' => '700', '500' => '700', '600' => '900', '700' => '900',
        '800' => '900', '900' => '900', 'bold' => '900'
      }.each do |parent_weight, expected|
        it "resolves bolder from #{parent_weight} to #{expected}" do
          parent = Prawn::SVG::Properties.new
          parent.set('font-weight', parent_weight)

          child = Prawn::SVG::Properties.new
          child.set('font-weight', 'bolder')

          computed = Prawn::SVG::Properties.new
          computed.compute_properties(parent)
          computed.compute_properties(child)

          expect(computed.font_weight).to eq expected
        end
      end
    end

    context 'lighter keyword' do
      {
        'normal' => '100', '100' => '100', '200' => '100', '300' => '100',
        '400' => '100', '500' => '100', '600' => '400', '700' => '400',
        '800' => '700', '900' => '700', 'bold' => '400'
      }.each do |parent_weight, expected|
        it "resolves lighter from #{parent_weight} to #{expected}" do
          parent = Prawn::SVG::Properties.new
          parent.set('font-weight', parent_weight)

          child = Prawn::SVG::Properties.new
          child.set('font-weight', 'lighter')

          computed = Prawn::SVG::Properties.new
          computed.compute_properties(parent)
          computed.compute_properties(child)

          expect(computed.font_weight).to eq expected
        end
      end
    end

    it 'children inherit the resolved weight, not the relative keyword' do
      grandparent = Prawn::SVG::Properties.new
      grandparent.set('font-weight', '400')

      parent = Prawn::SVG::Properties.new
      parent.set('font-weight', 'bolder')

      child = Prawn::SVG::Properties.new
      child.set('font-weight', 'bolder')

      computed = Prawn::SVG::Properties.new
      computed.compute_properties(grandparent)
      computed.compute_properties(parent)
      expect(computed.font_weight).to eq '700'

      computed.compute_properties(child)
      expect(computed.font_weight).to eq '900'
    end
  end

  describe 'font-stretch' do
    it 'accepts absolute stretch keywords' do
      %w[normal ultra-condensed extra-condensed condensed semi-condensed
         semi-expanded expanded extra-expanded ultra-expanded].each do |value|
        subject.set('font-stretch', value)
        expect(subject.font_stretch).to eq value
      end
    end

    it 'accepts wider and narrower' do
      subject.set('font-stretch', 'wider')
      expect(subject.font_stretch).to eq 'wider'

      subject.set('font-stretch', 'narrower')
      expect(subject.font_stretch).to eq 'narrower'
    end

    it 'rejects invalid values' do
      subject.set('font-stretch', 'invalid')
      expect(subject.font_stretch).to be_nil
    end

    it 'is inherited' do
      parent = Prawn::SVG::Properties.new
      parent.set('font-stretch', 'condensed')

      child = Prawn::SVG::Properties.new

      computed = Prawn::SVG::Properties.new
      computed.compute_properties(parent)
      computed.compute_properties(child)

      expect(computed.font_stretch).to eq 'condensed'
    end

    context 'wider keyword' do
      it 'resolves to the next expanded value from the parent' do
        parent = Prawn::SVG::Properties.new
        parent.set('font-stretch', 'normal')

        child = Prawn::SVG::Properties.new
        child.set('font-stretch', 'wider')

        computed = Prawn::SVG::Properties.new
        computed.compute_properties(parent)
        computed.compute_properties(child)

        expect(computed.font_stretch).to eq 'semi-expanded'
      end

      it 'caps at ultra-expanded' do
        parent = Prawn::SVG::Properties.new
        parent.set('font-stretch', 'ultra-expanded')

        child = Prawn::SVG::Properties.new
        child.set('font-stretch', 'wider')

        computed = Prawn::SVG::Properties.new
        computed.compute_properties(parent)
        computed.compute_properties(child)

        expect(computed.font_stretch).to eq 'ultra-expanded'
      end
    end

    context 'narrower keyword' do
      it 'resolves to the next condensed value from the parent' do
        parent = Prawn::SVG::Properties.new
        parent.set('font-stretch', 'normal')

        child = Prawn::SVG::Properties.new
        child.set('font-stretch', 'narrower')

        computed = Prawn::SVG::Properties.new
        computed.compute_properties(parent)
        computed.compute_properties(child)

        expect(computed.font_stretch).to eq 'semi-condensed'
      end

      it 'caps at ultra-condensed' do
        parent = Prawn::SVG::Properties.new
        parent.set('font-stretch', 'ultra-condensed')

        child = Prawn::SVG::Properties.new
        child.set('font-stretch', 'narrower')

        computed = Prawn::SVG::Properties.new
        computed.compute_properties(parent)
        computed.compute_properties(child)

        expect(computed.font_stretch).to eq 'ultra-condensed'
      end
    end
  end
end
