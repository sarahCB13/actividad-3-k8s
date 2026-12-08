import json
import logging
import socket
import sys
from contextlib import asynccontextmanager
from uuid import UUID, uuid4

import uvicorn
from fastapi import FastAPI, HTTPException, status

from app.config import Settings
from app.models import Task, TaskCreate

logger = logging.getLogger("micro-tareas")


class JsonLogFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        return json.dumps(
            {
                "timestamp": self.formatTime(record, "%Y-%m-%dT%H:%M:%S%z"),
                "level": record.levelname,
                "logger": record.name,
                "message": record.getMessage(),
            },
            ensure_ascii=False,
        )


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or Settings.from_env()

    # Las operaciones async sin await comparten el bucle de un solo worker.
    # Los datos viven en este proceso y se pierden al recrear el pod.
    tasks: dict[UUID, Task] = {}

    @asynccontextmanager
    async def lifespan(_application: FastAPI):
        handler = logging.StreamHandler(sys.stdout)
        handler.setFormatter(JsonLogFormatter())
        logger.addHandler(handler)
        logger.setLevel(settings.log_level.upper())
        logger.propagate = False
        try:
            logger.info("Aplicación iniciada en %s con versión %s", settings.environment, settings.version)
            yield
        finally:
            logger.removeHandler(handler)
            handler.close()

    application = FastAPI(title=settings.name, version=settings.version, lifespan=lifespan)

    @application.get("/health")
    async def health():
        return {"status": "ok"}

    @application.get("/ready")
    async def ready():
        # Kubernetes habilita el tráfico una vez completado el inicio de ASGI.
        # El servicio no necesita conexiones externas para atender solicitudes.
        return {"status": "ready"}

    @application.get(
        "/version",
        summary="Identificar la versión y el pod desplegados",
        description="Devuelve la versión configurada y el nombre del host que atendió la solicitud.",
    )
    async def version():
        return {
            "app": settings.name,
            "version": settings.version,
            "environment": settings.environment,
            "message": settings.message,
            "hostname": socket.gethostname(),
        }

    @application.get("/tasks")
    async def list_tasks() -> list[Task]:
        return list(tasks.values())

    @application.post("/tasks", status_code=status.HTTP_201_CREATED)
    async def create_task(payload: TaskCreate) -> Task:
        task = Task(id=uuid4(), title=payload.title)
        tasks[task.id] = task
        logger.debug("Tarea creada: %s", task.id)
        return task

    @application.get("/tasks/{task_id}")
    async def get_task(task_id: UUID) -> Task:
        task = tasks.get(task_id)
        if task is None:
            raise HTTPException(status_code=404, detail="Tarea no encontrada")
        return task

    @application.delete("/tasks/{task_id}", status_code=status.HTTP_204_NO_CONTENT)
    async def delete_task(task_id: UUID) -> None:
        if tasks.pop(task_id, None) is None:
            raise HTTPException(status_code=404, detail="Tarea no encontrada")
        logger.debug("Tarea eliminada: %s", task_id)

    return application


def main() -> None:
    settings = Settings.from_env()
    uvicorn.run(
        create_app(settings),
        host="0.0.0.0",
        port=settings.port,
        workers=1,
        log_level=settings.log_level,
        access_log=False,
        log_config={
            "version": 1,
            "disable_existing_loggers": False,
            "formatters": {"json": {"()": JsonLogFormatter}},
            "handlers": {
                "stdout": {
                    "class": "logging.StreamHandler",
                    "formatter": "json",
                    "stream": "ext://sys.stdout",
                },
            },
            "loggers": {"uvicorn": {"handlers": ["stdout"], "propagate": False}},
        },
    )


if __name__ == "__main__":
    main()
