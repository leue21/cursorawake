#!/bin/sh
set -eu
version=$(plutil -extract CFBundleShortVersionString raw App/Info.plist)
repo=${GITHUB_REPOSITORY:-leue21/cursorawake}
zip="dist/CursorAwake-$version-arm64.zip"
test -f "$zip"
hash=$(shasum -a 256 "$zip" | awk '{print $1}')
cat <<RUBY
cask "cursorawake" do
  version "$version"
  sha256 "$hash"

  url "https://github.com/$repo/releases/download/v#{version}/CursorAwake-#{version}-arm64.zip"
  name "CursorAwake"
  desc "Menu bar sleep prevention and pointer session controls"
  homepage "https://github.com/$repo"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "CursorAwake-#{version}-arm64/CursorAwake.app"
  binary "CursorAwake-#{version}-arm64/cursorawake"

  zap trash: [
    "~/.config/cursorawake",
    "~/Library/Preferences/local.cursorawake.app.plist",
  ]
end
RUBY
