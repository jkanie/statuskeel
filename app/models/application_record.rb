class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Rails writes the values of an INSERT or UPDATE into the SQL text, and SQLite reads that text only up to a
  # NUL character (U+0000). A value that held one, such as in a monitor's name, made the save fail with 500.
  validate :no_nul_characters

  private
    def no_nul_characters
      attributes.each do |name, value|
        errors.add(name, "must not hold a NUL character") if value.is_a?(String) && value.include?("\0")
      end
    end
end
