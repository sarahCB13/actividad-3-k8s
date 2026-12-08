from typing import Annotated
from uuid import UUID

from pydantic import BaseModel, StringConstraints


class TaskCreate(BaseModel):
    title: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]


class Task(TaskCreate):
    id: UUID
