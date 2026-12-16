
## Java toolchain

- JDK 21 (Temurin), Maven and Gradle are installed.
- Prefer the repository's own wrapper (`./mvnw`, `./gradlew`) when present.
- Dependency caches live in `/cache` (`/cache/m2`, `/cache/gradle`) and persist
  between sessions.
- Only Maven Central, the Gradle plugin portal and Gradle's downloads (via GitHub) are allowlisted. Other
  repositories must be added to `.harness/allowed-domains.txt`.
- `./harnessw verify` must pass: keep dependencies pinned (Gradle:
  `gradle/verification-metadata.xml` or lock files; Maven: no SNAPSHOTs or
  version ranges; wrappers with `distributionSha256Sum`), don't remove or skip
  tests, and don't let tests use the network. Changes to build files need a
  human's review.
