require "#{File.dirname(__FILE__)}/../../spec_helper"

describe Prawn::SVG::Color do
  describe '::parse' do
    def parse(value)
      values = Prawn::SVG::CSS::ValuesParser.parse(value)
      Prawn::SVG::Color.parse(values[0])
    end

    it 'converts #xxx to an RGB color' do
      expect(parse('#9ab')).to eq Prawn::SVG::Color::RGB.new('99aabb')
    end

    it 'converts #xxxxxx to an RGB color' do
      expect(parse('#9ab123')).to eq Prawn::SVG::Color::RGB.new('9ab123')
    end

    it 'converts an html colour name to an RGB color' do
      expect(parse('White')).to eq Prawn::SVG::Color::RGB.new('ffffff')
    end

    it 'converts an rgb function to an RGB color' do
      expect(parse('rgb(16, 32, 48)')).to eq Prawn::SVG::Color::RGB.new('102030')
      expect(parse('rgb(-5, 50%, 120%)')).to eq Prawn::SVG::Color::RGB.new('007fff')
      expect(parse('rgb(1e999, -1e999, 1e999%)')).to eq Prawn::SVG::Color::RGB.new('ff00ff')
    end

    it 'converts a CMYK string to an array of numbers' do
      expect(parse('device-cmyk(0, 0.32, 0.48, 1.2)')).to eq Prawn::SVG::Color::CMYK.new([0, 32, 48, 100])
      expect(parse('device-cmyk(0, 50%, 120%, -5%)')).to eq Prawn::SVG::Color::CMYK.new([0, 50, 100, 0])
    end

    it "returns nil if the color doesn't exist" do
      expect(parse('blurble')).to be nil
    end

    it 'returns nil if the function has the wrong number of arguments' do
      expect(parse('rgb(-1, 0)')).to be nil
    end

    it "returns nil if it doesn't recognise the function" do
      expect(parse('hwb(0, 0%, 0%)')).to be nil
    end

    it 'defaults alpha to 1' do
      expect(parse('red').alpha).to eq 1.0
    end

    it 'converts transparent to transparent black' do
      expect(parse('Transparent')).to eq Prawn::SVG::Color::RGB.new('000000', 0.0)
    end

    it 'converts rgba and rgb with an alpha, clamping the alpha' do
      expect(parse('rgba(16, 32, 48, 0.5)')).to eq Prawn::SVG::Color::RGB.new('102030', 0.5)
      expect(parse('rgb(16, 32, 48, 0.5)')).to eq Prawn::SVG::Color::RGB.new('102030', 0.5)
      expect(parse('rgba(100%, 0%, 0%, 2)')).to eq Prawn::SVG::Color::RGB.new('ff0000', 1.0)
      expect(parse('rgba(0, 0, 0, -1)')).to eq Prawn::SVG::Color::RGB.new('000000', 0.0)
    end

    it 'converts rgba without an alpha' do
      expect(parse('rgba(16, 32, 48)')).to eq Prawn::SVG::Color::RGB.new('102030', 1.0)
    end

    it 'returns nil for an invalid alpha or too many arguments' do
      expect(parse('rgba(0, 0, 0, x)')).to be nil
      expect(parse('rgba(0, 0, 0, 50%)')).to be nil
      expect(parse('rgba(0, 0, 0, 1, 1)')).to be nil
    end

    it 'converts hsl and hsla' do
      expect(parse('hsl(0, 100%, 50%)')).to eq Prawn::SVG::Color::RGB.new('ff0000')
      expect(parse('hsl(120, 100%, 25%)')).to eq Prawn::SVG::Color::RGB.new('008000')
      expect(parse('hsl(-120, 100%, 50%)')).to eq Prawn::SVG::Color::RGB.new('0000ff')
      expect(parse('hsl(600, 100%, 50%)')).to eq Prawn::SVG::Color::RGB.new('0000ff')
      expect(parse('hsl(210, 50%, 60%)')).to eq Prawn::SVG::Color::RGB.new('6699cc')
      expect(parse('hsl(0, 200%, -10%)')).to eq Prawn::SVG::Color::RGB.new('000000')
      expect(parse('hsla(0, 0%, 100%, 0.25)')).to eq Prawn::SVG::Color::RGB.new('ffffff', 0.25)
      expect(parse('hsl(0, 0%, 100%, 0.25)')).to eq Prawn::SVG::Color::RGB.new('ffffff', 0.25)
    end

    it 'returns nil if hsl saturation or lightness are not percentages, or hue is' do
      expect(parse('hsl(0, 100, 50%)')).to be nil
      expect(parse('hsl(0, 100%, 50)')).to be nil
      expect(parse('hsl(0%, 100%, 50%)')).to be nil
      expect(parse('hsl(0, 100%)')).to be nil
    end
  end

  describe '#to_cmyk' do
    it 'preserves alpha' do
      expect(Prawn::SVG::Color::RGB.new('000000', 0.5).to_cmyk).to eq Prawn::SVG::Color::CMYK.new([0, 0, 0, 100], 0.5)
      expect(Prawn::SVG::Color::RGB.new('ff0000', 0.5).to_cmyk).to eq Prawn::SVG::Color::CMYK.new([0, 100, 100, 0], 0.5)
    end
  end
end
