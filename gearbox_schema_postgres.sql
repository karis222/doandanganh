BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'app_user_role') THEN
        CREATE TYPE app_user_role AS ENUM ('user', 'admin');
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'project_status') THEN
        CREATE TYPE project_status AS ENUM ('draft', 'in_progress', 'completed', 'archived');
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'chart_type') THEN
        CREATE TYPE chart_type AS ENUM ('bending_moment', 'torsion_moment', 'combined');
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'export_format') THEN
        CREATE TYPE export_format AS ENUM ('word', 'pdf', 'excel');
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'calc_module') THEN
        CREATE TYPE calc_module AS ENUM (
            'motor_selection',
            'ratio_allocation',
            'belt_design',
            'gear_design',
            'gear_strength',
            'shaft_design',
            'bearing_selection'
        );
    END IF;
END $$;

CREATE TABLE IF NOT EXISTS users (
    id BIGSERIAL PRIMARY KEY,
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    full_name VARCHAR(255) NOT NULL,
    role app_user_role NOT NULL DEFAULT 'user',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS projects (
    id BIGSERIAL PRIMARY KEY,
    owner_id BIGINT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    code VARCHAR(50) NOT NULL,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    status project_status NOT NULL DEFAULT 'draft',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_projects_owner_code UNIQUE (owner_id, code)
);

ALTER TABLE projects
    ADD COLUMN IF NOT EXISTS user_id BIGINT REFERENCES users(id) ON DELETE RESTRICT;

ALTER TABLE projects
    ADD COLUMN IF NOT EXISTS project_name VARCHAR(255);

UPDATE projects
SET
    user_id = COALESCE(user_id, owner_id),
    project_name = COALESCE(project_name, name)
WHERE user_id IS NULL OR project_name IS NULL;

CREATE TABLE IF NOT EXISTS project_sessions (
    id BIGSERIAL PRIMARY KEY,
    project_id BIGINT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
    version_no INTEGER NOT NULL CHECK (version_no > 0),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_by BIGINT REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    note TEXT,
    CONSTRAINT uq_project_sessions_project_version UNIQUE (project_id, version_no)
);

CREATE TABLE IF NOT EXISTS system_inputs (
    id BIGSERIAL PRIMARY KEY,
    project_id BIGINT NOT NULL UNIQUE REFERENCES projects(id) ON DELETE CASCADE,
    power_p DOUBLE PRECISION,
    speed_n DOUBLE PRECISION,
    lifetime_l DOUBLE PRECISION,
    eff_coupling DOUBLE PRECISION,
    eff_belt DOUBLE PRECISION,
    eff_bevel_gear DOUBLE PRECISION,
    eff_spur_gear DOUBLE PRECISION,
    eff_bearing DOUBLE PRECISION,
    ratio_belt_pre DOUBLE PRECISION,
    ratio_gearbox_pre DOUBLE PRECISION,
    source_payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE system_inputs
    ADD COLUMN IF NOT EXISTS working_years DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_total_pre DOUBLE PRECISION;

CREATE TABLE IF NOT EXISTS kinematics_results (
    id BIGSERIAL PRIMARY KEY,
    project_id BIGINT NOT NULL UNIQUE REFERENCES projects(id) ON DELETE CASCADE,
    motor_power_selected DOUBLE PRECISION,
    motor_speed_selected DOUBLE PRECISION,
    u_total DOUBLE PRECISION,
    u_belt DOUBLE PRECISION,
    u_gearbox DOUBLE PRECISION,
    u_bevel DOUBLE PRECISION,
    u_spur DOUBLE PRECISION,
    shaft_matrix_data JSONB,
    source_payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE kinematics_results
    ADD COLUMN IF NOT EXISTS speed_preliminary DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS motor_power_catalog DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS power_shaft_i DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS power_shaft_ii DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS power_shaft_iii DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS speed_shaft_i DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS speed_shaft_ii DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS speed_shaft_iii DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS torque_shaft_i DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS torque_shaft_ii DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS torque_shaft_iii DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS torque_motor DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS torque_load DOUBLE PRECISION;

CREATE TABLE IF NOT EXISTS belt_drive_calculations (
    id BIGSERIAL PRIMARY KEY,
    project_id BIGINT NOT NULL UNIQUE REFERENCES projects(id) ON DELETE CASCADE,
    belt_type VARCHAR(50),
    diameter_d1 DOUBLE PRECISION,
    diameter_d2 DOUBLE PRECISION,
    center_distance_a DOUBLE PRECISION,
    belt_length_l DOUBLE PRECISION,
    num_belts_z INTEGER,
    initial_tension_f0 DOUBLE PRECISION,
    radial_force_fr DOUBLE PRECISION,
    source_payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE belt_drive_calculations
    ADD COLUMN IF NOT EXISTS power_p1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS speed_n1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_target DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS diameter_min DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS diameter_d1_pre DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS diameter_d2_pre DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS slip_factor DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_actual DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_error_pct DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS center_distance_pre DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS belt_length_pre DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS belt_length_std DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS center_distance_recalc DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS wrap_angle_deg DOUBLE PRECISION;

CREATE TABLE IF NOT EXISTS bevel_gear_calculations (
    id BIGSERIAL PRIMARY KEY,
    project_id BIGINT NOT NULL UNIQUE REFERENCES projects(id) ON DELETE CASCADE,
    material_1 VARCHAR(255),
    material_2 VARCHAR(255),
    allowable_contact_stress DOUBLE PRECISION,
    allowable_bending_stress DOUBLE PRECISION,
    module_te DOUBLE PRECISION,
    z1 INTEGER,
    z2 INTEGER,
    pitch_cone_angle_1 DOUBLE PRECISION,
    pitch_cone_angle_2 DOUBLE PRECISION,
    face_width_b DOUBLE PRECISION,
    source_payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE bevel_gear_calculations
    ADD COLUMN IF NOT EXISTS power_p1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS torque_t1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS speed_n1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_input DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS lifetime_hours DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS hardness_hb1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS hardness_hb2 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS sigma_b1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS sigma_b2 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS sigma_ch1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS sigma_ch2 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS safety_contact DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS safety_bending DOUBLE PRECISION;

CREATE TABLE IF NOT EXISTS spur_gear_calculations (
    id BIGSERIAL PRIMARY KEY,
    project_id BIGINT NOT NULL UNIQUE REFERENCES projects(id) ON DELETE CASCADE,
    material_1 VARCHAR(255),
    material_2 VARCHAR(255),
    module_m DOUBLE PRECISION,
    z1 INTEGER,
    z2 INTEGER,
    center_distance_aw DOUBLE PRECISION,
    face_width_bw DOUBLE PRECISION,
    contact_ratio_epsilon DOUBLE PRECISION,
    source_payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE spur_gear_calculations
    ADD COLUMN IF NOT EXISTS power_p2 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS torque_t2 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS speed_n2 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_total_input DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_u1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS ratio_u2 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS lifetime_hours DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS hardness_hb1 DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS hardness_hb2 DOUBLE PRECISION;

CREATE TABLE IF NOT EXISTS motor_catalog (
    id BIGSERIAL PRIMARY KEY,
    motor_code VARCHAR(100) NOT NULL UNIQUE,
    power_kw NUMERIC(14,4) NOT NULL CHECK (power_kw > 0),
    rpm_nominal NUMERIC(14,4) NOT NULL CHECK (rpm_nominal > 0),
    voltage NUMERIC(10,2),
    efficiency NUMERIC(6,4) CHECK (efficiency > 0 AND efficiency <= 1),
    manufacturer VARCHAR(255),
    standard VARCHAR(255),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    extra JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS material_catalog (
    id BIGSERIAL PRIMARY KEY,
    material_code VARCHAR(100) NOT NULL UNIQUE,
    material_name VARCHAR(255) NOT NULL,
    hardness VARCHAR(100),
    sigma_h_lim NUMERIC(14,4),
    sigma_f_lim NUMERIC(14,4),
    heat_treatment VARCHAR(255),
    standard VARCHAR(255),
    density_kg_m3 NUMERIC(14,4),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    extra JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS shaft_designs (
    id BIGSERIAL PRIMARY KEY,
    session_id BIGINT NOT NULL REFERENCES project_sessions(id) ON DELETE CASCADE,
    shaft_name VARCHAR(100) NOT NULL,
    diameter_steps_payload JSONB,
    torque_nm NUMERIC(14,4),
    bending_moment_payload JSONB,
    equivalent_stress NUMERIC(14,4),
    safety_factor NUMERIC(14,4),
    passed BOOLEAN,
    result_payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_shaft_designs_session_name UNIQUE (session_id, shaft_name)
);

CREATE TABLE IF NOT EXISTS bearing_catalog (
    id BIGSERIAL PRIMARY KEY,
    bearing_code VARCHAR(100) NOT NULL UNIQUE,
    bearing_type VARCHAR(100) NOT NULL,
    d_mm NUMERIC(14,4) NOT NULL CHECK (d_mm > 0),
    outer_d_mm NUMERIC(14,4) NOT NULL CHECK (outer_d_mm > 0),
    width_b_mm NUMERIC(14,4) NOT NULL CHECK (width_b_mm > 0),
    C_dynamic NUMERIC(14,4),
    C0_static NUMERIC(14,4),
    standard VARCHAR(255),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    extra JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS shaft_bearing_selections (
    id BIGSERIAL PRIMARY KEY,
    shaft_design_id BIGINT NOT NULL REFERENCES shaft_designs(id) ON DELETE CASCADE,
    position_no SMALLINT NOT NULL CHECK (position_no > 0),
    bearing_catalog_id BIGINT NOT NULL REFERENCES bearing_catalog(id) ON DELETE RESTRICT,
    life_hours NUMERIC(14,4),
    load_equivalent NUMERIC(14,4),
    passed BOOLEAN,
    note TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_shaft_bearing_position UNIQUE (shaft_design_id, position_no)
);

CREATE TABLE IF NOT EXISTS force_diagrams (
    id BIGSERIAL PRIMARY KEY,
    session_id BIGINT NOT NULL REFERENCES project_sessions(id) ON DELETE CASCADE,
    shaft_name VARCHAR(100),
    chart_type chart_type NOT NULL,
    data_payload JSONB NOT NULL,
    image_path TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS design_scenarios (
    id BIGSERIAL PRIMARY KEY,
    session_id BIGINT NOT NULL REFERENCES project_sessions(id) ON DELETE CASCADE,
    scenario_name VARCHAR(255) NOT NULL,
    description TEXT,
    based_on_scenario_id BIGINT REFERENCES design_scenarios(id) ON DELETE SET NULL,
    snapshot_payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_design_scenarios_session_name UNIQUE (session_id, scenario_name)
);

CREATE TABLE IF NOT EXISTS scenario_results (
    id BIGSERIAL PRIMARY KEY,
    scenario_id BIGINT NOT NULL REFERENCES design_scenarios(id) ON DELETE CASCADE,
    metric_name VARCHAR(100) NOT NULL,
    metric_value NUMERIC(20,6) NOT NULL,
    unit VARCHAR(50),
    group_name VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS formula_library (
    id BIGSERIAL PRIMARY KEY,
    formula_code VARCHAR(100) NOT NULL UNIQUE,
    title VARCHAR(255) NOT NULL,
    module calc_module NOT NULL,
    expression_text TEXT NOT NULL,
    expression_latex TEXT,
    description TEXT,
    source_ref VARCHAR(255),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS formula_variables (
    id BIGSERIAL PRIMARY KEY,
    formula_id BIGINT NOT NULL REFERENCES formula_library(id) ON DELETE CASCADE,
    var_symbol VARCHAR(50) NOT NULL,
    var_name VARCHAR(255) NOT NULL,
    unit VARCHAR(50),
    default_value NUMERIC(20,8),
    description TEXT,
    CONSTRAINT uq_formula_variables_formula_symbol UNIQUE (formula_id, var_symbol)
);

CREATE TABLE IF NOT EXISTS calculation_runs (
    id BIGSERIAL PRIMARY KEY,
    session_id BIGINT NOT NULL REFERENCES project_sessions(id) ON DELETE CASCADE,
    module calc_module NOT NULL,
    run_no INTEGER NOT NULL CHECK (run_no > 0),
    input_payload JSONB,
    result_payload JSONB,
    created_by BIGINT REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_calculation_runs_session_module_run UNIQUE (session_id, module, run_no)
);

CREATE TABLE IF NOT EXISTS calculation_run_values (
    id BIGSERIAL PRIMARY KEY,
    run_id BIGINT NOT NULL REFERENCES calculation_runs(id) ON DELETE CASCADE,
    formula_id BIGINT REFERENCES formula_library(id) ON DELETE SET NULL,
    var_symbol VARCHAR(50) NOT NULL,
    var_value NUMERIC(20,8),
    var_unit VARCHAR(50),
    note TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_calculation_run_values_run_symbol UNIQUE (run_id, var_symbol)
);

CREATE TABLE IF NOT EXISTS report_exports (
    id BIGSERIAL PRIMARY KEY,
    session_id BIGINT NOT NULL REFERENCES project_sessions(id) ON DELETE CASCADE,
    format export_format NOT NULL,
    file_path TEXT NOT NULL,
    template_version VARCHAR(50),
    created_by BIGINT REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS audit_logs (
    id BIGSERIAL PRIMARY KEY,
    user_id BIGINT REFERENCES users(id) ON DELETE SET NULL,
    action VARCHAR(100) NOT NULL,
    entity_name VARCHAR(100) NOT NULL,
    entity_id BIGINT,
    payload JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE OR REPLACE VIEW vw_session_formula_report AS
SELECT
    p.id AS project_id,
    p.code AS project_code,
    p.name AS project_name,
    ps.id AS session_id,
    ps.version_no,
    f.module,
    f.formula_code,
    f.title AS formula_title,
    f.expression_text,
    f.expression_latex,
    f.description AS formula_description,
    f.source_ref,
    f.is_active,
    COALESCE(fv.variables_payload, '[]'::jsonb) AS variables_payload,
    lr.run_id AS latest_run_id,
    lr.run_no AS latest_run_no,
    lr.run_at AS latest_run_at,
    lr.result_payload AS latest_result_payload
FROM project_sessions ps
JOIN projects p ON p.id = ps.project_id
CROSS JOIN formula_library f
LEFT JOIN LATERAL (
    SELECT
        jsonb_agg(
            jsonb_build_object(
                'symbol', v.var_symbol,
                'name', v.var_name,
                'unit', v.unit,
                'default_value', v.default_value,
                'description', v.description
            )
            ORDER BY v.var_symbol
        ) AS variables_payload
    FROM formula_variables v
    WHERE v.formula_id = f.id
) fv ON TRUE
LEFT JOIN LATERAL (
    SELECT
        cr.id AS run_id,
        cr.run_no,
        cr.created_at AS run_at,
        cr.result_payload
    FROM calculation_runs cr
    WHERE cr.session_id = ps.id
      AND cr.module = f.module
    ORDER BY cr.run_no DESC, cr.created_at DESC
    LIMIT 1
) lr ON TRUE;

CREATE INDEX IF NOT EXISTS idx_projects_owner_updated_at
    ON projects (owner_id, updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_project_sessions_project_version
    ON project_sessions (project_id, version_no DESC);

CREATE INDEX IF NOT EXISTS idx_project_sessions_is_active
    ON project_sessions (is_active);

CREATE INDEX IF NOT EXISTS idx_system_inputs_project
    ON system_inputs (project_id);

CREATE INDEX IF NOT EXISTS idx_kinematics_results_project
    ON kinematics_results (project_id);

CREATE INDEX IF NOT EXISTS idx_belt_drive_calculations_project
    ON belt_drive_calculations (project_id);

CREATE INDEX IF NOT EXISTS idx_bevel_gear_calculations_project
    ON bevel_gear_calculations (project_id);

CREATE INDEX IF NOT EXISTS idx_spur_gear_calculations_project
    ON spur_gear_calculations (project_id);

CREATE INDEX IF NOT EXISTS idx_motor_catalog_active
    ON motor_catalog (is_active);

CREATE INDEX IF NOT EXISTS idx_material_catalog_active
    ON material_catalog (is_active);

CREATE INDEX IF NOT EXISTS idx_bearing_catalog_active
    ON bearing_catalog (is_active);

CREATE INDEX IF NOT EXISTS idx_shaft_designs_session
    ON shaft_designs (session_id);

CREATE INDEX IF NOT EXISTS idx_shaft_bearing_bearing_id
    ON shaft_bearing_selections (bearing_catalog_id);

CREATE INDEX IF NOT EXISTS idx_force_diagrams_session
    ON force_diagrams (session_id);

CREATE INDEX IF NOT EXISTS idx_design_scenarios_session
    ON design_scenarios (session_id);

CREATE INDEX IF NOT EXISTS idx_scenario_results_scenario
    ON scenario_results (scenario_id);

CREATE INDEX IF NOT EXISTS idx_scenario_results_metric
    ON scenario_results (metric_name);

CREATE INDEX IF NOT EXISTS idx_formula_library_module_active
    ON formula_library (module, is_active);

CREATE INDEX IF NOT EXISTS idx_formula_variables_formula
    ON formula_variables (formula_id);

CREATE INDEX IF NOT EXISTS idx_calculation_runs_session_module
    ON calculation_runs (session_id, module, run_no DESC);

CREATE INDEX IF NOT EXISTS idx_calculation_runs_created_by
    ON calculation_runs (created_by, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_calculation_run_values_run
    ON calculation_run_values (run_id);

CREATE INDEX IF NOT EXISTS idx_calculation_run_values_formula
    ON calculation_run_values (formula_id);

CREATE INDEX IF NOT EXISTS idx_report_exports_session
    ON report_exports (session_id);

CREATE INDEX IF NOT EXISTS idx_audit_logs_entity
    ON audit_logs (entity_name, entity_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_user_created
    ON audit_logs (user_id, created_at DESC);

COMMIT;
