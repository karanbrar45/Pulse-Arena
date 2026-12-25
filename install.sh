#!/usr/bin/env bash
# Copies PulseArena into a Serverpod App Studio project (macOS / Linux).
#
#   ./install.sh /path/to/your_project
#
# your_project is the folder App Studio created, the one that contains
# your_project_server, your_project_client and your_project_flutter.
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-}"

if [[ -z "$TARGET" || ! -d "$TARGET" ]]; then
  echo "Usage: ./install.sh /path/to/your_app_studio_project"
  exit 1
fi
TARGET="$(cd "$TARGET" && pwd)"

SERVER_DIR="$(find "$TARGET" -maxdepth 1 -type d -name '*_server' | head -n 1)"
if [[ -z "$SERVER_DIR" ]]; then
  echo "No *_server folder in $TARGET. Point this at the project root App Studio created."
  exit 1
fi
NAME="$(basename "$SERVER_DIR")"
NAME="${NAME%_server}"
FLUTTER_DIR="$TARGET/${NAME}_flutter"
if [[ ! -d "$FLUTTER_DIR" ]]; then
  echo "No ${NAME}_flutter folder in $TARGET."
  exit 1
fi
echo "Installing PulseArena into project '$NAME'"

# 1. Server: models, endpoints, game engine, tests.
mkdir -p "$SERVER_DIR/lib/src" "$SERVER_DIR/test/integration" "$SERVER_DIR/test/unit"
cp -R "$SRC/pulse_arena_server/lib/src/models" "$SRC/pulse_arena_server/lib/src/endpoints" \
      "$SRC/pulse_arena_server/lib/src/arena" "$SERVER_DIR/lib/src/"
cp "$SRC/pulse_arena_server/test/integration/arena_flow_test.dart" "$SERVER_DIR/test/integration/"
cp "$SRC/pulse_arena_server/test/unit/rules_and_parser_test.dart" "$SERVER_DIR/test/unit/"

# 2. Flutter app (keeps a backup of the generated main.dart).
if [[ -f "$FLUTTER_DIR/lib/main.dart" && ! -f "$FLUTTER_DIR/lib/main.dart.appstudio.bak" ]]; then
  cp "$FLUTTER_DIR/lib/main.dart" "$FLUTTER_DIR/lib/main.dart.appstudio.bak"
fi
cp -R "$SRC/pulse_arena_flutter/lib/." "$FLUTTER_DIR/lib/"

# 3. Use this project's package names if it is not called pulse_arena.
if [[ "$NAME" != "pulse_arena" ]]; then
  find "$FLUTTER_DIR/lib" "$SERVER_DIR/test" -name '*.dart' -print0 | xargs -0 sed -i.tmp \
    -e "s/package:pulse_arena_client\//package:${NAME}_client\//g" \
    -e "s/pulse_arena_client\.dart/${NAME}_client.dart/g" \
    -e "s/package:pulse_arena_server\//package:${NAME}_server\//g"
  find "$FLUTTER_DIR/lib" "$SERVER_DIR/test" -name '*.tmp' -delete
fi

# 4. If the project's main.dart used flutter/material.dart, follow it.
if [[ -f "$FLUTTER_DIR/lib/main.dart.appstudio.bak" ]] && \
   grep -q "package:flutter/material.dart" "$FLUTTER_DIR/lib/main.dart.appstudio.bak"; then
  printf "export 'package:flutter/material.dart';\n" > "$FLUTTER_DIR/lib/core/ui.dart"
  echo "Using package:flutter/material.dart (as your project does)."
fi

# 5. Dependencies.
add_dep() { # file, name, constraint
  local file="$1" name="$2" version="$3"
  if grep -qE "^  $name:" "$file"; then return; fi
  awk -v line="  $name: $version" '
    { print }
    /^dependencies:/ && !done { print line; done=1 }
  ' "$file" > "$file.new" && mv "$file.new" "$file"
  echo "  + $name $version"
}
echo "Adding server dependencies:"
add_dep "$SERVER_DIR/pubspec.yaml" crypto "^3.0.6"
echo "Adding Flutter dependencies:"
add_dep "$FLUTTER_DIR/pubspec.yaml" flutter_riverpod "^3.0.0"
add_dep "$FLUTTER_DIR/pubspec.yaml" qr_flutter "^4.1.0"
add_dep "$FLUTTER_DIR/pubspec.yaml" record "^6.0.0"
add_dep "$FLUTTER_DIR/pubspec.yaml" audioplayers "^6.1.0"
add_dep "$FLUTTER_DIR/pubspec.yaml" http "^1.2.0"
add_dep "$FLUTTER_DIR/pubspec.yaml" shared_preferences "^2.3.0"
add_dep "$FLUTTER_DIR/pubspec.yaml" google_fonts "^6.2.0"

# 6. Microphone permission on Android (for asking questions by voice).
MANIFEST="$FLUTTER_DIR/android/app/src/main/AndroidManifest.xml"
if [[ -f "$MANIFEST" ]] && ! grep -q "RECORD_AUDIO" "$MANIFEST"; then
  awk '/<application/ && !done { print "    <uses-permission android:name=\"android.permission.RECORD_AUDIO\"/>"; done=1 } { print }' \
    "$MANIFEST" > "$MANIFEST.new" && mv "$MANIFEST.new" "$MANIFEST"
  echo "Added RECORD_AUDIO permission to AndroidManifest.xml"
fi

cat <<EOF

Done. Next steps:
  1. Install packages:  cd "$SERVER_DIR" && dart pub get
                        cd "$FLUTTER_DIR" && flutter pub get
     (or ask your coding agent / App Studio to run pub get)
  2. Ask your coding agent: "Run serverpod generate, then create and apply
     the database migration." (CLI: serverpod generate && serverpod create-migration)
  3. Optional voice: add your Gnani key to $SERVER_DIR/config/passwords.yaml
     under development:   gnaniApiKey: 'YOUR_KEY'
  4. Run it, open the app, and press "Host on the big screen".
See README.md for the demo script and deployment.
EOF
