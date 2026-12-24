# --- Etapa 1: compilar ---
FROM rust:1-bookworm AS build
WORKDIR /app
COPY Cargo.toml Cargo.lock ./
COPY src ./src
COPY migrations ./migrations
# Las "cache mounts" guardan lo descargado entre compilaciones para ir más rápido.
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/app/target \
    cargo build --release && cp target/release/nieve_veloz_backend /app/server

# --- Etapa 2: imagen final, pequeña y sin herramientas de compilación ---
FROM debian:bookworm-slim
# Usuario sin privilegios: si algo falla, el proceso no es administrador del contenedor.
RUN useradd --system --no-create-home appuser
COPY --from=build /app/server /usr/local/bin/server
USER appuser
ENV BIND_ADDR=0.0.0.0:8080
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
  CMD bash -c 'exec 3<>/dev/tcp/127.0.0.1/8080 && printf "GET /health HTTP/1.0\r\n\r\n" >&3 && grep -q "200 OK" <&3' || exit 1
CMD ["server"]
