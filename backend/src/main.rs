use opentelemetry_appender_tracing::layer::OpenTelemetryTracingBridge;
use salvo::logging::Logger;
use salvo::otel::{Metrics, Tracing};
use salvo::prelude::*;

use tracing::info;
use tracing_subscriber::layer::SubscriberExt;
use tracing_subscriber::util::SubscriberInitExt;

use std::time::Duration;

use opentelemetry::{KeyValue, global};
use opentelemetry_otlp::{LogExporter, MetricExporter, Protocol, SpanExporter, WithExportConfig};
use opentelemetry_sdk::{
    Resource,
    logs::SdkLoggerProvider,
    metrics::{PeriodicReader, SdkMeterProvider, Temporality},
    trace::SdkTracerProvider,
};


/// Initializes a SdkMeterProvider and configures it to export metrics via OTLP.
fn init_metrics_provider() -> SdkMeterProvider {
    info!("Init metric provider");
    let exporter = MetricExporter::builder()
        .with_http()
        .with_protocol(Protocol::HttpBinary)
        .with_endpoint("http://alloy.monitoring.svc.cluster.local:4318/v1/metrics")
        .with_temporality(Temporality::default())
        .build()
        .unwrap();

    let reader = PeriodicReader::builder(exporter)
        .with_interval(Duration::from_secs(3))
        .build();


    SdkMeterProvider::builder()
        .with_reader(reader)
        .with_resource(
            Resource::builder_empty()
                .with_attributes([KeyValue::new("service.name", "rust-server")])
                .build(),
        )
        .build()
}

fn init_trace_provider() -> SdkTracerProvider {
    info!("Init trace provider");
    let exporter = SpanExporter::builder()
        .with_http()
        .with_protocol(Protocol::HttpBinary)
        .with_endpoint("http://alloy.monitoring.svc.cluster.local:4318/v1/traces")
        .build()
        .unwrap();

    SdkTracerProvider::builder()
        .with_resource(
            Resource::builder()
                .with_service_name("service.name")
                .build(),
        )
        .with_batch_exporter(exporter)
        .build()
}

fn init_logs_provider() -> SdkLoggerProvider {
    info!("Init logs provider");
    let exporter = LogExporter::builder()
        .with_http()
        .with_endpoint("http://alloy.monitoring.svc.cluster.local:4318/v1/logs")
        .with_protocol(Protocol::HttpBinary)
        .build()
        .unwrap();

    SdkLoggerProvider::builder()
        .with_batch_exporter(exporter)
        .with_resource(
            Resource::builder()
                .with_service_name("rust-server")
                .build(),
        )
        .build()
}

#[handler]
pub async fn home(res: &mut Response) {
    info!("Welcome to home page");
    // Add custom metric for each request
    let meter = global::meter("rust-server");
    let counter = meter.u64_counter("home_requests_total").build();
    counter.add(1, &[KeyValue::new("path", "/")]);
    res.render(Text::Html(HOME_PAGE));
}

#[tokio::main]
async fn main() {
    dotenv::dotenv().ok();

    // 1. Initialize the OTel providers.
    let meter_provider = init_metrics_provider();
    let trace_provider = init_trace_provider();
    let logs_provider = init_logs_provider();

    let otel_layer = OpenTelemetryTracingBridge::new(&logs_provider);

    tracing_subscriber::registry()
    .with(otel_layer)
    .with(tracing_subscriber::EnvFilter::try_from_default_env().unwrap_or_else(|_| "backend=debug,rustls=info".into()))
    .with(tracing_subscriber::fmt::layer()) // In this example, `fmt` layer is also added.
    .init();

    info!("Starting Salvo server...");

    // 2. Set the global providers.
    global::set_meter_provider(meter_provider.clone());
    global::set_tracer_provider(trace_provider.clone());

    info!("Starting Salvo server with OpenTelemetry metrics...");

    let tracer = global::tracer("rust-server");

    // 3. Create the Salvo service and add the OTel Metrics middleware.
    let router = Router::new()
        .hoop(Logger::new())
        .hoop(Metrics::new())
        .hoop(Tracing::new(tracer))
        .get(home);

    // 4. Start the server.
    let acceptor = TcpListener::new("0.0.0.0:5800").bind().await;
    Server::new(acceptor).serve(router).await;

    // 5. Gracefully shut down the meter provider when the server stops.
    // This ensures all buffered metrics are flushed before the application exits.
    tracing::info!("Shutting down providers...");
    meter_provider.shutdown().unwrap();
    trace_provider.shutdown().unwrap();
    logs_provider.shutdown().unwrap();
    tracing::info!("Shutdown complete.");
}

static HOME_PAGE: &str = r#"
<!DOCTYPE html>
<html>
<head>
    <meta charset="utf-8">
    <title>Rust Observability Demo</title>
    <style>
        body {
            font-family: 'Courier New', monospace;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: #fff;
            margin: 0;
            padding: 0;
            min-height: 100vh;
            display: flex;
            flex-direction: column;
            justify-content: center;
            align-items: center;
        }
        .container {
            text-align: center;
            max-width: 800px;
            padding: 40px;
            background: rgba(255, 255, 255, 0.1);
            border-radius: 20px;
            box-shadow: 0 8px 32px rgba(31, 38, 135, 0.37);
            backdrop-filter: blur(4px);
            border: 1px solid rgba(255, 255, 255, 0.18);
        }
        h1 {
            font-size: 3em;
            margin-bottom: 20px;
            text-shadow: 2px 2px 4px rgba(0,0,0,0.3);
        }
        .subtitle {
            font-size: 1.2em;
            margin-bottom: 30px;
            opacity: 0.9;
        }
        .features {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
            gap: 20px;
            margin-top: 40px;
        }
        .feature {
            background: rgba(255, 255, 255, 0.1);
            padding: 20px;
            border-radius: 10px;
            border: 1px solid rgba(255, 255, 255, 0.2);
        }
        .feature h3 {
            margin-top: 0;
            color: #ffd700;
        }
        .ascii-art {
            font-family: monospace;
            font-size: 0.8em;
            white-space: pre;
            margin: 30px 0;
            opacity: 0.8;
        }
    </style>
</head>
<body>
    <div class="container">
        <h1>🦀 RUST OBSERVABILITY</h1>
        <div class="subtitle">Distributed Tracing & Metrics Demo</div>

        <div class="ascii-art">
    ╔═══════════════════════════════════════╗
    ║     📊 METRICS → ALLOY → PROMETHEUS    ║
    ║     📋 LOGS → LOKI                     ║
    ║     🔍 TRACES → TEMPO                  ║
    ║     📈 DASHBOARDS → GRAFANA            ║
    ╚═══════════════════════════════════════╝
        </div>

        <div class="features">
            <div class="feature">
                <h3>🚀 SALVO Framework</h3>
                <p>High-performance async web framework</p>
            </div>
            <div class="feature">
                <h3>🔧 OpenTelemetry</h3>
                <p>OTLP metrics export every 5 seconds</p>
            </div>
            <div class="feature">
                <h3>☸️ Kubernetes</h3>
                <p>Cloud-native deployment ready</p>
            </div>
            <div class="feature">
                <h3>📡 Observability</h3>
                <p>Complete monitoring stack</p>
            </div>
        </div>

        <div style="margin-top: 40px; font-size: 0.9em; opacity: 0.7;">
            🔄 Refresh this page to generate metrics
        </div>
    </div>
</body>
</html>
"#;
