# Menu, toolbar and the export-and-launch action.

require "sketchup.rb"
require "fileutils"

module ACGI
  module MegaSlice
    # Sketchup.require, with no file extension: it is the only loader that can
    # read the encrypted .rbe form Extension Warehouse produces at submission.
    Sketchup.require(File.join(PLUGIN_ROOT, "stl"))
    Sketchup.require(File.join(PLUGIN_ROOT, "locator"))

    ICONS = File.join(PLUGIN_ROOT, "icons").freeze

    def self.export_dir
      base = if Locator.windows?
               ENV["TEMP"] || ENV["TMP"] || File.join(ENV["LOCALAPPDATA"].to_s, "Temp")
             else
               ENV["TMPDIR"] || "/tmp"
             end
      dir = File.join(base, "ACGI Mega Slice")
      FileUtils.mkdir_p(dir) unless File.directory?(dir)
      dir
    end

    def self.model_name(model)
      name = model.title
      name = "Untitled" if name.nil? || name.empty?
      # Anything that would upset a path on either platform.
      name.gsub(/[^0-9A-Za-z._-]+/, "_")
    end

    # Collect either the selection or the whole model, in millimetres.
    def self.gather(model, selection_only)
      if selection_only && !model.selection.empty?
        # A selection made while inside a group or component is expressed in
        # that context's own coordinates, not the model's. edit_transform is
        # what puts it back into world space; starting from identity exports
        # the piece at the wrong place and, under a scaled parent, the wrong
        # size - which is a wrong quote rather than an obvious failure.
        STL.collect(model.selection, model.edit_transform)
      else
        # Deliberately entities rather than active_entities: "whole model"
        # means the whole model even when the user happens to be part-way
        # into editing a group, and the top level is already world space.
        # rubocop:disable SketchupSuggestions/ModelEntities
        STL.collect(model.entities, Geom::Transformation.new)
        # rubocop:enable SketchupSuggestions/ModelEntities
      end
    end

    def self.quote(selection_only)
      model = Sketchup.active_model
      app = Locator.find || offer_to_locate
      return unless app

      triangles = nil
      # One undo-free read of the model; nothing here modifies it.
      Sketchup.status_text = "Mega Slice: collecting geometry..."
      begin
        triangles = gather(model, selection_only)
      ensure
        Sketchup.status_text = ""
      end

      if triangles.nil? || triangles.empty?
        UI.messagebox(
          selection_only ?
            "Nothing to send.\n\nSelect some geometry, or use \"Quote whole " \
            "model\" instead." :
            "This model has no faces to send."
        )
        return
      end

      suffix = selection_only && !model.selection.empty? ? "selection" : "model"
      path = File.join(export_dir, "#{model_name(model)}_#{suffix}.stl")

      Sketchup.status_text = "Mega Slice: writing #{triangles.length} triangles..."
      begin
        count = STL.write(path, triangles)
      rescue StandardError => e
        Sketchup.status_text = ""
        UI.messagebox("Could not write the STL:\n\n#{e.message}")
        return
      end
      Sketchup.status_text = ""

      # A short file means the write was cut off - better to say so than to
      # open the app on a truncated model.
      actual = File.size(path)
      if actual != STL.expected_bytes(count)
        UI.messagebox(
          "The exported file is the wrong size: #{actual} bytes for #{count} " \
          "triangles, expected #{STL.expected_bytes(count)}.\n\nNot opening it."
        )
        return
      end

      Locator.launch(app, path)
      Sketchup.status_text =
        "Sent #{count} triangles to ACGI Mega Slice."
    end

    # Only ever open https. A page address is the one piece of this that is
    # edited by hand before release, and http would send someone to an
    # unauthenticated download of a paid application.
    def self.open_page(url, what)
      if url.nil? || url.empty?
        UI.messagebox("No #{what} address is set in this build.")
      elsif !url.start_with?("https://")
        UI.messagebox("Refusing to open #{what}: #{url}" + "\n" +
                      "Only https addresses are opened.")
      else
        UI.openURL(url)
      end
    end

    def self.download_page
      open_page(DOWNLOAD_URL, "download page")
    end

    # This opens a page and stops there. Downloading and installing the
    # application from inside the extension is not allowed - Extension
    # Warehouse treats it as bypassing review.
    def self.offer_to_locate
      body =
        "ACGI Mega Slice was not found on this computer.\n\n" \
        "This extension is a free bridge to the ACGI Mega Slice " \
        "application, which does the splitting and the pricing and is " \
        "installed separately.\n\n" \
        "Yes  -  open the download page\n" \
        "No  -  it is already installed, let me point at it\n" \
        "Cancel  -  do nothing"
      case UI.messagebox(body, MB_YESNOCANCEL)
      when IDYES
        download_page
        nil
      when IDNO
        Locator.prompt
      else
        nil
      end
    end

    # Proves the export path end to end without needing a model: builds a
    # 20 mm cube, writes it, and checks the file back. Worth having because a
    # unit or winding mistake produces a plausible-looking file that quotes
    # the wrong object.
    def self.self_test
      corners = [
        [0, 0, 0], [20, 0, 0], [20, 20, 0], [0, 20, 0],
        [0, 0, 20], [20, 0, 20], [20, 20, 20], [0, 20, 20]
      ]
      # Wound so every normal faces outward. Inward-wound triangles produce a
      # file that is watertight and the right size but reads as a void.
      faces = [
        [0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7],
        [0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5],
        [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7]
      ]
      triangles = faces.map { |f| f.map { |i| corners[i].map(&:to_f) } }
      path = File.join(export_dir, "selftest_cube.stl")
      count = STL.write(path, triangles)
      size = File.size(path)
      ok = (count == 12) && (size == STL.expected_bytes(12))

      # Read it back and confirm the header, count and extent survived.
      data = File.open(path, "rb") { |f| f.read }
      stored = data[80, 4].unpack("V").first
      first = data[84, 48].unpack("e12")
      ok &&= (stored == 12)
      ok &&= ((first[3..11].max - 20.0).abs < 0.001)

      inches = Geom::Transformation.new
      one_inch = STL.to_mm(Geom::Point3d.new(1.0, 0, 0).transform(inches))[0]
      unit_ok = (one_inch - 25.4).abs < 0.0001

      UI.messagebox(
        "ACGI Mega Slice bridge self-test\n\n" \
        "Triangles written : #{count} (expected 12)\n" \
        "File size         : #{size} bytes (expected #{STL.expected_bytes(12)})\n" \
        "Count in header   : #{stored}\n" \
        "Cube extent       : #{first[3..11].max.round(3)} mm (expected 20.0)\n" \
        "1 inch converts to: #{STL.to_mm(Geom::Point3d.new(1.0, 0, 0))[0].round(4)} mm " \
        "(expected 25.4)\n\n" \
        "#{ok && unit_ok ? 'PASS' : 'FAIL'}\n\n#{path}"
      )
    end

    def self.about
      app = Locator.find
      UI.messagebox(
        "ACGI Mega Slice bridge #{VERSION}\n\n" \
        "Application: #{app || 'not found'}\n" \
        "Exports to : #{export_dir}\n\n" \
        "This extension is free. It sends the selection to the ACGI Mega " \
        "Slice application, sold separately, which splits models too big " \
        "the build plate and prices the print.\n\n" \
        "Geometry is exported in millimetres; groups, components and mirrored " \
        "copies are flattened to world space." + "\n\n" +
        "Support: " + (SUPPORT_EMAIL.empty? ? "not set" : SUPPORT_EMAIL) + "\n" +
        "Documentation: " + (SUPPORT_URL.empty? ? "not set" : SUPPORT_URL)
      )
    end

    # Vector where SketchUp supports it - SVG on Windows, PDF on macOS - so
    # the toolbar stays sharp on a HiDPI display. The sized PNGs stay in the
    # package as a fallback for anything that will not take the vector.
    def self.icon(base, size)
      vector = File.join(ICONS, base + (Locator.windows? ? ".svg" : ".pdf"))
      return vector if File.exist?(vector)
      File.join(ICONS, "#{base}_#{size}.png")
    end

    unless file_loaded?(__FILE__)
      menu = UI.menu("Plugins").add_submenu("ACGI Mega Slice")

      cmd_selection = UI::Command.new("Quote selection") { quote(true) }
      cmd_selection.tooltip = "Quote selection in Mega Slice"
      cmd_selection.status_bar_text =
        "Export the selected geometry and open it in ACGI Mega Slice."
      cmd_selection.small_icon = icon("megaslice", 24)
      cmd_selection.large_icon = icon("megaslice", 32)

      cmd_model = UI::Command.new("Quote whole model") { quote(false) }
      cmd_model.tooltip = "Quote whole model in Mega Slice"
      cmd_model.status_bar_text =
        "Export everything visible and open it in ACGI Mega Slice."
      cmd_model.small_icon = icon("megaslice_all", 24)
      cmd_model.large_icon = icon("megaslice_all", 32)

      menu.add_item(cmd_selection)
      menu.add_item(cmd_model)
      menu.add_separator
      menu.add_item("Locate Mega Slice...") do
        path = Locator.prompt
        UI.messagebox(path ? "Using:\n\n#{path}" : "Nothing chosen.")
      end
      menu.add_item("Get ACGI Mega Slice...") { download_page }
      menu.add_item("Support and documentation...") do
        open_page(SUPPORT_URL, "documentation")
      end
      menu.add_item("Run self-test") { self_test }
      menu.add_item("About") { about }

      toolbar = UI::Toolbar.new("ACGI Mega Slice")
      toolbar.add_item(cmd_selection)
      toolbar.add_item(cmd_model)
      toolbar.restore

      # Right-click on a selection is where this is actually reached for.
      UI.add_context_menu_handler do |context_menu|
        unless Sketchup.active_model.selection.empty?
          context_menu.add_item("Quote in Mega Slice") { quote(true) }
        end
      end

      file_loaded(__FILE__)
    end
  end
end
