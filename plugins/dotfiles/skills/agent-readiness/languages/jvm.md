# Java and Kotlin

Recommended stack: Gradle (Kotlin DSL, wrapper, version catalog, toolchains), Spotless with palantir-java-format or google-java-format (Java) and ktfmt (Kotlin), Error Prone + NullAway (Java), detekt (Kotlin), warnings as errors, JUnit Jupiter, Kover/JaCoCo, ArchUnit or Konsist, dependency-analysis-gradle-plugin.

## Build and dependencies

- Gradle wrapper (`gradlew`, `gradle/wrapper/`) committed; CI uses `gradle/actions/setup-gradle` (which also validates the wrapper JAR and caches).
- Kotlin DSL (`build.gradle.kts`), versions in a version catalog (`gradle/libs.versions.toml`).
- JDK pinned with Gradle toolchains (`java { toolchain { languageVersion = JavaLanguageVersion.of(21) } }`), and via mise for local runs.
- Shared build logic in convention plugins (`build-logic/` included build), not `allprojects {}`/`subprojects {}` blocks.
- Reproducibility: dependency locking (`dependencyLocking { lockAllConfigurations() }`) or dependency verification metadata; configuration cache and build cache on.
- Maven repos: `mvnw` committed, Maven Enforcer for versions and dependency convergence. Same principles otherwise.

## Format

- Spotless: `./gradlew spotlessCheck` in CI, `spotlessApply` in `fix`.
- Java: palantir-java-format or google-java-format.
- Kotlin: ktfmt (`kotlinlangStyle()` follows the official Kotlin conventions, and it's faster than ktlint). ktlint is fine if established.

## Lint and typecheck

- Java: `-Xlint:all -Werror` on `javac`; Error Prone with NullAway (null-safety at compile time) via the `net.ltgt.errorprone` plugin. JSpecify annotations for nullness.
- Kotlin: `allWarningsAsErrors = true` in `compilerOptions`; detekt with `buildUponDefaultConfig = true` and a baseline for existing findings (`./gradlew detektBaseline`). detekt rules for repo conventions (`ForbiddenImport`, `ForbiddenMethodCall`).
- Optional deeper inspections: Qodana runs IntelliJ's inspections in CI, including unused declarations.
- Android: Android Lint with `warningsAsErrors` and a baseline.

## Tests

- JUnit Jupiter, AssertJ or kotest assertions; Testcontainers for integration tests with real databases.
- Coverage: Kover (Kotlin) or JaCoCo (Java), reported in CI.
- Integration tests in a separate source set or Gradle test suite (`testing { suites { ... } }`).
- Beyond examples ([verification.md](../verification.md)): jqwik or kotest property testing, Jazzer for fuzzing, PIT for mutation testing, ArchUnit/Konsist for architecture rules. Codemods: OpenRewrite.

## Dead code and unused dependencies

- Unused dependencies, wrong configurations (`api` vs `implementation`), undeclared transitive use: `com.autonomousapps.dependency-analysis` plugin, `./gradlew buildHealth`, with `failOnAny` once clean.
- Unused code: compiler warnings (Kotlin unused variables/parameters, with warnings as errors), detekt `UnusedPrivate*` rules, Error Prone `Unused`. Whole-program unused public code: Qodana or IntelliJ's "Unused declaration" inspection. There's no great free standalone tool; report it as a manual check if nothing is configured.

## Import cycles and boundaries

- Between Gradle modules: N/A, Gradle forbids cycles. Split along real seams.
- Within a module: an ArchUnit test (`slices().matching("com.acme.(*)..").should().beFreeOfCycles()`) plus layer rules (`layeredArchitecture()`). Kotlin: Konsist for architecture and convention tests.

## Structure

- Standard layout: `src/main/{java,kotlin}`, `src/test/...`, packages by feature rather than by layer for apps.

## CI commands

```bash
./gradlew spotlessCheck detekt build buildHealth --no-daemon
# build runs compile (warnings as errors, Error Prone), tests and ArchUnit tests
./gradlew koverXmlReport      # or jacocoTestReport
```
