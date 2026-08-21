# Finding the Mega Slice application.
#
# Order matters: a path the user chose themselves always wins, then the
# registry key the installer writes, then the places the installer puts things
# by default. Only when all of that fails do we ask.

module ACGI
  module MegaSlice
    module Locator
      PREF_SECTION = "ACGI_MegaSlice".freeze
      PREF_KEY = "app_path".freeze

      # Written by the Inno Setup installer. Its own uninstall key would work
      # too, but that is an implementation detail that changes shape between
      # per-user and per-machine installs.
      REG_KEY = 'Software\ACGI\MegaSlice'.freeze

      def self.windows?
        Sketchup.platform == :platform_win
      end

      def self.app_name
        windows? ? "ACGI Mega Slice.exe" : "ACGI Mega Slice.app"
      end

      def self.saved
        path = Sketchup.read_default(PREF_SECTION, PREF_KEY, "")
        return nil if path.nil? || path.empty?
        exists?(path) ? path : nil
      end

      def self.save(path)
        Sketchup.write_default(PREF_SECTION, PREF_KEY, path)
      end

      def self.forget
        Sketchup.write_default(PREF_SECTION, PREF_KEY, "")
      end

      # A macOS app is a directory, so File.exist? is the test, not File.file?.
      def self.exists?(path)
        return false if path.nil? || path.empty?
        File.exist?(path)
      end

      def self.from_registry
        return nil unless windows?
        begin
          require "win32/registry"
          Win32::Registry::HKEY_CURRENT_USER.open(REG_KEY) do |reg|
            exe = reg["ExePath"] rescue nil
            return exe if exists?(exe)
            root = reg["InstallPath"] rescue nil
            candidate = root ? File.join(root, app_name) : nil
            return candidate if exists?(candidate)
          end
        rescue LoadError, StandardError
          # No registry access, or the key is not there. Not an error - the
          # app may simply be portable, so fall through to the known paths.
        end
        nil
      end

      def self.candidates
        if windows?
          # PrivilegesRequired=lowest means Inno installs to the per-user
          # Programs folder, so that is the first place to look.
          [
            File.join(ENV["LOCALAPPDATA"].to_s, "Programs", "ACGI Mega Slice", app_name),
            File.join(ENV["ProgramFiles"].to_s, "ACGI Mega Slice", app_name),
            File.join(ENV["ProgramFiles(x86)"].to_s, "ACGI Mega Slice", app_name),
          ]
        else
          [
            File.join("/Applications", app_name),
            File.join(ENV["HOME"].to_s, "Applications", app_name),
          ]
        end
      end

      # The app, or nil. Caches nothing: the user may install it while
      # SketchUp is open, and a stale nil would need a restart to clear.
      def self.find
        found = saved
        return found if found
        found = from_registry
        if found
          save(found)
          return found
        end
        candidates.each do |path|
          if exists?(path)
            save(path)
            return path
          end
        end
        nil
      end

      # Ask the user to point at it.
      def self.prompt
        title = "Where is ACGI Mega Slice?"
        if windows?
          path = UI.openpanel(title, ENV["LOCALAPPDATA"].to_s,
                              "ACGI Mega Slice|ACGI Mega Slice.exe||")
        else
          # openpanel cannot select a bundle, which macOS treats as a folder,
          # so point at the binary inside it and walk back up.
          path = UI.openpanel(title, "/Applications", "*.app")
        end
        return nil if path.nil? || path.empty?
        path = path.sub(%r{(\.app)/.*$}, '\1') unless windows?
        return nil unless exists?(path)
        save(path)
        path
      end

      # Two things matter here. The arguments go to spawn as separate
      # strings, so no shell parses them - interpolating a path into a
      # command line would let a quote or an ampersand in a filename run
      # something else. And the child is detached, because system() would
      # block SketchUp until the application was closed again.
      def self.launch(app, file)
        pid = if windows?
                Process.spawn(app, file)
              else
                Process.spawn("open", "-a", app, file)
              end
        Process.detach(pid)
        true
      rescue StandardError => e
        UI.messagebox("Could not start ACGI Mega Slice." + \
                      "\n\n" + e.message)
        false
      end
    end
  end
end
