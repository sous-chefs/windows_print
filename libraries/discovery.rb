# frozen_string_literal: true

module WindowsPrintCookbook
  module Helpers
    def discover_driver(root, filename, environment, name: nil, recursive: false)
      raise ArgumentError, 'Discovery requires an INF directory' unless root && !root.empty? && ::File.directory?(root)

      pattern = recursive ? '**/*' : '*'
      matches = Dir.glob(pattern, base: root).flat_map do |relative|
        next [] unless ::File.extname(relative).casecmp?('.inf')
        next [] if filename && !::File.basename(relative).casecmp?(filename)

        path = ::File.join(root, relative)
        next [] unless ::File.file?(path)

        printer_models(path, environment).filter_map do |model|
          [path, model] if name.nil? || name.casecmp?(model)
        end
      end
      raise ArgumentError, 'No matching printer model in INF directory' if matches.empty?
      raise ArgumentError, 'Multiple printer models or packages match. Specify inf_file and driver_name' if matches.size > 1

      matches.first
    end

    def printer_models(path, environment)
      sections = inf_sections(path)
      return [] unless sections['version'].any? { |key, value| key.casecmp?('class') && value.casecmp?('printer') }

      platform = { 'x64' => 'ntamd64', 'x86' => 'ntx86', 'Itanium' => 'ntia64' }.fetch(environment)
      models = sections['manufacturer'].flat_map do |_, value|
        base, *targets = value.downcase.split(',').map(&:strip)
        names = targets.select { |target| target.split('.').first == platform }.map { |target| "#{base}.#{target}" }
        names << base if targets.empty? && environment == 'x86'
        names.flat_map { |section| sections[section].map(&:first) }
      end
      strings = sections['strings'].to_h.transform_keys(&:downcase)
      models.map do |model|
        resolved = model.gsub(/%([^%]+)%/) { strings.fetch(Regexp.last_match(1).downcase) { raise ArgumentError, "Unresolved model in #{path}" } }
        raise ArgumentError, "Unresolved model in #{path}" if resolved.empty? || resolved.include?('%') || resolved.include?('"')

        resolved
      end.uniq(&:downcase)
    end

    def inf_sections(path)
      sections = Hash.new { |hash, key| hash[key] = [] }
      section = nil
      ::File.open(path, 'rb:bom|utf-8:utf-8') do |file|
        file.each_line do |line|
          text = line.sub(/;.*$/, '').strip
          if text.match?(/\A\[.+\]\z/)
            section = text[1...-1].downcase
          elsif section && text.include?('=')
            fields = text.split('=', 2).map { |field| field.strip.sub(/\A"(.*)"\z/, '\1') }
            sections[section] << fields
          end
        end
      end
      sections
    end
  end
end
