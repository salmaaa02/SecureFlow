"""SecureFlow demo API.

A deliberately small FastAPI service used as the workload that flows through
the SecureFlow DevSecOps pipeline. The goal is not business logic but a
realistic target for SAST, SCA, container scanning, policy enforcement and DAST.
"""

from __future__ import annotations

import os
import secrets
from datetime import datetime, timezone
from threading import Lock
from typing import Annotated

from fastapi import Depends, FastAPI, Header, HTTPException, Request, Response, status
from pydantic import BaseModel, Field

APP_VERSION = os.getenv("APP_VERSION", "dev")

app = FastAPI(
    title="SecureFlow API",
    version=APP_VERSION,
    # Interactive docs are disabled outside development: less attack surface,
    # and DAST scans focus on the real API.
    docs_url="/docs" if os.getenv("ENABLE_DOCS") == "true" else None,
    redoc_url=None,
    openapi_url="/openapi.json" if os.getenv("ENABLE_DOCS") == "true" else None,
)

SECURITY_HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'",
    "Permissions-Policy": "geolocation=(), camera=(), microphone=()",
    "Cross-Origin-Resource-Policy": "same-origin",
    "Cross-Origin-Opener-Policy": "same-origin",
    "Cache-Control": "no-store",
}


@app.middleware("http")
async def add_security_headers(request: Request, call_next) -> Response:
    response: Response = await call_next(request)
    for header, value in SECURITY_HEADERS.items():
        response.headers.setdefault(header, value)
    # Do not advertise the server implementation.
    if "server" in response.headers:
        del response.headers["server"]
    return response


# --------------------------------------------------------------------------- #
# Authentication: a single API token injected at runtime as a mounted file
# (Kubernetes Secret / AWS Secrets Manager). Never hard-coded: Gitleaks would block the pipeline.
# --------------------------------------------------------------------------- #
def _expected_token() -> str | None:
    """Read the API token from a mounted secret file (preferred) or the environment."""
    token_file = os.getenv("API_TOKEN_FILE")
    if token_file:
        try:
            with open(token_file, encoding="utf-8") as fh:
                return fh.read().strip() or None
        except OSError:
            return None
    return os.getenv("API_TOKEN")


def require_token(x_api_token: Annotated[str | None, Header()] = None) -> None:
    expected = _expected_token()
    if not expected:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "API token not configured")
    # Constant-time comparison to avoid timing attacks.
    if x_api_token is None or not secrets.compare_digest(x_api_token, expected):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid or missing token")


class TaskIn(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    done: bool = False


class Task(TaskIn):
    id: int
    created_at: datetime


_tasks: dict[int, Task] = {}
_lock = Lock()
_next_id = 1


@app.get("/health", tags=["ops"])
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/version", tags=["ops"])
def version() -> dict[str, str]:
    return {"version": APP_VERSION}


@app.get("/", tags=["ops"])
def root() -> dict[str, str]:
    return {"service": "secureflow", "status": "running"}


@app.get("/tasks", response_model=list[Task], dependencies=[Depends(require_token)])
def list_tasks() -> list[Task]:
    return list(_tasks.values())


@app.post(
    "/tasks",
    response_model=Task,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(require_token)],
)
def create_task(payload: TaskIn) -> Task:
    global _next_id
    with _lock:
        task = Task(id=_next_id, created_at=datetime.now(timezone.utc), **payload.model_dump())
        _tasks[task.id] = task
        _next_id += 1
    return task


@app.get("/tasks/{task_id}", response_model=Task, dependencies=[Depends(require_token)])
def get_task(task_id: int) -> Task:
    task = _tasks.get(task_id)
    if task is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Task not found")
    return task


@app.delete(
    "/tasks/{task_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    dependencies=[Depends(require_token)],
)
def delete_task(task_id: int) -> Response:
    with _lock:
        if _tasks.pop(task_id, None) is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Task not found")
    return Response(status_code=status.HTTP_204_NO_CONTENT)
