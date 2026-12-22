# claude-env container toolchain: java-docker

Same Tools rows as the java variant, plus a rootless Docker Engine.

## Tools (java-docker)

| Tool | What | Use when |
| --- | --- | --- |
| `java` `javac` `jar` | Temurin JDK 25 at /opt/java/openjdk | Compiling, running, or packaging Java code |
| `mvn` | Maven; `~/.m2` persisted across launches | Building or resolving dependencies for a Maven project |
| `docker` `dockerd-rootless.sh` | Engine CLI with `docker compose` plugin; rootless daemon started by the entrypoint | Building images, running Testcontainers, Quarkus Dev Services |

## Environment (java-docker)

| Variable | What |
| --- | --- |
| `VARIANT` | Container variant name (`java-docker`) |
| `JAVA_HOME` | JDK installation root |
| `DOCKER_HOST` | Rootless Docker daemon socket |
| `XDG_RUNTIME_DIR` | Runtime dir the rootless daemon uses for its socket |

## Notes (java-docker)

- Serena runs JDT-LS from /opt/jdtls in upstream mode (2G heap, Lombok at /opt/lombok/lombok.jar).
- Testcontainers and Quarkus Dev Services find the daemon through `DOCKER_HOST` with no extra config.
- apt Maven on JDK 25 prints cosmetic `sun.misc.Unsafe` WARNING lines; not a build failure.
- Host-published ports are 8080 and 5005 only, on host loopback; the host numbers are in the launch summary and in `CLAUDE_ENV_HOST_PORTS`.
- Inner daemon storage persists in .${HARNESS}project/docker.
- Read /usr/local/share/claude-env/tools/java-docker-notes.md when running Quarkus dev mode, Testcontainers, or debugging container-died errors.
