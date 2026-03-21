import os
import time
import uuid
import json
import math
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


def _as_float(value: Any) -> float | None:
    if value is None:
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    return None if math.isnan(number) else number


def _as_int(value: Any) -> int | None:
    number = _as_float(value)
    if number is None:
        return None
    return int(round(number))


def _json_text(payload: dict[str, Any]) -> str:
    return json.dumps(payload)


def _pick(payload: dict[str, Any], *keys: str) -> Any:
    for key in keys:
        if key in payload and payload.get(key) is not None:
            return payload.get(key)
    return None


def _upsert_project_one_to_one_tables(cur, project_id: int, payload: SaveRunsRequest) -> None:
    runs_by_module = {run.module: run for run in payload.runs}

    motor_run = runs_by_module.get("motor_selection")
    belt_run = runs_by_module.get("belt_design")
    gear_run = runs_by_module.get("gear_strength")
    shaft_run = runs_by_module.get("shaft_design")

    motor_in = motor_run.input_payload if motor_run else {}
    motor_out = motor_run.result_payload if motor_run else {}
    belt_in = belt_run.input_payload if belt_run else {}
    belt_out = belt_run.result_payload if belt_run else {}
    gear_in = gear_run.input_payload if gear_run else {}
    gear_out = gear_run.result_payload if gear_run else {}
    shaft_in = shaft_run.input_payload if shaft_run else {}
    shaft_out = shaft_run.result_payload if shaft_run else {}

    eff_belt = _as_float(_pick(motor_in, "etaBelt", "eta_belt"))
    eff_bevel = _as_float(_pick(motor_in, "etaBevel", "eta_bevel"))
    eff_spur = _as_float(_pick(motor_in, "etaSpur", "eta_spur"))
    eff_bearing = _as_float(_pick(motor_in, "etaBearing", "eta_bearing"))
    d1 = _as_float(_pick(belt_in, "d1", "d1_std"))
    d2 = _as_float(_pick(belt_in, "d2", "d2_std"))
    ratio_belt_pre = (d2 / d1) if d1 and d1 > 0 and d2 is not None else None
    ratio_stage = _as_float(_pick(gear_in, "uStage", "u_stage", "ratio_input"))

    cur.execute(
        """
        INSERT INTO system_inputs
            (project_id, power_p, speed_n, lifetime_l, eff_coupling, eff_belt, eff_bevel_gear,
             eff_spur_gear, eff_bearing, ratio_belt_pre, ratio_gearbox_pre, working_years, ratio_total_pre,
             source_payload, updated_at)
        VALUES
            (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s::jsonb, NOW())
        ON CONFLICT (project_id) DO UPDATE SET
            power_p = EXCLUDED.power_p,
            speed_n = EXCLUDED.speed_n,
            lifetime_l = EXCLUDED.lifetime_l,
            eff_coupling = EXCLUDED.eff_coupling,
            eff_belt = EXCLUDED.eff_belt,
            eff_bevel_gear = EXCLUDED.eff_bevel_gear,
            eff_spur_gear = EXCLUDED.eff_spur_gear,
            eff_bearing = EXCLUDED.eff_bearing,
            ratio_belt_pre = EXCLUDED.ratio_belt_pre,
            ratio_gearbox_pre = EXCLUDED.ratio_gearbox_pre,
            working_years = EXCLUDED.working_years,
            ratio_total_pre = EXCLUDED.ratio_total_pre,
            source_payload = EXCLUDED.source_payload,
            updated_at = NOW()
        """,
        (
            project_id,
            _as_float(_pick(motor_in, "pWork", "p_work", "p")),
            _as_float(_pick(motor_in, "nOutput", "n_output", "n")),
            _as_float(_pick(motor_in, "lifeL", "life_l", "l")),
            _as_float(_pick(motor_in, "etaKn", "eta_kn")),
            eff_belt,
            eff_bevel,
            eff_spur,
            eff_bearing,
            _as_float(_pick(motor_in, "uDaiPre", "u_dai_pre")) or ratio_belt_pre,
            _as_float(_pick(motor_in, "uHgtPre", "u_hgt_pre", "u_gearbox_pre")) or ratio_stage,
            _as_float(_pick(motor_in, "lifeL", "life_l", "l")),
            _as_float(_pick(motor_out, "uTotalPre", "u_total_pre")),
            _json_text(
                {
                    "motor_selection": {"input": motor_in, "output": motor_out},
                    "belt_design": {"input": belt_in, "output": belt_out},
                    "gear_strength": {"input": gear_in, "output": gear_out},
                }
            ),
        ),
    )

    u_gearbox = _as_float(_pick(motor_out, "uHgtReal", "uHgt", "u_gearbox")) or ratio_stage
    shaft_matrix = {
        "shaft_1": {
            "P": _as_float(_pick(motor_out, "pTruc1", "p_shaft_1", "pRequired")),
            "n": _as_float(_pick(motor_out, "nTruc1", "n_shaft_1", "ndc")),
            "T": _as_float(_pick(motor_out, "tTruc1", "t_shaft_1")),
        },
        "shaft_2": {
            "P": _as_float(_pick(motor_out, "pTruc2", "p_shaft_2", "pRequired")),
            "n": _as_float(_pick(motor_out, "nTruc2", "n_shaft_2", "nShaft")),
            "T": _as_float(_pick(motor_out, "tTruc2", "t_shaft_2", "tNm")),
        },
        "load": {
            "P": _as_float(_pick(motor_in, "pWork", "p_work")),
            "n": _as_float(_pick(motor_in, "nOutput", "n_output")),
            "T": _as_float(_pick(motor_out, "tTai", "t_load")),
        },
    }

    cur.execute(
        """
        INSERT INTO kinematics_results
            (project_id, motor_power_selected, motor_speed_selected, u_total, u_belt, u_gearbox,
             u_bevel, u_spur, speed_preliminary, motor_power_catalog, power_shaft_i, power_shaft_ii,
             power_shaft_iii, speed_shaft_i, speed_shaft_ii, speed_shaft_iii, torque_shaft_i,
             torque_shaft_ii, torque_shaft_iii, torque_motor, torque_load, shaft_matrix_data,
             source_payload, updated_at)
        VALUES
            (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s::jsonb, %s::jsonb, NOW())
        ON CONFLICT (project_id) DO UPDATE SET
            motor_power_selected = EXCLUDED.motor_power_selected,
            motor_speed_selected = EXCLUDED.motor_speed_selected,
            u_total = EXCLUDED.u_total,
            u_belt = EXCLUDED.u_belt,
            u_gearbox = EXCLUDED.u_gearbox,
            u_bevel = EXCLUDED.u_bevel,
            u_spur = EXCLUDED.u_spur,
            speed_preliminary = EXCLUDED.speed_preliminary,
            motor_power_catalog = EXCLUDED.motor_power_catalog,
            power_shaft_i = EXCLUDED.power_shaft_i,
            power_shaft_ii = EXCLUDED.power_shaft_ii,
            power_shaft_iii = EXCLUDED.power_shaft_iii,
            speed_shaft_i = EXCLUDED.speed_shaft_i,
            speed_shaft_ii = EXCLUDED.speed_shaft_ii,
            speed_shaft_iii = EXCLUDED.speed_shaft_iii,
            torque_shaft_i = EXCLUDED.torque_shaft_i,
            torque_shaft_ii = EXCLUDED.torque_shaft_ii,
            torque_shaft_iii = EXCLUDED.torque_shaft_iii,
            torque_motor = EXCLUDED.torque_motor,
            torque_load = EXCLUDED.torque_load,
            shaft_matrix_data = EXCLUDED.shaft_matrix_data,
            source_payload = EXCLUDED.source_payload,
            updated_at = NOW()
        """,
        (
            project_id,
            _as_float(_pick(motor_out, "pdc", "motorPowerCatalog", "pRequired")),
            _as_float(_pick(motor_out, "ndc", "motorSpeedCatalog", "nMotor")),
            _as_float(_pick(motor_out, "uTotalReal", "uTotal", "u_total")),
            _as_float(_pick(motor_in, "uDaiPre", "u_dai_pre", "uDai")) or ratio_belt_pre,
            u_gearbox,
            _as_float(_pick(motor_out, "uCon", "u_con")),
            _as_float(_pick(motor_out, "uTruCalc", "u_tru", "u_spur")),
            _as_float(_pick(motor_out, "nSoBo", "speedPreliminary")),
            _as_float(_pick(motor_out, "pdc", "motorPowerCatalog")),
            _as_float(_pick(motor_out, "pTruc1", "p_shaft_1")),
            _as_float(_pick(motor_out, "pTruc2", "p_shaft_2")),
            _as_float(_pick(motor_out, "pTruc3", "p_shaft_3")),
            _as_float(_pick(motor_out, "nTruc1", "n_shaft_1")),
            _as_float(_pick(motor_out, "nTruc2", "n_shaft_2")),
            _as_float(_pick(motor_out, "nTruc3", "n_shaft_3")),
            _as_float(_pick(motor_out, "tTruc1", "t_shaft_1")),
            _as_float(_pick(motor_out, "tTruc2", "t_shaft_2")),
            _as_float(_pick(motor_out, "tTruc3", "t_shaft_3")),
            _as_float(_pick(motor_out, "tMotor", "t_motor")),
            _as_float(_pick(motor_out, "tTai", "t_load")),
            _json_text(shaft_matrix),
            _json_text({"shaft_design": {"input": shaft_in, "output": shaft_out}}),
        ),
    )

    cur.execute(
        """
        INSERT INTO belt_drive_calculations
            (project_id, belt_type, diameter_d1, diameter_d2, center_distance_a, belt_length_l,
             num_belts_z, initial_tension_f0, radial_force_fr, power_p1, speed_n1, ratio_target,
             diameter_min, diameter_d1_pre, diameter_d2_pre, slip_factor, ratio_actual, ratio_error_pct,
             center_distance_pre, belt_length_pre, belt_length_std, center_distance_recalc,
             wrap_angle_deg, source_payload, updated_at)
        VALUES
            (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s::jsonb, NOW())
        ON CONFLICT (project_id) DO UPDATE SET
            belt_type = EXCLUDED.belt_type,
            diameter_d1 = EXCLUDED.diameter_d1,
            diameter_d2 = EXCLUDED.diameter_d2,
            center_distance_a = EXCLUDED.center_distance_a,
            belt_length_l = EXCLUDED.belt_length_l,
            num_belts_z = EXCLUDED.num_belts_z,
            initial_tension_f0 = EXCLUDED.initial_tension_f0,
            radial_force_fr = EXCLUDED.radial_force_fr,
            power_p1 = EXCLUDED.power_p1,
            speed_n1 = EXCLUDED.speed_n1,
            ratio_target = EXCLUDED.ratio_target,
            diameter_min = EXCLUDED.diameter_min,
            diameter_d1_pre = EXCLUDED.diameter_d1_pre,
            diameter_d2_pre = EXCLUDED.diameter_d2_pre,
            slip_factor = EXCLUDED.slip_factor,
            ratio_actual = EXCLUDED.ratio_actual,
            ratio_error_pct = EXCLUDED.ratio_error_pct,
            center_distance_pre = EXCLUDED.center_distance_pre,
            belt_length_pre = EXCLUDED.belt_length_pre,
            belt_length_std = EXCLUDED.belt_length_std,
            center_distance_recalc = EXCLUDED.center_distance_recalc,
            wrap_angle_deg = EXCLUDED.wrap_angle_deg,
            source_payload = EXCLUDED.source_payload,
            updated_at = NOW()
        """,
        (
            project_id,
            "V-belt",
            d1,
            d2,
            _as_float(_pick(belt_in, "a", "a_recalc", "a_std")),
            _as_float(_pick(belt_out, "lBelt", "l_std", "belt_length_l")),
            _as_int(_pick(belt_out, "zBelt", "z", "num_belts")),
            _as_float(_pick(belt_out, "f0", "F0", "initial_tension")),
            _as_float(_pick(belt_out, "fr", "Fr", "radial_force", "fr")) or _as_float(_pick(shaft_in, "fr")),
            _as_float(_pick(belt_in, "p1In", "p1", "power_p1")),
            _as_float(_pick(belt_in, "n1In", "n1", "speed_n1")),
            _as_float(_pick(belt_in, "uDai", "u_dai", "ratio_target")),
            _as_float(_pick(belt_in, "dMin", "d_min")),
            _as_float(_pick(belt_in, "d1Pre", "d1_pre")),
            _as_float(_pick(belt_in, "d2Pre", "d2_pre")),
            _as_float(_pick(belt_in, "shiftEpsilon", "slip", "epsilon")),
            _as_float(_pick(belt_out, "uNew", "u_actual")),
            _as_float(_pick(belt_out, "uErrorPct", "ratio_error_pct")),
            _as_float(_pick(belt_in, "aPre", "a_pre")),
            _as_float(_pick(belt_out, "lPre", "l_pre")),
            _as_float(_pick(belt_out, "lStd", "l_std")),
            _as_float(_pick(belt_out, "aRecalc", "a_recalc")),
            _as_float(_pick(belt_out, "alpha1", "alpha_wrap", "wrap_angle_deg")),
            _json_text({"belt_design": {"input": belt_in, "output": belt_out}}),
        ),
    )

    cur.execute(
        """
        INSERT INTO bevel_gear_calculations
            (project_id, material_1, material_2, allowable_contact_stress, allowable_bending_stress,
             module_te, z1, z2, pitch_cone_angle_1, pitch_cone_angle_2, face_width_b, power_p1,
             torque_t1, speed_n1, ratio_input, lifetime_hours, hardness_hb1, hardness_hb2,
             sigma_b1, sigma_b2, sigma_ch1, sigma_ch2, safety_contact, safety_bending,
             source_payload, updated_at)
        VALUES
            (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s::jsonb, NOW())
        ON CONFLICT (project_id) DO UPDATE SET
            material_1 = EXCLUDED.material_1,
            material_2 = EXCLUDED.material_2,
            allowable_contact_stress = EXCLUDED.allowable_contact_stress,
            allowable_bending_stress = EXCLUDED.allowable_bending_stress,
            module_te = EXCLUDED.module_te,
            z1 = EXCLUDED.z1,
            z2 = EXCLUDED.z2,
            pitch_cone_angle_1 = EXCLUDED.pitch_cone_angle_1,
            pitch_cone_angle_2 = EXCLUDED.pitch_cone_angle_2,
            face_width_b = EXCLUDED.face_width_b,
            power_p1 = EXCLUDED.power_p1,
            torque_t1 = EXCLUDED.torque_t1,
            speed_n1 = EXCLUDED.speed_n1,
            ratio_input = EXCLUDED.ratio_input,
            lifetime_hours = EXCLUDED.lifetime_hours,
            hardness_hb1 = EXCLUDED.hardness_hb1,
            hardness_hb2 = EXCLUDED.hardness_hb2,
            sigma_b1 = EXCLUDED.sigma_b1,
            sigma_b2 = EXCLUDED.sigma_b2,
            sigma_ch1 = EXCLUDED.sigma_ch1,
            sigma_ch2 = EXCLUDED.sigma_ch2,
            safety_contact = EXCLUDED.safety_contact,
            safety_bending = EXCLUDED.safety_bending,
            source_payload = EXCLUDED.source_payload,
            updated_at = NOW()
        """,
        (
            project_id,
            None,
            None,
            _as_float(_pick(gear_in, "sigmaHAllow", "sigma_h_allow", "sigma_h_allowable")),
            _as_float(_pick(gear_in, "sigmaFAllow", "sigma_f_allow", "sigma_f_allowable")),
            _as_float(_pick(gear_in, "m", "module_te")),
            _as_int(_pick(gear_out, "z1", "z1_out")),
            _as_int(_pick(gear_out, "z2", "z2_out")),
            _as_float(_pick(gear_out, "delta1", "pitch_angle_1")),
            _as_float(_pick(gear_out, "delta2", "pitch_angle_2")),
            _as_float(_pick(gear_in, "b", "face_width_b")),
            _as_float(_pick(gear_in, "p1", "p1In", "power_p1")),
            _as_float(_pick(gear_in, "t1In", "t1", "torque_t1")),
            _as_float(_pick(gear_in, "n1Bevel", "n1", "speed_n1")),
            _as_float(_pick(gear_in, "uStage", "u_stage", "ratio_input")),
            _as_float(_pick(gear_in, "lH1", "life_h", "lifetime_h")),
            _as_float(_pick(gear_in, "hb1", "hb_small", "hardness_hb1")),
            _as_float(_pick(gear_in, "hb2", "hb_large", "hardness_hb2")),
            _as_float(_pick(gear_in, "sigmaB1", "sigma_b1")),
            _as_float(_pick(gear_in, "sigmaB2", "sigma_b2")),
            _as_float(_pick(gear_in, "sigmaCh1", "sigma_ch1")),
            _as_float(_pick(gear_in, "sigmaCh2", "sigma_ch2")),
            _as_float(_pick(gear_in, "sH", "s_h", "safety_contact")),
            _as_float(_pick(gear_in, "sF", "s_f", "safety_bending")),
            _json_text({"gear_strength": {"input": gear_in, "output": gear_out}}),
        ),
    )

    cur.execute(
        """
        INSERT INTO spur_gear_calculations
            (project_id, material_1, material_2, module_m, z1, z2, center_distance_aw,
             face_width_bw, contact_ratio_epsilon, power_p2, torque_t2, speed_n2,
             ratio_total_input, ratio_u1, ratio_u2, lifetime_hours, hardness_hb1,
             hardness_hb2, source_payload, updated_at)
        VALUES
            (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s::jsonb, NOW())
        ON CONFLICT (project_id) DO UPDATE SET
            material_1 = EXCLUDED.material_1,
            material_2 = EXCLUDED.material_2,
            module_m = EXCLUDED.module_m,
            z1 = EXCLUDED.z1,
            z2 = EXCLUDED.z2,
            center_distance_aw = EXCLUDED.center_distance_aw,
            face_width_bw = EXCLUDED.face_width_bw,
            contact_ratio_epsilon = EXCLUDED.contact_ratio_epsilon,
            power_p2 = EXCLUDED.power_p2,
            torque_t2 = EXCLUDED.torque_t2,
            speed_n2 = EXCLUDED.speed_n2,
            ratio_total_input = EXCLUDED.ratio_total_input,
            ratio_u1 = EXCLUDED.ratio_u1,
            ratio_u2 = EXCLUDED.ratio_u2,
            lifetime_hours = EXCLUDED.lifetime_hours,
            hardness_hb1 = EXCLUDED.hardness_hb1,
            hardness_hb2 = EXCLUDED.hardness_hb2,
            source_payload = EXCLUDED.source_payload,
            updated_at = NOW()
        """,
        (
            project_id,
            None,
            None,
            _as_float(_pick(gear_in, "m", "module_m")),
            _as_int(_pick(gear_out, "z1", "z1_out")),
            _as_int(_pick(gear_out, "z2", "z2_out")),
            _as_float(_pick(gear_in, "aw", "aw_std", "center_distance_aw")),
            _as_float(_pick(gear_in, "b", "bw", "face_width_bw")),
            _as_float(_pick(gear_out, "epsilonAlpha", "contact_ratio_epsilon")),
            _as_float(_pick(shaft_in, "p2In", "p2", "power_p2")),
            _as_float(_pick(shaft_in, "t2In", "t2", "torque_t2")),
            _as_float(_pick(shaft_in, "n2In", "n2", "speed_n2")),
            _as_float(_pick(shaft_in, "uTotal", "u_total", "ratio_total_input")),
            _as_float(_pick(shaft_in, "u1", "ratio_u1")),
            _as_float(_pick(shaft_in, "u2", "ratio_u2")),
            _as_float(_pick(shaft_in, "lH2", "life_h", "lifetime_h")),
            _as_float(_pick(shaft_in, "hb1", "hardness_hb1")),
            _as_float(_pick(shaft_in, "hb2", "hardness_hb2")),
            _json_text({"gear_strength": {"input": gear_in, "output": gear_out}}),
        ),
    )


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

            cur.execute("SELECT project_id FROM project_sessions WHERE id = %s", (session_id,))
            project_row = cur.fetchone()
            if not project_row:
                raise HTTPException(status_code=404, detail="session not found")
            project_id = project_row[0]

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

            _upsert_project_one_to_one_tables(cur, project_id, payload)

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
