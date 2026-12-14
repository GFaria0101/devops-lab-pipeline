def test_index(client):
    resp = client.get("/")
    assert resp.status_code == 200
    assert resp.get_json()["message"] == "DevOps Lab API"


def test_health_and_ready(client):
    assert client.get("/health").get_json() == {"status": "ok"}
    assert client.get("/ready").get_json() == {"status": "ready"}


def test_list_items(client):
    items = client.get("/api/items").get_json()["items"]
    assert len(items) == 8


def test_get_item_found_and_missing(client):
    assert client.get("/api/items/1").get_json()["name"] == "Linux"
    assert client.get("/api/items/999").status_code == 404


def test_metrics_are_exposed(client):
    client.get("/api/items")
    body = client.get("/metrics").get_data(as_text=True)
    assert "app_requests_total" in body
    assert 'endpoint="/api/items"' in body
    assert "app_request_latency_seconds_bucket" in body
