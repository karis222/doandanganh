import os
import time
import uuid
from collections import defaultdict, deque
from pathlib import Path
from typing import Annotated, Any

from dotenv import load_dotenv
from fastapi import FastAPI, Header, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .db import get_conn
from .schemas import SaveRunsRequest, SaveRunsResponse

load_dotenv()

app = FastAPI(title="Gearbox API", version="1.0.0")

cors_origins = [
    o.strip()
    for o in os.getenv("CORS_ORIGINS", "http://localhost:5500,http://127.0.0.1:5500").split(",")
    if o.strip()
]

app.add_middleware(
    CORSMiddleware,
    allow_origins=cors_origins,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

BASE_DIR = Path(__file__).resolve().parents[2]
SCHEMA_FILE = BASE_DIR / "gearbox_schema_postgres.sql"
SEED_FILE = BASE_DIR / "gearbox_seed_data.sql"


VALID_MODULES = {
    "motor_selection",
    "ratio_allocation",
    "belt_design",
    "gear_design",
    "gear_strength",
    "shaft_design",
    "bearing_selection",
}

RATE_LIMIT_PER_MINUTE = int(os.getenv("RATE_LIMIT_PER_MINUTE", "120"))
RATE_LIMIT_WINDOW_SECONDS = 60
REQUEST_LOG_ENABLED = os.getenv("REQUEST_LOG_ENABLED", "1").strip() != "0"
WRITE_API_KEY = os.getenv("API_WRITE_KEY", "").strip()

rate_limit_buckets: dict[str, deque[float]] = defaultdict(deque)


def _client_ip(request: Request) -> str:
    forwarded_for = request.headers.get("x-forwarded-for", "").strip()
    if forwarded_for:
        return forwarded_for.split(",")[0].strip()
    return request.client.host if request.client else "unknown"


def _require_write_key(x_api_key: str | None) -> None:
    if not WRITE_API_KEY:
        raise HTTPException(status_code=403, detail="API_WRITE_KEY is not configured")
    if x_api_key != WRITE_API_KEY:
        raise HTTPException(status_code=401, detail="invalid x-api-key")


@app.middleware("http")
async def request_guard_middleware(request: Request, call_next):
    request_id = str(uuid.uuid4())
    started = time.perf_counter()
    ip = _client_ip(request)
    route_key = f"{ip}:{request.method}:{request.url.path}"
    now = time.time()

    bucket = rate_limit_buckets[route_key]
    while bucket and bucket[0] <= now - RATE_LIMIT_WINDOW_SECONDS:
        bucket.popleft()

    if len(bucket) >= RATE_LIMIT_PER_MINUTE:
        return JSONResponse(
            status_code=429,
            content={
                "detail": "rate limit exceeded",
                "request_id": request_id,
                "limit_per_minute": RATE_LIMIT_PER_MINUTE,
            },
        )

    bucket.append(now)

    response = await call_next(request)
    elapsed_ms = (time.perf_counter() - started) * 1000
    response.headers["x-request-id"] = request_id

    if REQUEST_LOG_ENABLED:
        print(
            f"[{request_id}] {request.method} {request.url.path} "
            f"status={response.status_code} ip={ip} elapsed_ms={elapsed_ms:.2f}"
        )

    return response


def _ensure_session(cur, project_code: str, version_no: int, created_by: int | None) -> int:
    cur.execute(
        """
        SELECT ps.id
        FROM project_sessions ps
        JOIN projects p ON p.id = ps.project_id
        WHERE p.code = %s AND ps.version_no = %s
        LIMIT 1
        """,
        (project_code, version_no),
    )
    row = cur.fetchone()
    if row:
        return row[0]

    cur.execute("SELECT id, owner_id FROM projects WHERE code = %s LIMIT 1", (project_code,))
    proj = cur.fetchone()
    if not proj:
        raise HTTPException(status_code=404, detail=f"Project code '{project_code}' not found")

    project_id, owner_id = proj
    creator = created_by or owner_id
    cur.execute(
        """
        INSERT INTO project_sessions (project_id, version_no, is_active, created_by, note)
        VALUES (%s, %s, TRUE, %s, %s)
        RETURNING id
        """,
        (project_id, version_no, creator, "Auto-created by API"),
    )
    return cur.fetchone()[0]


@app.get("/health")
def health() -> dict[str, Any]:
    return {"ok": True, "service": "gearbox-api"}


@app.get("/api/projects")
def list_projects() -> dict[str, Any]:
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT p.id, p.code, p.name, p.status, p.updated_at
                FROM projects p
                ORDER BY p.updated_at DESC, p.id DESC
                """
            )
            items = [
                {
                    "id": r[0],
                    "code": r[1],
                    "name": r[2],
                    "status": r[3],
                    "updated_at": r[4].isoformat() if r[4] else None,
                }
                for r in cur.fetchall()
            ]
    return {"items": items}


@app.get("/api/sessions")
def list_sessions(project_code: Annotated[str, Query(...)]) -> dict[str, Any]:
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT ps.id, ps.version_no, ps.is_active, ps.created_at, ps.note
                FROM project_sessions ps
                JOIN projects p ON p.id = ps.project_id
                WHERE p.code = %s
                ORDER BY ps.version_no DESC
                """,
                (project_code,),
            )
            items = [
                {
                    "id": r[0],
                    "version_no": r[1],
                    "is_active": r[2],
                    "created_at": r[3].isoformat() if r[3] else None,
                    "note": r[4],
                }
                for r in cur.fetchall()
            ]
    return {"items": items}


