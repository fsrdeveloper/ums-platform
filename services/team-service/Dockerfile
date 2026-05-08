FROM eclipse-temurin:21-jdk-alpine AS deps
WORKDIR /app
RUN apk add --no-cache maven
COPY pom.xml .
RUN mvn dependency:go-offline -q

FROM deps AS builder
COPY src ./src
RUN mvn package -DskipTests -q

FROM eclipse-temurin:21-jre-alpine AS runtime
RUN addgroup -S ums && adduser -S ums -G ums
WORKDIR /app
COPY --from=builder /app/target/team-service-*.jar app.jar
RUN chown ums:ums app.jar
USER ums
EXPOSE 8083 8090
HEALTHCHECK --interval=30s --timeout=10s --start-period=90s --retries=5 \
  CMD wget -qO- http://localhost:8083/actuator/health || exit 1
ENTRYPOINT ["java","-XX:+UseContainerSupport","-XX:MaxRAMPercentage=75.0","-jar","app.jar"]
