module Prawn::SVG::CSS
  class Stylesheets
    # Percent-encoding, symlinks and file_requests callables can give one file endlessly many paths, which the
    # circular reference check can't catch.
    MAX_IMPORT_DEPTH = 16

    attr_reader :css_parser, :root, :media, :font_face_rules, :issues

    def initialize(css_parser, root, media = :all, resource_loader: nil, work_budget: nil)
      @css_parser = css_parser
      @work_budget = work_budget
      @root = root
      @media = media
      @font_face_rules = []
      @issues = []
      @remote_base_urls = {}.compare_by_identity

      @resource_loader = resource_loader
      install_resource_loader_on_css_parser(resource_loader) if resource_loader
    end

    def load
      load_style_elements
      associate_styles_with_elements(gather_styles)
    end

    private

    def install_resource_loader_on_css_parser(resource_loader)
      issues = @issues
      remote_base_urls = @remote_base_urls
      without_invalid_imports = method(:without_invalid_imports)
      resolve_local = method(:resolve_local)
      import_depth = 0

      css_parser.define_singleton_method(:load_uri!) do |uri, options = {}, _deprecated = nil|
        import_url = uri.to_s
        import_depth += 1

        begin
          if import_depth > MAX_IMPORT_DEPTH
            issues << Prawn::SVG::Issue.new(category: :resource, message: "@import of #{import_url} is nested more than #{MAX_IMPORT_DEPTH} deep")
            return
          end

          return unless circular_reference_check(import_url)

          if Prawn::SVG::UrlLoader.web_url?(options[:base_uri]) && !Prawn::SVG::UrlLoader.web_url?(import_url)
            issues << Prawn::SVG::Issue.new(category: :resource, message: "stylesheet from '#{options[:base_uri]}' may not @import '#{import_url}'")
            return
          end

          src = resource_loader.load(import_url)

          if Prawn::SVG::UrlLoader.web_url?(import_url)
            src = without_invalid_imports.call(src, import_url, "stylesheet from #{import_url}")
            existing = Set.new.compare_by_identity
            each_rule_set { |rule_set, _| existing << rule_set }
            add_block!(src, options.merge(base_uri: import_url))
            each_rule_set { |rule_set, _| remote_base_urls[rule_set] ||= import_url unless existing.include?(rule_set) }
          else
            src = without_invalid_imports.call(src, '', "stylesheet from #{import_url}")
            add_block!(src, options.merge(base_dir: import_url))
          end
        rescue CssParser::CircularReferenceError
          # Silently ignore circular @import references
        rescue Prawn::SVG::Requests::Error => e
          issues << Prawn::SVG::Issue.new(category: :resource, message: "Failed to load @import CSS from #{import_url}: #{e.message}")
        ensure
          import_depth -= 1
        end
      end

      # css_parser calls this for imports in local stylesheets, with base_dir set to the importing stylesheet's URL.
      # Resolving these as URLs would drop any leading '../'.
      css_parser.define_singleton_method(:load_file!) do |path, options = {}, _deprecated = nil|
        load_uri!(resolve_local.call(options[:base_dir], path), options)
      rescue Prawn::SVG::Requests::Error => e
        issues << Prawn::SVG::Issue.new(category: :resource, message: "Failed to load @import CSS from #{path}: #{e.message}")
      end
    end

    def load_style_elements
      REXML::XPath.match(root, '//style').each do |source|
        data = source.texts.map(&:value).join

        if @resource_loader
          css_parser.add_block!(without_invalid_imports(data, '', 'stylesheet'), base_dir: '')
        else
          css_parser.add_block!(data)
        end
      end
    end

    def resolve_local(base_url, path)
      base = Addressable::URI.parse(base_url)
      ref = Addressable::URI.parse(path)

      if base.scheme || ref.scheme || ref.host
        Addressable::URI.join(base, ref).to_s
      else
        (Pathname(base.path).dirname + ref.path).cleanpath.to_s
      end
    rescue ArgumentError => e
      raise Prawn::SVG::Requests::Error, e.message
    end

    # css_parser raises if it can't resolve an @import URL, discarding the rest of the stylesheet, so remove those
    # imports first, cleaning up and resolving them the same way it does.
    def without_invalid_imports(css, base_uri, description)
      css = css.encode('UTF-8', 'UTF-8', invalid: :replace, undef: :replace, replace: ' ')
      css = css.gsub(CssParser::Parser::STRIP_CSS_COMMENTS_RX, '').gsub(CssParser::Parser::STRIP_HTML_COMMENTS_RX, '')
      css.gsub(CssParser::Parser::RE_AT_IMPORT_RULE) do |rule|
        path = Regexp.last_match(1).delete(%('")).strip
        Addressable::URI.join(base_uri.to_s, path)
        rule
      rescue Addressable::URI::InvalidURIError => e
        issues << Prawn::SVG::Issue.new(category: :invalid, message: "#{description} has an invalid @import URL: #{e.message}")
        # Removing the rule entirely could join the text either side of it into a new @import rule.
        ' '
      end
    end

    def gather_styles
      styles = []
      order = 0

      css_parser.each_rule_set(media) do |rule_set, _|
        declarations = []
        rule_set.each_declaration { |*data| declarations << data }

        rule_set.selectors.each do |selector_text|
          if selector_text.strip == '@font-face'
            @font_face_rules << [declarations, @remote_base_urls[rule_set]]
            next
          end
          next if selector_text.lstrip.start_with?('@')

          unless (selector = Prawn::SVG::CSS::SelectorParser.parse(selector_text))
            issues << Prawn::SVG::Issue.new(category: :unsupported, message: "CSS selector '#{selector_text}' could not be parsed")
            next
          end

          specificity = calculate_specificity(selector)
          specificity << order
          order += 1

          styles << [selector, declarations, specificity]
        end
      end

      styles.sort_by(&:last)
    end

    def associate_styles_with_elements(styles)
      return {} if styles.empty?

      matcher = Prawn::SVG::CSS::SelectorMatcher.new(root)
      @work_budget&.record(matcher.size * styles.sum { |selector, _| simple_selector_count(selector) } / 25)

      styles.each_with_object({}) do |(selector, declarations, _), element_styles|
        matcher.match(selector).each do |element|
          (element_styles[element] ||= []).concat declarations
        end
      end
    end

    def simple_selector_count(selector)
      selector.sum { |compound| 1 + compound.sum { |key, values| [:combinator, :name].include?(key) ? 0 : values.length } }
    end

    def calculate_specificity(selector)
      selector.reduce([0, 0, 0]) do |(a, b, c), element|
        [
          a + (element[:id] || []).length,
          b + (element[:class] || []).length + (element[:attribute] || []).length + (element[:pseudo_class] || []).length,
          c + (element[:name] && element[:name] != '*' ? 1 : 0)
        ]
      end
    end
  end
end
