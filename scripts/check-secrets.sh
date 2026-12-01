#!/bin/sh
# Build phase of the SwiftHFR target (#1581, ADR 0007): the image-upload and GIF keys come from the git-ignored
# App/Config/Secrets.xcconfig. Without them the app still compiles but upload and GIF search switch off silently.
#   Beta, Release: error: (the build fails).   Debug and anything else: warning: (contributors build without keys).
#   ALLOW_MISSING_SECRETS=YES: explicit opt-out, passed by the CI xcodebuild lines only (a test pins that).
# Reads build settings from the environment only (user script sandboxing is on). Names the settings, never a value.
missing=""
for name in REHOST_BASE_URL REHOST_API_KEY GIPHY_API_KEY; do
  eval "value=\${$name-}"
  [ -n "$value" ] || missing="$missing $name"
done
[ -n "$missing" ] || exit 0
[ "${ALLOW_MISSING_SECRETS-}" = YES ] && exit 0
text="empty build setting(s):$missing. Image upload and GIF search are off in this build. Copy App/Config/Secrets.xcconfig.example to App/Config/Secrets.xcconfig and fill it in (ADR 0007); a new worktree or clone needs the file copied in, and git clean -x deletes it."
case "${CONFIGURATION-}" in
  Beta|Release) echo "error: $text"; exit 1 ;;
  *) echo "warning: $text"; exit 0 ;;
esac
