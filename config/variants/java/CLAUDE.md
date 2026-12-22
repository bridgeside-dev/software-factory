
## Java toolchain

- JDK 21 (Temurin), Maven and Gradle are installed.
- Prefer the repository's own wrapper (`./mvnw`, `./gradlew`) when present.
- Dependency caches live in `/cache` (`/cache/m2`, `/cache/gradle`) and persist
  between sessions.
- Only Maven Central, the Gradle plugin portal and Gradle's downloads (via GitHub) are allowlisted. Other
  repositories must be added to `.harness/allowed-domains.txt`.
- The checks (`/verify`) must pass: keep dependencies pinned, don't remove or
  skip tests, make every new test fail without the change's code, and don't
  let tests use the network. Changes to build files need a human's review.
- Pinning: a Gradle or Maven wrapper needs `distributionSha256Sum` in its
  properties file. Gradle projects keep `gradle/verification-metadata.xml`:
  create it, and update it after adding or changing dependencies, with
  `./gradlew --write-verification-metadata sha256 check`. Maven: no SNAPSHOT
  dependencies or version ranges.
- Tag a test that covers an acceptance criterion with JUnit 5's
  `@Tag("REQ-001-AC-1")`: the requirement's ID, then the criterion's.
- PMD checks the Java files you change: fix its findings, don't suppress them
  (`NOPMD` or `@SuppressWarnings("PMD...")` fail verification).
- Mutation testing (PIT) puts small bugs into the production classes you
  change and checks a test fails for each: at least 80% must. When it lists
  surviving mutants, add or strengthen tests so they fail on those bugs.
