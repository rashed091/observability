# Observability

[Loki](https://grafana.com/oss/loki/) is a horizontally-scalable, highly-available, multi-tenant log aggregation system inspired by Prometheus. It is designed to be very cost effective and easy to operate, as it does not index the contents of the logs, but rather a set of labels for each log stream.

[Alloy](https://grafana.com/docs/alloy/latest/introduction/) is a flexible, high performance, vendor-neutral distribution of the OpenTelemetry Collector. It’s fully compatible with the most popular open source observability standards such as OpenTelemetry and Prometheus. Alloy is a replacement for Promtil, it essentially replaces the log collector/scraper that traditionally used Promtail, Grafana Agent or OTel Agent. 

[Tempo](https://grafana.com/oss/tempo/) is an open source, easy-to-use, and high-scale distributed tracing backend. Tempo is cost-efficient, requiring only object storage to operate, and is deeply integrated with Grafana, Prometheus, and Loki. Tempo can ingest common open source tracing protocols, including Jaeger, Zipkin, and OpenTelemetry.


## Architecture Overview

```mermaid
graph TB
    subgraph "Rust Application"
        App[Rust Server<br/>Port: 5800]
        App --> |Logs| OtelLogs[OpenTelemetry<br/>Logs Provider]
        App --> |Traces| OtelTraces[OpenTelemetry<br/>Trace Provider]
        App --> |Metrics| OtelMetrics[OpenTelemetry<br/>Metrics Provider]
    end
    
    subgraph "Data Collection"
        OtelLogs --> |HTTP/4318| Alloy
        OtelTraces --> |HTTP/4318| Alloy
        OtelMetrics --> |HTTP/4318| Alloy
        Alloy[Grafana Alloy<br/>OTLP Receiver<br/>Ports: 4317/4318]
    end
    
    subgraph "Storage Backends"
        Alloy --> |Forward Traces| Tempo[Tempo<br/>Trace Storage<br/>Port: 4317]
        Alloy --> |Forward Logs| Loki[Loki<br/>Log Storage<br/>Port: 3100]
        Alloy --> |Forward Metrics| Prometheus[Prometheus<br/>Metrics Storage<br/>Port: 9090]
    end
    
    subgraph "Visualization"
        Grafana[Grafana Dashboard<br/>Port: 3000]
        Grafana --> |Query| Tempo
        Grafana --> |Query| Loki
        Grafana --> |Query| Prometheus
    end
    
    subgraph "Kubernetes"
        K8s[K8s Cluster<br/>Namespace: monitoring]
        K8s -.-> Alloy
        K8s -.-> Tempo
        K8s -.-> Loki
        K8s -.-> Prometheus
        K8s -.-> Grafana
    end
```

The stack creates a complete observability pipeline:

- Applications → Alloy:4318 (OTLP HTTP port)
- Alloy → Tempo:4317 (forwarded traces)
- Alloy → Loki:3100 (forwarded logs)
- Alloy → Prometheus:9090 (forwarded metrics)
- Grafana ↔ All backends (unified observability dashboard)

> Port 4317 is the OpenTelemetry standard - like port 80 for HTTP, it's the universal port for trace collection.

## Set up OpenTelemetry
> Add the following crates to your Cargo.toml file.
```toml
dotenv = "0.15.0"
opentelemetry = { version = "0.30.0", features = ["logs", "metrics", "trace"] }
opentelemetry-appender-tracing = "0.30.1"
opentelemetry-otlp = { version = "0.30.0", features = ["logs", "metrics", "trace", "tokio"] }
opentelemetry-semantic-conventions = "0.30.0"
opentelemetry_sdk = { version = "0.30.0", features = ["logs", "metrics", "trace"] }
salvo = { version = "0.82.0", features = ["cors", "logging", "otel", "session"] }
tokio = { version = "1.44.1", features = ["full"] }
tracing = "0.1.41"
tracing-subscriber = { version = "0.3.19", features = ["env-filter", "fmt", "json", "registry", "tracing"] }
```
Note: Check `main.rs` for full code.


## Instrument your application
#### Add tracing

```rust
// First, we need to get a tracer object.
let tracer = global::tracer("my-tracer");

// With tracer, we can now start new spans.
let mut _span = tracer
    .span_builder("Call to /myendpoint")
    .with_kind(SpanKind::Internal)
    .start(&tracer);
_span.set_attribute(KeyValue::new("http.method", "GET"));
_span.set_attribute(KeyValue::new("net.protocol.version", "1.1"));

// TODO: Your code goes here

_span.end();

```
In the above code, we:
- Create a new span and name it "Call to /myendpoint"
- Add two attributes, following the semantic naming convention, specific to - the action of this span: information on the HTTP method and version
- Add a TODO in place of the eventual business logic
- Call the span's end() method to complete the span

#### Collect metrics
```rust
// First, we need to get a tracer object.
let meter = global::meter("request_counter");

// With meter, we can now create individual instruments, such as a counter.
let updown_counter = meter.i64_up_down_counter("request_counter").build();

// We can now invoke the add() method of updown_counter to record new values with the counter.
updown_counter.add(1,&[],);
```
