# ACGI Mega Slice - SketchUp bridge.
#
# Registers the extension. SketchUp requires this loader to sit at the top
# level of the .rbz with the real code in a folder beside it, so this file
# stays deliberately thin - anything that can fail belongs in main.rb, where a
# failure disables the extension instead of breaking SketchUp's startup.

require "sketchup.rb"
require "extensions.rb"

module ACGI
  module MegaSlice
    # __FILE__ arrives in the system codepage on Windows, so a user name with
    # a non-ASCII character in it produces a path that cannot be opened. The
    # dup is needed because __FILE__ is frozen.
    PLUGIN_DIR = File.dirname(__FILE__.dup.force_encoding("UTF-8")).freeze
    PLUGIN_ROOT = File.join(PLUGIN_DIR, "acgi_megaslice").freeze
    VERSION = "1.15.0".freeze

    # Where to send someone who does not have the application yet.
    #
    # This extension is free and does nothing on its own - it is a bridge to
    # the ACGI Mega Slice application, which is paid and installed separately.
    # Extension Warehouse allows that, but only if the user is told where to
    # get the dependency: dependencies must be packaged with the extension or
    # else it must "provide clear guidance for users telling them how to
    # download and install them". Opening a page is that guidance. Fetching
    # and installing from here is NOT allowed - the store treats it as
    # bypassing review.
    #
    # SET THIS before submitting. While it is empty the app-missing dialog
    # explains the situation rather than offering a dead link.
    DOWNLOAD_URL = "https://www.acgi.site/software-solutions".freeze

    # Extension Warehouse requires support and documentation details. Fill
    # these in before submitting; the About dialog shows whatever is set and
    # says so plainly when nothing is.
    SUPPORT_URL = "https://github.com/ACGI-LTD/megaslice".freeze
    SUPPORT_EMAIL = "arch.andreev@acgi.site".freeze

    unless file_loaded?(__FILE__)
      extension = SketchupExtension.new(
        "ACGI Mega Slice", File.join(PLUGIN_ROOT, "main")
      )
      extension.version = VERSION
      extension.creator = "ACGI"
      extension.copyright = "ACGI"
      extension.description =
        "Free bridge to the ACGI Mega Slice application (sold separately). " \
        "Sends the selection there, where models too big for the build " \
        "plate are split into printable pieces and priced."
      Sketchup.register_extension(extension, true)
      file_loaded(__FILE__)
    end
  end
end