@app.get("/api/report")
def get_report(
    project_code: Annotated[str, Query(...)],
    version_no: Annotated[int, Query(ge=1)] = 1,
) -> dict[str, Any]:
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT
                    formula_code,
                    formula_title,
                    module,
                    expression_text,
                    variables_payload,
                    latest_run_no,
                    latest_run_at,
                    latest_result_payload
                FROM vw_session_formula_report
                WHERE project_code = %s
                  AND version_no = %s
                ORDER BY module, formula_code
                """,
                (project_code, version_no),
            )
            rows = [
                {
                    "formula_code": r[0],
                    "formula_title": r[1],
                    "module": r[2],
                    "expression_text": r[3],
                    "variables_payload": r[4],
                    "latest_run_no": r[5],
                    "latest_run_at": r[6].isoformat() if r[6] else None,
                    "latest_result_payload": r[7],
                }
                for r in cur.fetchall()
            ]
    return {"items": rows}


@app.post(
    "/api/calculation-runs",
    responses={
        400: {"description": "Bad request"},
        401: {"description": "Invalid x-api-key"},
        403: {"description": "API_WRITE_KEY is not configured"},
        404: {"description": "Project not found"},
        429: {"description": "Rate limit exceeded"},
    },
)
def save_calculation_runs(
    payload: SaveRunsRequest,
    x_api_key: Annotated[str | None, Header()] = None,
) -> SaveRunsResponse:
    _require_write_key(x_api_key)

    if not payload.runs:
        raise HTTPException(status_code=400, detail="runs must not be empty")

    for run in payload.runs:
        if run.module not in VALID_MODULES:
            raise HTTPException(status_code=400, detail=f"invalid module: {run.module}")

    run_ids: list[int] = []

    with get_conn() as conn:
        with conn.cursor() as cur:
            session_id = _ensure_session(cur, payload.project_code, payload.version_no, payload.created_by)

            for run in payload.runs:
                cur.execute(
                    """
                    SELECT COALESCE(MAX(run_no), 0) + 1
                    FROM calculation_runs
                    WHERE session_id = %s AND module = %s::calc_module
                    """,
                    (session_id, run.module),
                )
                run_no = cur.fetchone()[0]

                cur.execute(
                    """
                    INSERT INTO calculation_runs
                        (session_id, module, run_no, input_payload, result_payload, created_by)
                    VALUES
                        (%s, %s::calc_module, %s, %s::jsonb, %s::jsonb, %s)
                    RETURNING id
                    """,
                    (
                        session_id,
                        run.module,
                        run_no,
                        run.input_payload,
                        run.result_payload,
                        payload.created_by,
                    ),
                )
                run_id = cur.fetchone()[0]
                run_ids.append(run_id)

    return SaveRunsResponse(session_id=session_id, inserted_runs=len(run_ids), run_ids=run_ids)


@app.post(
    "/api/admin/bootstrap",
    responses={
        401: {"description": "Invalid bootstrap token"},
        403: {"description": "Bootstrap token is not configured"},
        500: {"description": "SQL files missing"},
    },
)
def bootstrap_schema_and_seed(
    x_bootstrap_token: Annotated[str | None, Header()] = None,
) -> dict[str, Any]:
    expected = os.getenv("ADMIN_BOOTSTRAP_TOKEN", "").strip()
    if not expected:
        raise HTTPException(status_code=403, detail="bootstrap token is not configured")
    if x_bootstrap_token != expected:
        raise HTTPException(status_code=401, detail="invalid bootstrap token")

    if not SCHEMA_FILE.exists() or not SEED_FILE.exists():
        raise HTTPException(status_code=500, detail="schema/seed SQL files are missing")

    schema_sql = SCHEMA_FILE.read_text(encoding="utf-8")
    seed_sql = SEED_FILE.read_text(encoding="utf-8")

    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(schema_sql)
            cur.execute(seed_sql)

    return {"ok": True, "message": "Schema and seed applied"}
