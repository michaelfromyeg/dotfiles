# Swift

Recommended stack: SwiftPM, swift-format (bundled with the toolchain), SwiftLint, Swift 6 language mode with warnings as errors, Swift Testing, Periphery.

## Toolchain and dependencies

- Swift version pinned: `.swift-version` (swiftly) for SwiftPM packages; Xcode version pinned in CI (`sudo xcode-select -s /Applications/Xcode_<version>.app` or `DEVELOPER_DIR`) for app projects.
- `Package.resolved` committed for apps and executables.
- App projects: generate the Xcode project from a spec (XcodeGen `project.yml` or Tuist `Project.swift`) instead of committing a hand-edited `.pbxproj`, or keep the app shell thin and put code in local Swift packages. Either removes most merge conflicts and makes the structure readable to agents.

## Format

- `swift format` (swift-format ships with the Swift 6 toolchain): `swift format lint --strict --recursive Sources Tests` in CI, `swift format --in-place --recursive Sources Tests` in `fix`. Config in `.swift-format`.
- SwiftFormat (nicklockwood) is fine if already established; don't run both.

## Lint

- SwiftLint: `swiftlint lint --strict` in CI (warnings fail). Config in `.swiftlint.yml`; opt-in rules chosen deliberately; custom regex rules for repo conventions. The SwiftLint build tool plugin runs it in Xcode builds too.

## Typecheck

- Swift 6 language mode (`swiftLanguageModes: [.v6]` / `SWIFT_VERSION = 6`) for complete strict concurrency checking. Migrating an existing codebase: enable strict concurrency per target and work through it target by target.
- Warnings as errors in CI: `swift build -Xswiftc -warnings-as-errors`, or `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES` for Xcode builds.

## Tests

- Swift Testing (`import Testing`, `@Test`, `#expect`) for new tests; XCTest still runs alongside and is required for UI tests.
- `swift test --parallel`, or `xcodebuild test -scheme <scheme> -destination '<simulator>'` for apps, with `-resultBundlePath` for reports and coverage.
- Beyond examples ([verification.md](../verification.md)): parameterized `@Test(arguments:)` with generated inputs, swift-snapshot-testing for golden output, muter for mutation testing.

## Dead code

- Periphery: `periphery scan --strict` fails when it finds unused code. Use `--retain-public` for libraries, and a baseline (`--write-baseline` / `--baseline`) for an existing backlog.
- Unused dependencies: no reliable tool; check `Package.swift` dependencies against imports by hand during the audit.

## Import cycles and boundaries

- Between SwiftPM targets: N/A, SwiftPM forbids cycles. Use targets as module boundaries (`internal` by default, `package` access level for cross-target internals in Swift 5.9+).
- Within a target there's no cycle tool; split large targets along real seams.

## CI commands

```bash
swift format lint --strict --recursive Sources Tests
swiftlint lint --strict
swift build -Xswiftc -warnings-as-errors
swift test --parallel
periphery scan --strict
```
