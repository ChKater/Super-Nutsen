FROM debian:bookworm-slim AS godot
ARG GODOT_RELEASE=4.8-stable
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_RELEASE}/Godot_v${GODOT_RELEASE}_linux.x86_64.zip" \
    && unzip -q /tmp/godot.zip -d /tmp \
    && mv "/tmp/Godot_v${GODOT_RELEASE}_linux.x86_64" /godot

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends libfontconfig1 libx11-6 libxcursor1 libxinerama1 libxrandr2 libxi6 \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 nutsen
COPY --from=godot /godot /usr/local/bin/godot
RUN mkdir /game && chown nutsen:nutsen /game
WORKDIR /game
COPY --chown=nutsen:nutsen project.godot icon.svg icon.svg.import ./
COPY --chown=nutsen:nutsen shared ./shared
COPY --chown=nutsen:nutsen server ./server
USER nutsen
# Import once so the headless server finds its classes (the client scenes are not part of the image).
RUN godot --headless --import 2>&1 | grep -q "update_scripts_classes" && test -f .godot/global_script_class_cache.cfg
ENV PORT=9080
EXPOSE 9080
HEALTHCHECK --interval=30s --timeout=3s CMD bash -c 'exec 3<>/dev/tcp/127.0.0.1/${PORT}' || exit 1
CMD ["godot", "--headless", "--path", "/game", "res://server/server.tscn"]
