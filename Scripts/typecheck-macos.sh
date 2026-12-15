#!/bin/bash
# Approximate compile check for machines WITHOUT Xcode (Command Line Tools only).
#
# The real target is iOS, built by Xcode / GitHub Actions. This script
# type-checks the same sources against the macOS SDK so most mistakes are
# caught locally. SwiftData's @Model macro plugin ships only with Xcode, so
# Models.swift is checked through a shim that hand-writes the conformance.
# Platform-specific code is isolated behind #if os(iOS) in Theme.swift.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# exFAT volumes sprinkle AppleDouble "._*" files that confuse the compiler.
find "$ROOT" -name "._*" -delete 2>/dev/null || true
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
TARGET="arm64-apple-macos14.0"
# Newer SDKs implement some SwiftUI wrappers as macros whose plugins only ship with Xcode.
SDK="${TYPECHECK_SDK:-$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk 2>/dev/null || xcrun --show-sdk-path)}"

echo "• DayCore module"
swiftc -swift-version 5 -target "$TARGET" -sdk "$SDK" -parse-as-library -emit-module -module-name DayCore \
  -emit-module-path "$WORK/DayCore.swiftmodule" $(find "$ROOT/Packages/DayCore/Sources/DayCore" -name "*.swift" ! -name "._*")

echo "• SwiftData model shim"
python3 - "$ROOT/DayTracker/Models/Models.swift" "$WORK/Models.swift" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
s = s.replace("@Attribute(.unique) ", "")
def stub(m):
    name = m.group(1)
    return (f"final class {name}: PersistentModel {{\n"
            f"    var persistentBackingData: any BackingData<{name}> {{ get {{ fatalError() }} set {{}} }}\n"
            f"    static var schemaMetadata: [Schema.PropertyMetadata] {{ [] }}\n"
            f"    init(backingData: any BackingData<{name}>) {{ fatalError() }}\n")
s = re.sub(r"@Model\nfinal class (\w+) \{\n", stub, s)
open(sys.argv[2], "w").write(s)
PY

APP_SOURCES=$(find "$ROOT/DayTracker" -name '*.swift' ! -name '._*' ! -path '*/Models/Models.swift')
echo "• App ($(echo "$APP_SOURCES" | wc -l | tr -d ' ') files)"
swiftc -swift-version 5 -target "$TARGET" -sdk "$SDK" -parse-as-library -typecheck -I "$WORK" \
  $APP_SOURCES "$WORK/Models.swift"

echo "• Widget extension"
swiftc -swift-version 5 -target "$TARGET" -sdk "$SDK" -parse-as-library -typecheck -I "$WORK" $(find "$ROOT/Widgets" -name "*.swift" ! -name "._*")

echo "Type-check passed (macOS SDK approximation of the iOS build)."
