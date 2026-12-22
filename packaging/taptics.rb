# Copy to Formula/taptics.rb in noelruault/homebrew-tap once v0.1.0 is tagged and the hash below is filled in.
class Taptics < Formula
  desc "Trackpad gestures, window layouts and a hyper key in one menu bar app"
  homepage "https://github.com/noelruault/taptics"
  url "https://github.com/noelruault/taptics/archive/refs/tags/v0.1.0.tar.gz"
  # TODO: replace with the output of: curl -L <url above> | shasum -a 256
  sha256 "REPLACE_WITH_THE_SHA256_OF_THE_RELEASE_TARBALL"
  license "MIT"

  depends_on macos: :sonoma

  uses_from_macos "swift" => :build

  def install
    # Homebrew already runs the build in a sandbox, and SwiftPM cannot start a second one inside it.
    system "swift", "build", "--disable-sandbox", "-c", "release"
    system "scripts/bundle.sh", prefix

    # "open" gives the app its own identity. Started straight from a shell, it would use the terminal's permissions.
    (bin/"taptics").write <<~SH
      #!/bin/bash
      if [ $# -eq 0 ]; then
        exec open "#{opt_prefix}/Taptics.app"
      fi
      exec "#{opt_prefix}/Taptics.app/Contents/MacOS/taptics" "$@"
    SH
  end

  def caveats
    <<~EOS
      Start it with:

        taptics

      Taptics needs Accessibility access to read key presses and to move windows.
      Its window opens until you allow that. Click "Ask macOS" there, then switch Taptics on
      under System Settings > Privacy & Security > Accessibility.

      This build has an ad-hoc signature, so macOS treats every new version as a different app.
      After an upgrade, quit and reopen Taptics. If it waits for permission again, remove it
      from the Accessibility list and allow it once more.
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/taptics --version")
  end
end
