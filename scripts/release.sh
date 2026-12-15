#!/bin/sh
set -eu
case "${1:-}" in
    local)
        RELEASE_IDENTITY=-
        NOTARY_PROFILE=
        ;;
    preflight|release)
        : "${RELEASE_IDENTITY:?Set RELEASE_IDENTITY to a Developer ID Application identity}"
        : "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
        if [ "$RELEASE_IDENTITY" = - ]; then
            echo "Ad hoc signing is only available with make package" >&2
            exit 1
        fi
        if [ "$1" = preflight ]; then exit 0; fi
        ;;
    *) echo "Use make package or make release" >&2; exit 1 ;;
esac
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
    if [ "$1" = release ]; then
        codesign --force --options runtime --timestamp --sign "$RELEASE_IDENTITY" "$item"
        codesign -dv --verbose=4 "$item" 2>&1 | grep -q '^Authority=Developer ID Application:'
    else
        codesign --force --options runtime --sign - "$item"
    fi
    codesign --verify --strict "$item"
done
if [ -n "${NOTARY_PROFILE:-}" ]; then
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
