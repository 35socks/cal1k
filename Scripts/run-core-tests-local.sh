#!/bin/bash
# Runs the DayCore unit tests on a Mac that only has the Command Line Tools
# (no Xcode, so no XCTest). It compiles the sources and tests together with a
# tiny XCTest stand-in. With Xcode installed, prefer: (cd Packages/DayCore && swift test)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# exFAT volumes sprinkle AppleDouble "._*" files that confuse the compiler.
find "$ROOT" -name "._*" -delete 2>/dev/null || true
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/Shim.swift" <<'SHIM'
import Foundation
class XCTestCase { required init() {} }
var failures = 0
var current = ""
func fail(_ msg: String, _ file: StaticString, _ line: UInt) { failures += 1; print("  ✗ \(current) \(file):\(line) \(msg)") }
func XCTAssertEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ m: String = "", file: StaticString = #file, line: UInt = #line) {
    do { let x = try a(), y = try b(); if x != y { fail("\(x) != \(y) \(m)", file, line) } } catch { fail("threw \(error)", file, line) }
}
func XCTAssertTrue(_ a: @autoclosure () throws -> Bool, _ m: String = "", file: StaticString = #file, line: UInt = #line) {
    if (try? a()) != true { fail("not true \(m)", file, line) }
}
func XCTAssertFalse(_ a: @autoclosure () throws -> Bool, _ m: String = "", file: StaticString = #file, line: UInt = #line) {
    if (try? a()) != false { fail("not false \(m)", file, line) }
}
func XCTAssertNil<T>(_ a: @autoclosure () throws -> T?, _ m: String = "", file: StaticString = #file, line: UInt = #line) {
    if let v = try? a() { fail("\(v) is not nil \(m)", file, line) }
}
struct UnwrapError: Error {}
func XCTUnwrap<T>(_ a: @autoclosure () throws -> T?, file: StaticString = #file, line: UInt = #line) throws -> T {
    guard let v = try a() else { fail("unwrap nil", file, line); throw UnwrapError() }
    return v
}
SHIM
for f in "$ROOT"/Packages/DayCore/Tests/DayCoreTests/*.swift; do
  sed -e 's/^import XCTest/import Foundation/' -e '/^@testable import/d' "$f" > "$WORK/$(basename "$f")"
done
{
  echo 'import Foundation'
  for f in "$ROOT"/Packages/DayCore/Tests/DayCoreTests/*.swift; do
    awk '/^final class [A-Za-z]+: XCTestCase/{c=$3; sub(":","",c)} /^    func test[A-Za-z0-9]+\(\)/{n=$2; sub("\\(\\).*","",n); if ($0 ~ /throws/) print "current = \"" c "." n "\"; do { try " c "()." n "() } catch { fail(\"threw \\(error)\", #file, #line) }"; else print "current = \"" c "." n "\"; " c "()." n "()"}' "$f"
  done
  echo 'print(failures == 0 ? "All DayCore tests passed" : "\(failures) assertion(s) failed"); exit(failures == 0 ? 0 : 1)'
} > "$WORK/main.swift"
swiftc -swift-version 5 -O -o "$WORK/tests" "$ROOT"/Packages/DayCore/Sources/DayCore/*.swift "$WORK"/*.swift
"$WORK/tests"
