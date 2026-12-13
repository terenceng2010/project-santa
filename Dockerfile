# Container image for hosting the dedicated server on Fly.io (see deploy/fly/README.md).
# Stage 1 exports the web build and the server pack with headless Godot.
FROM ubuntu:24.04 AS build
ARG GODOT_VERSION=4.7.2
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /opt/godot
RUN curl -fsSL -o godot.zip https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip \
 && unzip -q godot.zip && mv Godot_v${GODOT_VERSION}-stable_linux.x86_64 godot && rm godot.zip \
 && curl -fsSL -o t.tpz https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz \
 && mkdir -p /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable \
 && unzip -q -j t.tpz 'templates/web_nothreads_release.zip' 'templates/linux_release.x86_64' -d /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable \
 && rm t.tpz
WORKDIR /src
COPY . .
RUN mkdir -p build/web build/server \
 && /opt/godot/godot --headless --path . --import \
 ; /opt/godot/godot --headless --path . --export-release "Web" build/web/index.html \
 && /opt/godot/godot --headless --path . --export-pack "Linux Server" build/server/ProjectSanta.pck \
 && test -f build/web/index.html && test -f build/server/ProjectSanta.pck \
 && gzip -9 -k build/web/*.wasm build/web/*.pck build/web/*.js

# Stage 2: just the Godot binary, the pack and the web page.
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends libfontconfig1 ca-certificates \
 && rm -rf /var/lib/apt/lists/* && useradd -m santa
COPY --from=build /opt/godot/godot /app/godot
COPY --from=build /src/build/server/ProjectSanta.pck /app/ProjectSanta.pck
COPY --from=build /src/build/web /app/web
USER santa
WORKDIR /app
EXPOSE 8080
# The game's own web server serves the page on 8080 and passes /ws through to the game port,
# so Fly only needs to route HTTPS to 8080. SANTA_JOIN_CODE / SANTA_PUBLIC_URL come from env.
CMD ["/app/godot", "--headless", "--main-pack", "/app/ProjectSanta.pck", "--", "--server", "--http-port", "8080", "--web-root", "/app/web"]
