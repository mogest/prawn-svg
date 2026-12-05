require 'spec_helper'

RSpec.describe Prawn::SVG::Attributes::ClipPath do
  let(:font_registry) { Prawn::SVG::FontRegistry.new('Helvetica' => { normal: nil }) }
  let(:document) { Prawn::SVG::Document.new(svg, [800, 600], {}, font_registry: font_registry) }
  let(:element) { Prawn::SVG::Elements::Root.new(document, document.root, []) }
  let(:flattened_calls) { flatten_calls(element.base_calls) }

  before { element.process }

  describe 'clip-rule' do
    context 'with default clip-rule (nonzero) and single child' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="c1">
                <circle cx="100" cy="100" r="50"/>
              </clipPath>
            </defs>
            <rect width="200" height="200" fill="red" clip-path="url(#c1)"/>
          </svg>
        SVG
      end

      it 'generates a clip call without clip_rule' do
        clip_call = flattened_calls.detect { |c| c[0] == 'clip' }
        expect(clip_call).to eq ['clip', [], {}]
      end
    end

    context 'with clip-rule="evenodd" on single-child clipPath' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="c1" clip-rule="evenodd">
                <path d="M100,10 L40,198 L190,78 L10,78 L160,198 Z"/>
              </clipPath>
            </defs>
            <rect width="200" height="200" fill="red" clip-path="url(#c1)"/>
          </svg>
        SVG
      end

      it 'generates a clip call with even_odd clip_rule' do
        clip_call = flattened_calls.detect { |c| c[0] == 'clip' }
        expect(clip_call).to eq ['clip', [], { clip_rule: :even_odd }]
      end
    end

    context 'with clip-rule="evenodd" on multi-child clipPath' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="c1" clip-rule="evenodd">
                <circle cx="100" cy="100" r="80"/>
                <circle cx="100" cy="100" r="40"/>
              </clipPath>
            </defs>
            <rect width="200" height="200" fill="red" clip-path="url(#c1)"/>
          </svg>
        SVG
      end

      it 'uses nonzero to preserve correct union semantics' do
        clip_call = flattened_calls.detect { |c| c[0] == 'clip' }
        expect(clip_call).to eq ['clip', [], {}]
      end
    end

    context 'with clip-rule inherited from parent group on single-child clipPath' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <g clip-rule="evenodd">
                <clipPath id="c1">
                  <path d="M100,10 L40,198 L190,78 L10,78 L160,198 Z"/>
                </clipPath>
              </g>
            </defs>
            <rect width="200" height="200" fill="red" clip-path="url(#c1)"/>
          </svg>
        SVG
      end

      it 'inherits evenodd from the parent group' do
        clip_call = flattened_calls.detect { |c| c[0] == 'clip' }
        expect(clip_call).to eq ['clip', [], { clip_rule: :even_odd }]
      end
    end
  end

  describe 'clipPathUnits' do
    context 'with clipPathUnits="userSpaceOnUse" (default)' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="c1">
                <rect x="10" y="10" width="80" height="80"/>
              </clipPath>
            </defs>
            <rect x="0" y="0" width="100" height="100" fill="red" clip-path="url(#c1)"/>
          </svg>
        SVG
      end

      it 'uses the clip path coordinates as-is' do
        rect_call = flattened_calls.detect { |c| c[0] == 'rectangle' }
        expect(rect_call).not_to be_nil
      end
    end

    context 'with clipPathUnits="objectBoundingBox"' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="c1" clipPathUnits="objectBoundingBox">
                <rect x="0" y="0" width="0.5" height="1"/>
              </clipPath>
            </defs>
            <rect x="50" y="50" width="100" height="80" fill="red" clip-path="url(#c1)"/>
          </svg>
        SVG
      end

      it 'scales clip path coordinates to the element bounding box' do
        # The clipped rect is at x=50, y=50, w=100, h=80
        # In Prawn coords: left=50, top=150, right=150, bottom=70
        # The clip rect is x=0..0.5, y=0..1 in objectBoundingBox
        # So it should map to: x=50..100, y=70..150 (left half of the element)
        rect_calls = flattened_calls.select { |c| c[0] == 'rectangle' }
        clip_rect = rect_calls.first
        expect(clip_rect).not_to be_nil
        _, width, height = clip_rect[1]
        expect(width).to be_within(0.01).of(50.0) # 0.5 * 100
        expect(height).to be_within(0.01).of(80.0) # 1.0 * 80
      end
    end

    context 'with clipPathUnits="objectBoundingBox" on element without bounding box' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="c1" clipPathUnits="objectBoundingBox">
                <rect x="0" y="0" width="0.5" height="1"/>
              </clipPath>
            </defs>
            <g clip-path="url(#c1)">
              <rect width="100" height="100" fill="red"/>
            </g>
          </svg>
        SVG
      end

      it 'skips the clip path and adds a warning' do
        expect(document.warnings).to include(
          'clipPath with clipPathUnits="objectBoundingBox" requires element to have a bounding box'
        )
      end
    end

    context 'with clipPathUnits="objectBoundingBox" using a circle' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="c1" clipPathUnits="objectBoundingBox">
                <circle cx="0.5" cy="0.5" r="0.5"/>
              </clipPath>
            </defs>
            <rect x="0" y="0" width="200" height="200" fill="red" clip-path="url(#c1)"/>
          </svg>
        SVG
      end

      it 'scales the circle to the element bounding box' do
        clip_call = flattened_calls.detect { |c| c[0] == 'clip' }
        expect(clip_call).not_to be_nil
      end
    end
  end

  describe 'text in clip paths' do
    context 'with text inside a clipPath' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="textClip">
                <text x="10" y="50" font-size="40">Hello</text>
              </clipPath>
            </defs>
            <rect width="200" height="200" fill="red" clip-path="url(#textClip)"/>
          </svg>
        SVG
      end

      it 'uses a soft_mask instead of a clip call' do
        clip_call = flattened_calls.detect { |c| c[0] == 'clip' }
        expect(clip_call).to be_nil

        mask_call = flattened_calls.detect { |c| c[0] == 'soft_mask' }
        expect(mask_call).not_to be_nil
      end

      it 'generates an svg:render call for the text element' do
        render_call = flattened_calls.detect { |c| c[0] == 'svg:render' }
        expect(render_call).not_to be_nil
      end

      it 'does not produce any warnings' do
        expect(document.warnings).to be_empty
      end
    end

    context 'with text and shapes mixed in a clipPath' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs>
              <clipPath id="mixedClip">
                <text x="10" y="50" font-size="40">Hello</text>
                <circle cx="100" cy="100" r="50"/>
              </clipPath>
            </defs>
            <rect width="200" height="200" fill="red" clip-path="url(#mixedClip)"/>
          </svg>
        SVG
      end

      it 'uses soft_mask when text is present' do
        clip_call = flattened_calls.detect { |c| c[0] == 'clip' }
        expect(clip_call).to be_nil

        mask_call = flattened_calls.detect { |c| c[0] == 'soft_mask' }
        expect(mask_call).not_to be_nil
      end
    end
  end

  describe 'clipPath content' do
    let(:clip_calls) do
      flattened_calls.drop_while { |c| c[0] != 'save_graphics_state' }.take_while { |c| c[0] != 'clip' }.map(&:first)
    end

    context 'with opacity and a hidden child' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <g opacity="0.5">
              <clipPath id="c">
                <rect width="10" height="10" opacity="0.5"/>
                <circle cx="50" cy="50" r="5" visibility="hidden"/>
              </clipPath>
            </g>
            <rect width="200" height="200" clip-path="url(#c)"/>
          </svg>
        SVG
      end

      it 'ignores the opacity, leaves out the hidden child, and builds the path without saving graphics state' do
        expect(clip_calls).to eq %w[save_graphics_state rectangle]
      end
    end

    context 'with painted children' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <clipPath id="c">
              <rect width="10" height="10" fill="red" stroke="blue" stroke-width="2"/>
              <circle cx="50" cy="50" r="5" style="fill: #000"/>
            </clipPath>
            <rect width="200" height="200" clip-path="url(#c)"/>
          </svg>
        SVG
      end

      it 'builds the path without paint or saving graphics state' do
        expect(clip_calls).to eq %w[save_graphics_state rectangle circle]
      end
    end

    context 'with only hidden children' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <clipPath id="c" visibility="hidden"><rect width="10" height="10"/></clipPath>
            <rect width="200" height="200" clip-path="url(#c)"/>
            <circle cx="5" cy="5" r="5"/>
          </svg>
        SVG
      end

      it "doesn't draw the clipped element" do
        expect(flattened_calls.map(&:first)).not_to include 'rectangle'
        expect(flattened_calls.map(&:first)).to include 'circle'
      end
    end

    context 'with a visible child in a hidden group' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <clipPath id="c">
              <g visibility="hidden"><rect width="10" height="10" visibility="visible"/></g>
            </clipPath>
            <rect width="200" height="200" clip-path="url(#c)"/>
          </svg>
        SVG
      end

      it 'clips to the child without changing opacity' do
        expect(clip_calls).to eq %w[save_graphics_state rectangle]
      end
    end

    context 'with an offset use of empty content' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <defs><g id="r"/></defs>
            <clipPath id="c">
              <use href="#r" x="50"/>
              <rect width="10" height="10"/>
            </clipPath>
            <rect width="200" height="200" clip-path="url(#c)"/>
          </svg>
        SVG
      end

      it 'keeps the saves that scope the offset' do
        expect(clip_calls).to eq %w[save_graphics_state save translate save restore restore save rectangle restore]
      end
    end

    context 'with a transformed child' do
      let(:svg) do
        <<~SVG
          <svg width="200" height="200">
            <clipPath id="c">
              <rect width="10" height="10"/>
              <rect width="10" height="10" transform="rotate(10)"/>
            </clipPath>
            <rect width="200" height="200" clip-path="url(#c)"/>
          </svg>
        SVG
      end

      it 'keeps the saves that scope the transform' do
        expect(clip_calls).to eq %w[save_graphics_state save rectangle restore save transformation_matrix rectangle restore]
      end
    end
  end

  describe 'a clipPath with objectBoundingBox units that references itself' do
    let(:svg) do
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" width="10" height="10">
          <clipPath id="c" clipPathUnits="objectBoundingBox"><rect width="1" height="1" clip-path="url(#c)"/></clipPath>
          <rect width="10" height="10" clip-path="url(#c)"/>
        </svg>
      SVG
    end

    it 'skips the content that references it and reports an invalid issue' do
      expect(document.issues).to eq [Prawn::SVG::Issue.new(category: :invalid, message: '<clipPath> references itself')]
    end
  end
end
