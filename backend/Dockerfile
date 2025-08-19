# Use Rust official image
FROM rust:1.89 AS builder

WORKDIR /app
COPY . .

# Build the Rust application
RUN cargo build --release

# Use a minimal image for final container
FROM debian:stable-slim

# Install networking tools for debugging
# RUN apt-get update && apt-get install -y \
#     curl \
#     wget \
#     dnsutils \
#     && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=builder /app/.env .
COPY --from=builder /app/target/release/backend .

# Expose the application port
EXPOSE 5800
CMD ["./backend"]
