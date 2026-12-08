import json
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


@pytest.fixture
def client():
    with TestClient(create_app()) as api:
        yield api


@pytest.mark.parametrize(
    ("path", "body"),
    [("/health", {"status": "ok"}), ("/ready", {"status": "ready"})],
)
def test_probes(client, path, body):
    response = client.get(path)
    assert response.status_code == 200
    assert response.json() == body


def test_version_and_settings_from_environment(monkeypatch):
    monkeypatch.setenv("APP_NAME", "tareas-demo")
    monkeypatch.setenv("APP_VERSION", "sha-1234567")
    monkeypatch.setenv("APP_ENV", "dev")
    monkeypatch.setenv("APP_MESSAGE", "Versión de prueba")
    monkeypatch.setenv("LOG_LEVEL", "DEBUG")
    monkeypatch.setenv("PORT", "8123")
    monkeypatch.setattr("app.main.socket.gethostname", lambda: "pod-demo")

    settings = Settings.from_env()
    assert settings.port == 8123
    assert settings.log_level == "debug"
    with TestClient(create_app()) as api:
        response = api.get("/version")

    assert response.status_code == 200
    assert response.json() == {
        "app": "tareas-demo",
        "version": "sha-1234567",
        "environment": "dev",
        "message": "Versión de prueba",
        "hostname": "pod-demo",
    }


def test_task_lifecycle(client):
    assert client.get("/tasks").json() == []
    created = client.post("/tasks", json={"title": " Revisar despliegue "})
    assert created.status_code == 201
    task = created.json()
    assert task["title"] == "Revisar despliegue"
    assert UUID(task["id"]).version == 4

    path = f"/tasks/{task['id']}"
    assert client.get(path).json() == task
    assert client.get("/tasks").json() == [task]

    deleted = client.delete(path)
    assert deleted.status_code == 204
    assert deleted.content == b""
    assert client.get(path).status_code == 404
    assert client.get("/tasks").json() == []


@pytest.mark.parametrize("method", ["GET", "DELETE"])
def test_missing_task(client, method):
    response = client.request(method, f"/tasks/{uuid4()}")
    assert response.status_code == 404
    assert response.json() == {"detail": "Tarea no encontrada"}


@pytest.mark.parametrize("body", [{}, {"title": " "}, {"title": "x" * 121}, {"title": 1}])
def test_invalid_task(client, body):
    assert client.post("/tasks", json=body).status_code == 422


def test_invalid_task_id(client):
    assert client.get("/tasks/no-es-un-uuid").status_code == 422


@pytest.mark.parametrize(("level", "debug_expected"), [("debug", True), ("info", False)])
def test_json_logs_respect_log_level(monkeypatch, capsys, level, debug_expected):
    monkeypatch.setenv("LOG_LEVEL", level)
    with TestClient(create_app()) as api:
        api.post("/tasks", json={"title": "Validar logs"})
    records = [json.loads(line) for line in capsys.readouterr().out.splitlines()]
    assert records[0]["logger"] == "micro-tareas"
    assert records[0]["level"] == "INFO"
    assert any(record["level"] == "DEBUG" for record in records) == debug_expected
