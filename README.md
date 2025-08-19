# Observability

Observability of a system includes Logging, Tracing and Metric. Today, we will go to detail how to implement observability’s elements on a K8S environment.

## Architecture Overview
The stack creates a complete observability pipeline:

- Applications → Alloy:4317 (OTLP standard port)

- Alloy → Tempo:4317 (forwarded traces)

- Tempo → Prometheus:9090 (auto-generated span metrics)

- Grafana ↔ Both (unified observability dashboard)

> Port 4317 is the OpenTelemetry standard - like port 80 for HTTP, it's the universal port for trace collection.
