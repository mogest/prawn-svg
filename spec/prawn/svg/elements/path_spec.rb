require 'spec_helper'

describe Prawn::SVG::Elements::Path do
  let(:source) { double(name: 'path', attributes: {}) }
  let(:state) { Prawn::SVG::State.new }
  let(:document) { double(add_issue: nil) }
  let(:path) { Prawn::SVG::Elements::Path.new(document, source, [], state) }

  before do
    allow(path).to receive(:attributes).and_return('d' => d)
  end

  describe 'command parsing' do
    context 'with a valid path' do
      let(:d) { 'm12.34 -56.78 1 2M4 5 12-34 -.5.7+3 2.3e3 4e4 4e+4 L31,-2e-5L  6,7 Z ZZa50 50 0 100 100' }

      it 'correctly parses' do
        calls = []
        allow(path).to receive(:parse_path_command) { |*args| calls << args }
        path.parse

        expect(calls).to eq [
          ['m', [[12.34, -56.78], [1, 2]]],
          ['M', [[4, 5], [12, -34], [-0.5, 0.7], [3, 2.3e3], [4e4, 4e4]]],
          ['L', [[31, -2e-5]]],
          ['L', [[6, 7]]],
          ['Z', []],
          ['Z', []],
          ['Z', []],
          ['a', [[50, 50, 0, 1, 0, 0, 100]]]
        ]
      end
    end

    context 'with m and M commands' do
      let(:d) { 'M 1,2 3,4 m 5,6 7,8' }

      it 'treats subsequent points to m/M command as relative/absolute depending on command' do
        [
          ['M', [[1, 2], [3, 4]]],
          ['L', [[3, 4]]],
          ['m', [[5, 6], [7, 8]]],
          ['l', [[7, 8]]]
        ].each do |args|
          expect(path).to receive(:parse_path_command).with(*args).and_call_original
        end

        path.parse
      end
    end

    context 'with numbers after a closepath' do
      let(:d) { 'M0 0 L1 1 Z1 2 L3 3' }

      it 'stops parsing after the closepath' do
        calls = []
        allow(path).to receive(:parse_path_command) { |*args| calls << args }
        path.parse

        expect(calls).to eq [['M', [[0, 0]]], ['L', [[1, 1]]], ['Z', []]]
        expect(document).to have_received(:add_issue).with(:invalid, /Invalid path data/)
      end
    end

    context 'with a number outside the single-precision range' do
      let(:d) { 'M1 2. L3 4 L1e39 5 L6 7' }

      it 'stops parsing at the command' do
        calls = []
        allow(path).to receive(:parse_path_command) { |*args| calls << args }
        path.parse

        expect(calls).to eq [['M', [[1, 2]]], ['L', [[3, 4]]]]
        expect(document).to have_received(:add_issue).with(:invalid, /Invalid path data/)
      end
    end

    context 'with path data not starting with a moveto' do
      let(:d) { 'L 1 1' }

      it 'raises' do
        expect { path.parse }.to raise_error(Prawn::SVG::Elements::Base::SkipElementError, /must begin with a moveto/)
      end
    end

    context 'with an empty path' do
      let(:d) { '' }

      it 'correctly parses' do
        expect(path).not_to receive(:run_path_command)
        path.parse
      end
    end

    context 'with a path with invalid characters' do
      let(:d) { 'M 10 % 20' }

      it 'renders nothing and adds an issue' do
        path.parse
        expect(path.commands).to eq []
        expect(document).to have_received(:add_issue).with(:invalid, /Invalid path data/)
      end
    end

    context 'with a path with numerical data before a command letter' do
      let(:d) { '10 M 20 30' }

      it 'renders nothing and adds an issue' do
        path.parse
        expect(path.commands).to eq []
        expect(document).to have_received(:add_issue).with(:invalid, /Invalid path data/)
      end
    end

    move = Prawn::SVG::Pathable::Move.new([0, 0])
    line = Prawn::SVG::Pathable::Line
    close = Prawn::SVG::Pathable::Close.new([0, 0])
    {
      'M0 0 L10 10 #'                      => [move, line.new([10, 10])],
      'M0 0 L5 5 Z,'                       => [move, line.new([5, 5]), close],
      'M0 0 L5 5 Z1'                       => [move, line.new([5, 5]), close],
      'M0 0 L5 5 6'                        => [move, line.new([5, 5])],
      'M0 0 L5'                            => [move],
      "M0 0 L5 5 #\nL6 6"                  => [move, line.new([5, 5])],
      "M0 0 A1 1 0 2 1 5 5\n1 1 0 0 1 6 6" => [move]
    }.each do |data, expected|
      context "with invalid path data #{data.inspect}" do
        let(:d) { data }

        it 'renders up to the error and adds an issue' do
          path.parse
          expect(path.commands).to eq expected
          expect(document).to have_received(:add_issue).with(:invalid, /Invalid path data/)
        end
      end
    end

    context 'with valid path data' do
      let(:d) { 'M0 0 L5 5 Z ' }

      it 'does not add an issue' do
        path.parse
        expect(document).not_to have_received(:add_issue)
      end
    end
  end

  context 'when given an M path' do
    subject do
      path.parse
      path.commands
    end

    context 'with typical arguments' do
      let(:d) { 'M 100 200 M 200 300 m 10 20' }

      it 'issues a move command' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Move.new([200.0, 300.0]),
          Prawn::SVG::Elements::Path::Move.new([210.0, 320.0])
        ]
      end
    end

    context 'with only one argument' do
      let(:d) { 'M 100 200 M 100' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end

    context 'with no arguments' do
      let(:d) { 'M 100 200 M' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end
  end

  context 'when given an L path' do
    subject do
      path.parse
      path.commands
    end

    context 'with typical arguments' do
      let(:d) { 'M 100 200 L 200 300 l 10 20' }

      it 'issues a line command' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Line.new([200.0, 300.0]),
          Prawn::SVG::Elements::Path::Line.new([210.0, 320.0])
        ]
      end
    end

    context 'with only one argument' do
      let(:d) { 'M 100 200 L 100' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end
  end

  context 'when given a C path' do
    subject do
      path.parse
      path.commands
    end

    context 'with typical arguments' do
      let(:d) { 'M 100 200 C 10 20 30 40 200 300' }

      it 'issues a curve command' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Curve.new([200.0, 300.0], [10, 20], [30, 40])
        ]
      end
    end

    context 'with incomplete arguments' do
      let(:d) { 'M 100 200 C 10 20 30 40 50' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end
  end

  context 'when given an S path' do
    subject do
      path.parse
      path.commands
    end

    context 'with typical arguments' do
      let(:d) { 'M 100 200 S 30 40 200 300' }

      it 'issues a curve command' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Curve.new([200.0, 300.0], [100, 200], [30, 40])
        ]
      end
    end

    context 'with incomplete arguments' do
      let(:d) { 'M 100 200 S 30 40 50' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end
  end

  context 'when given a Q path' do
    subject do
      path.parse
      path.commands
    end

    context 'with typical arguments' do
      let(:d) { 'M 0 0 Q 600 300 300 600' }

      it 'issues a curve command' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([0, 0]),
          Prawn::SVG::Elements::Path::Curve.new([300.0, 600.0], [400, 200], [500, 400])
        ]
      end
    end

    context 'with incomplete arguments' do
      let(:d) { 'M 100 200 Q 30 40 50' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end
  end

  context 'when given a T path' do
    subject do
      path.parse
      path.commands
    end

    context 'with typical arguments' do
      let(:d) { 'M 0 0 T 300 600' }

      it 'issues a curve command' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([0, 0]),
          Prawn::SVG::Elements::Path::Curve.new([300.0, 600.0], [0, 0], [100, 200])
        ]
      end
    end

    context 'with incomplete arguments' do
      let(:d) { 'M 100 200 T 30' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end
  end

  context 'when given an A path' do
    subject do
      path.parse
      path.commands
    end

    context 'that is pretty normal' do
      let(:d) { 'M 100 200 A 10 10 0 0 1 200 200' }

      it 'uses bezier curves to approximate an arc path' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Curve.new([150.0, 150.0], [100.0, 172.57081148225683],
            [122.57081148225683, 150.0]),
          Prawn::SVG::Elements::Path::Curve.new([200.0, 200.0], [177.42918851774317, 150.0],
            [200.0, 172.57081148225683])
        ]
      end
    end

    context 'with an identical start and end point' do
      let(:d) { 'M 100 200 A 30 30 0 0 1 100 200' }

      it 'ignores the path' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end

    context 'with an rx of 0' do
      let(:d) { 'M 100 200 A 0 10 0 0 1 200 200' }

      it 'substitutes a line_to' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Line.new([200.0, 200.0])
        ]
      end
    end

    context 'with an rx and ry of 0' do
      let(:d) { 'M 100 200 A 0 0 0 0 1 200 200' }

      it 'substitutes a line_to' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Line.new([200.0, 200.0])
        ]
      end
    end

    context 'with an implicit arc following an rx of 0' do
      let(:d) { 'M0 0 A0 0 0 0 1 50 50 20 20 0 0 1 100 100' }

      it 'substitutes a line_to and then draws the arc' do
        expect(subject.length).to be > 2
        expect(subject[0..1]).to eq [
          Prawn::SVG::Elements::Path::Move.new([0.0, 0.0]),
          Prawn::SVG::Elements::Path::Line.new([50.0, 50.0])
        ]
        expect(subject[2..]).to all(be_a(Prawn::SVG::Elements::Path::Curve))
        expect(subject.last.destination).to eq [100.0, 100.0]
      end
    end

    context 'with an implicit arc following an identical start and end point' do
      let(:d) { 'M 100 200 A 30 30 0 0 1 100 200 0 10 0 0 1 200 200' }

      it 'omits the first arc and draws the second' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Line.new([200.0, 200.0])
        ]
      end
    end

    context 'with an ry of 0' do
      let(:d) { 'M 100 200 A 10 0 0 0 1 200 200' }

      it 'substitutes a line_to' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0]),
          Prawn::SVG::Elements::Path::Line.new([200.0, 200.0])
        ]
      end
    end

    context 'with incomplete arguments' do
      let(:d) { 'M 100 200 A 10 20 30 L 10 20' }

      it 'bails out' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 200.0])
        ]
      end
    end

    context 'with highly-compressed flags' do
      let(:d) { 'M100,100a50 50 0 100 100' }

      it 'correctly parses them' do
        expect(subject).to eq [
          Prawn::SVG::Elements::Path::Move.new([100.0, 100.0]),
          Prawn::SVG::Elements::Path::Curve.new([50.0, 150.0], [72.57081148225683, 100.0], [50.0, 122.57081148225683]),
          Prawn::SVG::Elements::Path::Curve.new([99.99999999999999, 200.0], [50.0, 177.42918851774317],
            [72.57081148225681, 200.0])
        ]
      end
    end
  end
end
