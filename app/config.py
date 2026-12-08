import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    name: str
    environment: str
    version: str
    message: str
    log_level: str
    port: int

    @classmethod
    def from_env(cls) -> "Settings":
        return cls(
            name=os.getenv("APP_NAME", "micro-tareas"),
            environment=os.getenv("APP_ENV", "local"),
            version=os.getenv("APP_VERSION", "0.1.0"),
            message=os.getenv("APP_MESSAGE", "Servicio de tareas listo"),
            log_level=os.getenv("LOG_LEVEL", "info").lower(),
            port=int(os.getenv("PORT", "8000")),
        )
