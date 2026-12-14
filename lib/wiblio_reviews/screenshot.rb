# frozen_string_literal: true

require "vips"

module WiblioReviews
  class Screenshot
    def self.normalize(encoded)
      raise ArgumentError unless encoded.is_a?(String) && encoded.bytesize <= 2_800_000
      bytes = Base64.strict_decode64(encoded)
      unless bytes.bytesize >= 33 && bytes.start_with?("\x89PNG\r\n\x1a\n".b) &&
               bytes.bytesize <= 2.megabytes
        raise ArgumentError
      end
      width, height = bytes.byteslice(16, 8).unpack("NN")
      raise ArgumentError unless [width, height].all? { |size| (1..2048).cover?(size) }

      image = Vips::Image.pngload_buffer(bytes, access: :sequential, fail_on: :warning)
      image = image.flatten if image.has_alpha?
      clean = image.colourspace(:srgb).pngsave_buffer(strip: true)
      raise ArgumentError if clean.bytesize > 2.megabytes
      Base64.strict_encode64(clean)
    rescue Vips::Error
      raise ArgumentError
    end
  end
end
