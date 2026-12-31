#!/usr/bin/env bash
# Builds an unsigned tvOS IPA for Signulous / sideload tools:
#   build/EnglobeD.ipa
#
#   bash scripts/make-ipa.sh
#   BUNDLE_ID=com.example.tv bash scripts/make-ipa.sh
#   HEIGHT_CHANNELS=on bash scripts/make-ipa.sh
#
# Version from release tags (v0.1.0 → 0.1.0); build number = commit count.
# APP_VERSION / BUILD_NUMBER override. RELEASE_TAG is set by the workflow on tag builds.
#
# Needs Xcode 27+ with an SDK supporting the tvOS 26.6 deployment target, and XcodeGen. AetherEngine 7.87.0 is pinned in Packages/AetherEngine*. No secrets in the repo.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
cd "$here"

if [ -z "${APP_VERSION:-}" ] && [ -n "${RELEASE_TAG:-}" ]; then
  APP_VERSION="${RELEASE_TAG#v}"
fi
if [ -z "${APP_VERSION:-}" ]; then
  tag=$(git describe --tags --exact-match --match 'v[0-9]*' 2>/dev/null \
    || git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)
  APP_VERSION="${tag#v}"
fi
if [ -z "${APP_VERSION:-}" ]; then
  APP_VERSION="0.1.0"
fi
if [ -z "${BUILD_NUMBER:-}" ]; then
  if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
    echo "a shallow clone can't count its commits: fetch the full history or set BUILD_NUMBER" >&2
    exit 1
  fi
  BUILD_NUMBER=$(git rev-list --count HEAD)
