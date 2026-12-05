# ---- Build stage -----------------------------------------------------------
# Uses the Gradle wrapper so the build matches local development exactly.
FROM eclipse-temurin:21-jdk AS build
WORKDIR /app

COPY gradlew ./
COPY gradle gradle
COPY build.gradle settings.gradle ./
RUN chmod +x gradlew

# Resolve the dependencies in a layer of their own, before any source is copied.
# Docker then reuses this layer for every build that does not change build.gradle,
# so an ordinary code change no longer re-downloads Spring Boot from Maven Central.
RUN ./gradlew dependencies --no-daemon --quiet

COPY src src
RUN ./gradlew bootJar --no-daemon -x test

# ---- Runtime stage ---------------------------------------------------------
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app

COPY --from=build /app/build/libs/*.jar app.jar

# Render injects PORT at runtime; application.properties falls back to 9001.
EXPOSE 9001

# Nothing here needs to write to the image, and nothing should run as root that
# does not have to.
RUN addgroup -S app && adduser -S -G app app
USER app

# 60%, not 75%, of the container's memory for the heap. The percentage governs
# the heap alone, while the limit governs everything: metaspace, code cache,
# thread stacks and direct buffers add 100-150 MB to a Spring Boot process, so on
# a 512 MB instance a 75% heap leaves too little for the rest and the container
# is killed under load rather than reporting an error.
#
# SerialGC because this is a single small instance: the parallel collectors keep
# per-CPU structures and helper threads that buy nothing here and cost memory.
ENTRYPOINT ["java", \
    "-XX:MaxRAMPercentage=60.0", \
    "-XX:+UseSerialGC", \
    "-jar", "/app/app.jar"]
