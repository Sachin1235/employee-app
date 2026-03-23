# ─────────────────────────────────────────
# STAGE 1: BUILD STAGE
# Question 1: Java 17, Question 2: Maven builds the JAR
# ─────────────────────────────────────────
FROM maven:3.9-eclipse-temurin-17 AS builder

WORKDIR /build

# Copy pom.xml FIRST — separate layer
# Why: pom.xml changes rarely — this layer stays CACHED
# Maven downloads all dependencies here — takes 2 mins ONCE, then cached forever
COPY pom.xml .
RUN mvn dependency:go-offline -q

# Copy source code AFTER dependencies
# Why: source code changes often — only this layer rebuilds on code changes
COPY src ./src

# Build the JAR — skip tests (tests run in Jenkins pipeline separately)
RUN mvn package -DskipTests -q

# ─────────────────────────────────────────
# STAGE 2: RUNTIME STAGE
# Question 1: Only JRE needed to RUN (not full JDK to build)
# ─────────────────────────────────────────
FROM eclipse-temurin:17-jre-alpine AS runtime

WORKDIR /app

# Security: never run as root in production
# Create a dedicated user for running the app
RUN addgroup -S appgroup && adduser -S appuser -G appgroup

# Question 2: Copy ONLY the JAR from builder stage
# Nothing else comes — no source code, no Maven, no build tools
# Rename to app.jar — works regardless of version number changing
COPY --from=builder /build/target/*.jar app.jar

# Give ownership to appuser
RUN chown appuser:appgroup app.jar

# Switch to non-root user
USER appuser

# Question 3: Document the port the app listens on
EXPOSE 8080

# Health check — Docker checks this every 30s
# If it fails 3 times — container marked unhealthy
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:8080/actuator/health || exit 1

# Question 2: How to run the JAR
# -XX:+UseContainerSupport  — JVM reads cgroup memory limits (not host RAM)
# -XX:MaxRAMPercentage=75.0 — use max 75% of container memory for heap
# Without UseContainerSupport — JVM sees your 10GB WSL RAM and allocates 2.5GB heap
# Your container only has 512MB — instant OOMKill
ENTRYPOINT ["java", "-XX:+UseContainerSupport", "-XX:MaxRAMPercentage=75.0", "-jar", "app.jar"]
