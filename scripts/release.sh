#!/bin/sh
set -eu
version=$(plutil -extract CFBundleShortVersionString raw App/Info.plist)
name="CursorAwake-$version-$(uname -m)"
mkdir -p dist .build
work=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$work"' EXIT
root="$work/$name"
app="$root/CursorAwake.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/CursorAwake.icns "$app/Contents/Resources/"
cp -R docs "$root/"
cp App/Info.plist "$app/Contents/"
cp LICENSE README.md "$root/"
compile() {
    swiftc -target "$TARGET" -O -whole-module-optimization -warnings-as-errors -module-cache-path "$work/cache" "$@"
}
compile Core.swift Config.swift Shared.swift App/*.swift -o "$app/Contents/MacOS/CursorAwake"
compile Core.swift Config.swift Shared.swift CLI/main.swift -o "$root/cursorawake"
for item in "$app" "$root/cursorawake"; do
    codesign --force --options runtime --sign "${RELEASE_IDENTITY:--}" "$item"
    codesign --verify --strict "$item"
done
if [ -n "${NOTARY_PROFILE:-}" ]; then
    codesign -dv --verbose=4 "$app" 2>&1 | grep -q '^Authority=Developer ID Application:'
    ditto --norsrc -c -k --keepParent "$root" "$work/submit.zip"
    xcrun notarytool submit "$work/submit.zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    ditto -c -k --keepParent "$root" "$work/$name.zip"
else
    ditto --norsrc -c -k --keepParent "$root" "$work/$name.zip"
fi
ditto -x -k "$work/$name.zip" "$work/check"
extracted="$work/check/$name"
cmp LICENSE "$extracted/LICENSE"
codesign --verify --strict "$extracted/CursorAwake.app"
codesign --verify --strict "$extracted/cursorawake"
for binary in "$extracted/cursorawake" "$extracted/CursorAwake.app/Contents/MacOS/CursorAwake"; do
    actual=$(xcrun vtool -show-build "$binary" | awk '/minos/ {print $2}')
    test "$actual" = "$MACOSX_DEPLOYMENT_TARGET"
done
if [ -n "${NOTARY_PROFILE:-}" ]; then
    xcrun stapler validate "$extracted/CursorAwake.app"
    spctl --assess --type execute "$extracted/CursorAwake.app"
fi
sh Tests/cli.sh "$extracted/cursorawake"
mv "$work/$name.zip" dist/
(cd dist && shasum -a 256 "$name.zip" > "$name.zip.sha256" && shasum -a 256 -c "$name.zip.sha256")
if [ "$(uname -m)" = arm64 ]; then
    sh scripts/cask.sh > "$work/cursorawake.rb"
    ruby -c "$work/cursorawake.rb"
    mv "$work/cursorawake.rb" dist/
fi
