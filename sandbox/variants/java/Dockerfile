# syntax=docker/dockerfile:1
#
# Java variant: Temurin JDK 21, Maven and Gradle on top of the base sandbox.
#
# Build context is the repository root:
#   docker build -f sandbox/variants/java/Dockerfile \
#     --build-arg BASE_IMAGE=software-factory/base:dev -t software-factory/java:dev .

ARG BASE_IMAGE=software-factory/base:dev
# Pinned by digest.
ARG JDK_IMAGE=eclipse-temurin:21-jdk@sha256:a23dfdaf46f0fed2a5332565fe504fc02cfe0149ca68f6a58722ab96020cf68d

FROM ${JDK_IMAGE} AS jdk

FROM ${BASE_IMAGE}

ARG MAVEN_VERSION=3.9.16
ARG MAVEN_SHA512=831a8591fe20c8243b1dbe7d71e3244f31d1665b0804b2e825e38cbbe5ce0cafb8338851f90780735568773e0a6cd07bbec107cda0b896b008b861075358b6f6
ARG GRADLE_VERSION=9.9.4
ARG PMD_VERSION=7.30.0
ARG PMD_SHA256=14fbf34dbcb51e895e27c33898cd6d7e9d028b1cc22ae23a5e8b100f7538446e
ARG GRADLE_SHA256=b2e9488498a2495d12f499d55c9a16fc48b1961ef051d384e13276e333de9f9b

ENV JAVA_HOME=/opt/java/openjdk \
    MAVEN_HOME=/opt/maven \
    GRADLE_HOME=/opt/gradle
ENV PATH=${JAVA_HOME}/bin:${MAVEN_HOME}/bin:${GRADLE_HOME}/bin:/opt/pmd/bin:${PATH}

COPY --from=jdk /opt/java/openjdk /opt/java/openjdk

# Maven and Gradle: pinned versions, verified against published checksums.
RUN set -eu; \
    tmp="$(mktemp -d)"; \
    curl -fsSL -o "$tmp/maven.tar.gz" \
      "https://archive.apache.org/dist/maven/maven-3/${MAVEN_VERSION}/binaries/apache-maven-${MAVEN_VERSION}-bin.tar.gz"; \
    echo "${MAVEN_SHA512}  $tmp/maven.tar.gz" | sha512sum -c -; \
    mkdir -p "${MAVEN_HOME}"; \
    tar -xzf "$tmp/maven.tar.gz" -C "${MAVEN_HOME}" --strip-components=1; \
    curl -fsSL -o "$tmp/gradle.zip" \
      "https://services.gradle.org/distributions/gradle-${GRADLE_VERSION}-bin.zip"; \
    echo "${GRADLE_SHA256}  $tmp/gradle.zip" | sha256sum -c -; \
    unzip -q "$tmp/gradle.zip" -d "$tmp"; \
    mv "$tmp/gradle-${GRADLE_VERSION}" "${GRADLE_HOME}"; \
    curl -fsSL -o "$tmp/pmd.zip" \
      "https://github.com/pmd/pmd/releases/download/pmd_releases/${PMD_VERSION}/pmd-dist-${PMD_VERSION}-bin.zip"; \
    echo "${PMD_SHA256}  $tmp/pmd.zip" | sha256sum -c -; \
    unzip -q "$tmp/pmd.zip" -d "$tmp"; \
    mv "$tmp/pmd-bin-${PMD_VERSION}" /opt/pmd; \
    rm -rf "$tmp"; \
    java -version; mvn -v; gradle --version; pmd --version; \
    rm -rf /root/.m2 /root/.gradle

# PIT, for mutation testing: its command-line tool, its JUnit 5 plugin and the
# libraries they use, from Maven Central, verified against pitest.sha256 (which
# names each jar by its path there, so pins its version).
COPY sandbox/variants/java/pitest.sha256 /tmp/pitest.sha256
RUN set -eu; \
    tmp="$(mktemp -d)"; cd "$tmp"; \
    while read -r _ jar; do \
      curl -fsSL --create-dirs -o "$jar" "https://repo1.maven.org/maven2/$jar"; \
    done < /tmp/pitest.sha256; \
    sha256sum -c --quiet /tmp/pitest.sha256; \
    mkdir /opt/pitest; \
    find . -name '*.jar' -exec mv {} /opt/pitest/ \; ; \
    cd /; rm -rf "$tmp" /tmp/pitest.sha256

COPY sandbox/variants/java/allowed-domains.txt /etc/harness/allowed-domains.d/50-java.txt
COPY config/variants/java/CLAUDE.md            /etc/harness/claude.d/50-java.md
COPY sandbox/variants/java/build.sh            /usr/local/lib/harness/build-default
COPY sandbox/variants/java/setup.sh            /usr/local/lib/harness/setup
COPY sandbox/variants/java/lint-file.sh        /usr/local/lib/harness/lint-file
COPY sandbox/variants/java/checks/             /usr/local/lib/harness/checks/
COPY sandbox/variants/java/pmd.xml             /etc/harness/pmd/harness.xml
COPY config/variants/java/knowledge/           /etc/harness/knowledge/java/
COPY sandbox/variants/java/protected-files.txt /etc/harness/protected-files.d/50-java.txt
COPY sandbox/variants/java/maven-settings.xml  /etc/harness/maven/settings.xml
COPY sandbox/variants/java/test-classpath.gradle /etc/harness/gradle/test-classpath.gradle

# Dependency caches (and ./mvnw, ./gradlew downloads) go in the /cache volume.
ENV MAVEN_USER_HOME=/cache/m2 \
    GRADLE_USER_HOME=/cache/gradle

# The JVM ignores HTTP(S)_PROXY, so point every JVM (Gradle, wrappers, tests)
# at the sandbox's egress proxy; java prints a "Picked up JAVA_TOOL_OPTIONS"
# line on stderr. Maven only reads proxies from settings, so mvn and ./mvnw
# (Maven 3.9+ reads MAVEN_ARGS) get global settings that point at the proxy.
# Set last so the build steps above are not affected.
ENV JAVA_TOOL_OPTIONS="-Dhttp.proxyHost=127.0.0.1 -Dhttp.proxyPort=3128 -Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=3128" \
    MAVEN_ARGS="--global-settings /etc/harness/maven/settings.xml"
