FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends amule-daemon amule-utils python3 ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY --chmod=644 server.py /app/server.py
COPY --chmod=755 start complete /app/
RUN chmod 755 /app
ENTRYPOINT ["/app/start"]
