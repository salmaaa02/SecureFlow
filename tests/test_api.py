import pytest
from fastapi.testclient import TestClient

from app import main
from app.main import app

TOKEN = "test-token-not-a-secret"


@pytest.fixture(autouse=True)
def _env(monkeypatch):
    monkeypatch.setenv("API_TOKEN", TOKEN)
    monkeypatch.delenv("API_TOKEN_FILE", raising=False)
    main._tasks.clear()
    main._next_id = 1


@pytest.fixture
def client():
    return TestClient(app)


@pytest.fixture
def auth():
    return {"X-API-Token": TOKEN}


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


@pytest.mark.parametrize(
    "header",
    ["X-Content-Type-Options", "X-Frame-Options", "Content-Security-Policy", "Referrer-Policy"],
)
def test_security_headers_present(client, header):
    assert header in client.get("/health").headers


def test_server_header_hidden(client):
    assert "server" not in client.get("/health").headers


def test_docs_disabled_by_default(client):
    assert client.get("/docs").status_code == 404
    assert client.get("/openapi.json").status_code == 404


def test_tasks_require_token(client):
    assert client.get("/tasks").status_code == 401


def test_tasks_reject_wrong_token(client):
    assert client.get("/tasks", headers={"X-API-Token": "wrong"}).status_code == 401


def test_service_unavailable_without_configured_token(client, monkeypatch):
    monkeypatch.delenv("API_TOKEN")
    assert client.get("/tasks", headers={"X-API-Token": "x"}).status_code == 503


def test_token_read_from_file(client, monkeypatch, tmp_path):
    token_file = tmp_path / "token"
    token_file.write_text("file-token\n")
    monkeypatch.setenv("API_TOKEN_FILE", str(token_file))
    assert client.get("/tasks", headers={"X-API-Token": "file-token"}).status_code == 200
    assert client.get("/tasks", headers={"X-API-Token": TOKEN}).status_code == 401


def test_missing_token_file_is_unavailable(client, monkeypatch, tmp_path):
    monkeypatch.setenv("API_TOKEN_FILE", str(tmp_path / "absent"))
    assert client.get("/tasks", headers={"X-API-Token": "x"}).status_code == 503


def test_create_and_get_task(client, auth):
    r = client.post("/tasks", json={"title": "Scan image"}, headers=auth)
    assert r.status_code == 201
    task_id = r.json()["id"]
    r = client.get(f"/tasks/{task_id}", headers=auth)
    assert r.status_code == 200
    assert r.json()["title"] == "Scan image"


def test_list_tasks(client, auth):
    client.post("/tasks", json={"title": "a"}, headers=auth)
    client.post("/tasks", json={"title": "b"}, headers=auth)
    assert len(client.get("/tasks", headers=auth).json()) == 2


def test_input_validation(client, auth):
    assert client.post("/tasks", json={"title": ""}, headers=auth).status_code == 422
    assert client.post("/tasks", json={"title": "x" * 200}, headers=auth).status_code == 422


def test_delete_task(client, auth):
    task_id = client.post("/tasks", json={"title": "tmp"}, headers=auth).json()["id"]
    assert client.delete(f"/tasks/{task_id}", headers=auth).status_code == 204
    assert client.get(f"/tasks/{task_id}", headers=auth).status_code == 404


def test_delete_missing_task(client, auth):
    assert client.delete("/tasks/999", headers=auth).status_code == 404
