
## Java toolchain

- JDK 21 (Temurin), Maven and Gradle are installed.
- Prefer the repository's own wrapper (`./mvnw`, `./gradlew`) when present.
- Dependency caches (`~/.m2`, `~/.gradle`) live in `/cache` and persist
  between sessions.
- Only Maven Central and the Gradle plugin portal are allowlisted. Other
  repositories must be added to `.harness/allowed-domains.txt`.
