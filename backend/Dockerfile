#------ Build stage ---------
FROM maven:3.9-eclipse-temurin-21 AS build
ENV PATH="$MAVEN_HOME/bin:$PATH"
WORKDIR /app
COPY pom.xml .
COPY src ./src
RUN mvn -q package -DskipTests
LABEL authors="Omar"

#------- Run stage ----------
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
EXPOSE 8000
# Don't run as root: a compromised app then can't do much to the container.
RUN useradd --system --no-create-home --shell /usr/sbin/nologin doriuss
USER doriuss
# Size the heap from the container's memory limit rather than the host's.
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "app.jar"]