fi
for value in "$APP_VERSION" "$BUILD_NUMBER"; do
  [[ "$value" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || { echo "not a bundle version: '$value'" >&2; exit 1; }
done
echo "version $APP_VERSION ($BUILD_NUMBER)"
mkdir -p build
echo "$APP_VERSION" > build/version.txt

BUNDLE_ID="${BUNDLE_ID:-com.englobed.tv}"
export BUNDLE_ID
echo "bundle id $BUNDLE_ID"

# Codemagic group `englobed` (or local env) → Info.plist via build settings.
TWITCH_CLIENT_ID="${TWITCH_CLIENT_ID:-}"
if [ -n "$TWITCH_CLIENT_ID" ]; then
  echo "Twitch Client ID present ($(printf '%s' "$TWITCH_CLIENT_ID" | wc -c | tr -d ' ') chars)"
else
  echo "warning: TWITCH_CLIENT_ID unset — Twitch Device Flow will show as not configured" >&2
fi
TMDB_BEARER_TOKEN="${TMDB_BEARER_TOKEN:-}"
if [ -n "$TMDB_BEARER_TOKEN" ]; then
  echo "TMDB bearer present ($(printf '%s' "$TMDB_BEARER_TOKEN" | wc -c | tr -d ' ') chars)"
else
  echo "warning: TMDB_BEARER_TOKEN unset — season posters / FR enrich need QR or secret" >&2
fi

if [ "${HEIGHT_CHANNELS:-off}" = on ]; then
  engine=AetherEngineHeights
  echo "building with height channels"
else
  engine=AetherEngineFeatures
fi

# Rewrite engine package path and bundle id for this build (no secrets).
sed \
  -e "s#path: Packages/AetherEngineFeatures#path: Packages/$engine#" \
  -e "s#PRODUCT_BUNDLE_IDENTIFIER: com.englobed.tv\$#PRODUCT_BUNDLE_IDENTIFIER: $BUNDLE_ID#" \
  -e "s#PRODUCT_BUNDLE_IDENTIFIER: com.englobed.tv.topshelf#PRODUCT_BUNDLE_IDENTIFIER: $BUNDLE_ID.topshelf#" \
  project.yml > project.gen.yml
xcodegen generate --spec project.gen.yml
rm -f project.gen.yml

# LOT 2.4: pin transitive resolution by injecting the committed root Package.resolved
# into the generated workspace. Generate/refresh it on a Mac: docs/audits/lot-2-4-dependances.md.
workspace_resolved="$here/EnglobeD.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
if [ -f "$here/Package.resolved" ]; then
  mkdir -p "$(dirname "$workspace_resolved")"
  cp "$here/Package.resolved" "$workspace_resolved"
  echo "root Package.resolved injected into generated workspace"
else
  echo "warning: root Package.resolved missing — transitive dependencies resolve floating (LOT 2.4)" >&2
fi

derived="$here/build/DerivedData"
scheme="EnglobeD"
platform="tvOS"
products="Release-appletvos"
ipa="EnglobeD.ipa"

xcodebuild_args=(
  build
  -project EnglobeD.xcodeproj
  -scheme "$scheme"
  -configuration Release
  -destination "generic/platform=$platform"
  -derivedDataPath "$derived"
  CODE_SIGNING_ALLOWED=NO
  CODE_SIGNING_REQUIRED=NO
  CODE_SIGN_IDENTITY=""
  MARKETING_VERSION="$APP_VERSION"
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"
)
if [ -n "$TWITCH_CLIENT_ID" ]; then
  xcodebuild_args+=(TWITCH_CLIENT_ID="$TWITCH_CLIENT_ID")
fi
if [ -n "$TMDB_BEARER_TOKEN" ]; then
  xcodebuild_args+=(TMDB_BEARER_TOKEN="$TMDB_BEARER_TOKEN")
fi
xcodebuild "${xcodebuild_args[@]}"

app="$derived/Build/Products/$products/$scheme.app"
[ -d "$app" ] || { echo "no app at $app" >&2; exit 1; }

plist="$app/Info.plist"
short=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$plist")
number=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$plist")
if [ "$short" != "$APP_VERSION" ] || [ "$number" != "$BUILD_NUMBER" ]; then
  echo "$scheme.app says $short ($number), expected $APP_VERSION ($BUILD_NUMBER)" >&2
  exit 1
fi

baked_twitch=$(/usr/libexec/PlistBuddy -c "Print :TwitchClientID" "$plist" 2>/dev/null || true)
if [ -n "$TWITCH_CLIENT_ID" ]; then
  if [ "$baked_twitch" != "$TWITCH_CLIENT_ID" ]; then
    echo "TwitchClientID not baked into Info.plist (got '${baked_twitch:-missing}')" >&2
    exit 1
  fi
  echo "TwitchClientID baked into Info.plist"
elif [ -z "$baked_twitch" ] || [ "$baked_twitch" = '$(TWITCH_CLIENT_ID)' ] || [ "$baked_twitch" = 'YOUR_TWITCH_CLIENT_ID' ]; then
  echo "warning: Info.plist has no usable TwitchClientID" >&2
fi

baked_tmdb=$(/usr/libexec/PlistBuddy -c "Print :TMDBBearerToken" "$plist" 2>/dev/null || true)
if [ -n "$TMDB_BEARER_TOKEN" ]; then
  if [ "$baked_tmdb" != "$TMDB_BEARER_TOKEN" ]; then
    echo "TMDBBearerToken not baked into Info.plist (got '${baked_tmdb:-missing}')" >&2
    exit 1
  fi
  echo "TMDBBearerToken baked into Info.plist"
elif [ -z "$baked_tmdb" ] || [ "$baked_tmdb" = '$(TMDB_BEARER_TOKEN)' ]; then
  echo "warning: Info.plist has no usable TMDBBearerToken" >&2
fi

# Top Shelf app group needs an ad-hoc signature so sideload tools keep the entitlement.
find "$app" -depth \( -name '*.framework' -o -name '*.dylib' \) -print0 |
  xargs -0 -n1 codesign --force --sign - --timestamp=none
for ext in "$app"/PlugIns/*.appex; do
  if [ -d "$ext" ]; then
    codesign --force --sign - --timestamp=none --entitlements TV/TopShelf/TopShelf.entitlements "$ext"
  fi
done
codesign --force --sign - --timestamp=none --entitlements TV/EnglobeD.entitlements "$app"
codesign -d --entitlements - "$app" 2>/dev/null | grep -q application-groups ||
  { echo "EnglobeD.app has no app group" >&2; exit 1; }

staging="$here/build/ipa-$scheme"
rm -rf "$staging" "$here/build/$ipa"
mkdir -p "$staging/Payload"
cp -R "$app" "$staging/Payload/"
(cd "$staging" && zip -qry "$here/build/$ipa" Payload)
(
  cd "$here/build"
  shasum -a 256 "$ipa" > "$ipa.sha256"
)
{
  printf 'commit=%s\n' "$(git rev-parse HEAD)"
  printf 'bundle_id=%s\n' "$BUNDLE_ID"
  printf 'app_version=%s\n' "$APP_VERSION"
  printf 'build_number=%s\n' "$BUILD_NUMBER"
  printf 'height_channels=%s\n' "${HEIGHT_CHANNELS:-off}"
  printf 'engine=%s\n' "$engine"
  printf 'scheme=%s\n' "$scheme"
  printf 'configuration=Release\n'
  printf 'destination=generic/platform=%s\n' "$platform"
  printf 'code_signing_allowed_during_build=NO\n'
  printf 'signature=ad-hoc\n'
  if [ -f "$here/Package.resolved" ]; then
    printf 'package_resolved=present\n'
  else
    printf 'package_resolved=missing\n'
  fi
  printf 'xcode_version=\n'
  xcodebuild -version 2>&1
  printf 'swift_version=\n'
  swift --version 2>&1
  printf 'sdk_version='
  xcrun --sdk appletvos --show-sdk-version
  printf 'xcodegen_version='
  xcodegen --version 2>&1
  printf 'app_binary=\n'
  xcrun lipo -info "$app/$scheme" 2>&1
} > "$here/build/EnglobeD-metadata.txt"
echo "built $here/build/$ipa"
echo "sha256 $here/build/$ipa.sha256"
echo "metadata $here/build/EnglobeD-metadata.txt"
