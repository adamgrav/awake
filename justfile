set dotenv-load := true
set shell := ["bash", "-euo", "pipefail", "-c"]

# Show available recipes
default:
    @just --list

# Build in debug
build:
    swift build

# Build Awake.app into .build
app:
    swift build -c release --product Awake
    rm -rf .build/Awake.app
    mkdir -p .build/Awake.app/Contents/MacOS
    cp "$(swift build -c release --show-bin-path)/Awake" .build/Awake.app/Contents/MacOS/
    cp App/Info.plist .build/Awake.app/Contents/
    /usr/bin/codesign --force --sign "${AWAKE_SIGNING_IDENTITY:--}" .build/Awake.app

# Build and open Awake.app, quitting a running copy first
run: app
    pkill -x Awake || true
    /usr/bin/open .build/Awake.app

# Release a version (e.g. 0.2.0): set it in Info.plist, commit, tag and push; CI then
# builds Awake.zip and publishes the GitHub Release
release version:
    [[ "{{ version }}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Versions look like 1.2.3" >&2; exit 1; }
    [ "$(git branch --show-current)" = main ] || { echo "Release from main" >&2; exit 1; }
    [ -z "$(git status --porcelain)" ] || { echo "Commit or stash your changes first" >&2; exit 1; }
    ! git rev-parse -q --verify "refs/tags/v{{ version }}" >/dev/null || { echo "v{{ version }} is already tagged" >&2; exit 1; }
    build=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' App/Info.plist) && /usr/libexec/PlistBuddy -c 'Set CFBundleShortVersionString {{ version }}' -c "Set CFBundleVersion $((build + 1))" App/Info.plist
    git commit -q -m "Release {{ version }}" App/Info.plist
    git tag -a "v{{ version }}" -m "Awake {{ version }}"
    git push --atomic origin main "v{{ version }}"

# Build, formatting and file hooks
check: build
    swift-format lint --strict --recursive Package.swift Sources
    nix flake check

# Apply formatting
format:
    swift-format format --in-place --recursive Package.swift Sources
    nixfmt flake.nix
