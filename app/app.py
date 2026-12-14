"""API de exemplo instrumentada com métricas Prometheus."""
import os
import random
import time

from flask import Flask, Response, g, jsonify, request
from prometheus_client import (
    CONTENT_TYPE_LATEST,
    Counter,
    Gauge,
    Histogram,
    generate_latest,
)

APP_VERSION = os.getenv("APP_VERSION", "dev")
ERROR_RATE = float(os.getenv("ERROR_RATE", "0.2"))

app = Flask(__name__)

REQUEST_COUNT = Counter(
    "app_requests_total",
    "Total de requisicoes HTTP",
    ["method", "endpoint", "status"],
)
REQUEST_LATENCY = Histogram(
    "app_request_latency_seconds",
    "Latencia das requisicoes HTTP em segundos",
    ["endpoint"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5),
)
APP_INFO = Gauge("app_info", "Informacoes da aplicacao", ["version"])
APP_INFO.labels(version=APP_VERSION).set(1)

ITEMS = [
    {"id": 1, "name": "Linux"},
    {"id": 2, "name": "Git"},
    {"id": 3, "name": "Docker"},
    {"id": 4, "name": "Kubernetes"},
    {"id": 5, "name": "Jenkins"},
    {"id": 6, "name": "Terraform"},
    {"id": 7, "name": "Prometheus"},
    {"id": 8, "name": "Grafana"},
]


@app.before_request
def start_timer():
    g.start = time.perf_counter()


@app.after_request
def record_metrics(response):
    if request.path == "/metrics":
        return response
    endpoint = request.url_rule.rule if request.url_rule else "unknown"
    elapsed = time.perf_counter() - g.get("start", time.perf_counter())
    REQUEST_LATENCY.labels(endpoint=endpoint).observe(elapsed)
    REQUEST_COUNT.labels(
        method=request.method, endpoint=endpoint, status=response.status_code
    ).inc()
    return response


@app.route("/")
def index():
    return jsonify(message="DevOps Lab API", version=APP_VERSION)


@app.route("/health")
def health():
    return jsonify(status="ok")


@app.route("/ready")
def ready():
    return jsonify(status="ready")


@app.route("/api/items")
def list_items():
    return jsonify(items=ITEMS)


@app.route("/api/items/<int:item_id>")
def get_item(item_id):
    for item in ITEMS:
        if item["id"] == item_id:
            return jsonify(item)
    return jsonify(error="item nao encontrado"), 404


@app.route("/api/slow")
def slow():
    """Simula latência variável para alimentar os gráficos/alertas."""
    delay = random.uniform(0.1, 1.5)
    time.sleep(delay)
    return jsonify(delay=round(delay, 3))


@app.route("/api/flaky")
def flaky():
    """Falha aleatoriamente (ERROR_RATE) para simular erros 5xx."""
    if random.random() < ERROR_RATE:
        return jsonify(error="falha simulada"), 500
    return jsonify(status="ok")


@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")))
