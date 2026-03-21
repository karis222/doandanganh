BEGIN;

-- =========================
-- 1) Seed users (demo)
-- =========================
INSERT INTO users (email, password_hash, full_name, role, is_active)
VALUES
('admin@gearbox.local', 'demo_hash_admin', 'System Admin', 'admin', TRUE),
('engineer1@gearbox.local', 'demo_hash_user', 'Engineer One', 'user', TRUE)
ON CONFLICT (email) DO UPDATE
SET
    full_name = EXCLUDED.full_name,
    role = EXCLUDED.role,
    is_active = EXCLUDED.is_active,
    updated_at = NOW();

-- =========================
-- 2) Seed motor catalog
-- =========================
INSERT INTO motor_catalog
(motor_code, power_kw, rpm_nominal, voltage, efficiency, manufacturer, standard, is_active, extra)
VALUES
('Y2-90L-2',   2.2000, 2840.0000, 380.00, 0.8600, 'Generic', 'IEC 60034', TRUE, '{"phase":3}'::jsonb),
('Y2-100L-4',  3.0000, 1430.0000, 380.00, 0.8800, 'Generic', 'IEC 60034', TRUE, '{"phase":3}'::jsonb),
('Y2-112M-4',  4.0000, 1445.0000, 380.00, 0.8950, 'Generic', 'IEC 60034', TRUE, '{"phase":3}'::jsonb),
('Y2-132S-4',  5.5000, 1460.0000, 380.00, 0.9050, 'Generic', 'IEC 60034', TRUE, '{"phase":3}'::jsonb),
('Y2-160M-4', 11.0000, 1470.0000, 380.00, 0.9200, 'Generic', 'IEC 60034', TRUE, '{"phase":3}'::jsonb)
ON CONFLICT (motor_code) DO UPDATE
SET
    power_kw = EXCLUDED.power_kw,
    rpm_nominal = EXCLUDED.rpm_nominal,
    voltage = EXCLUDED.voltage,
    efficiency = EXCLUDED.efficiency,
    manufacturer = EXCLUDED.manufacturer,
    standard = EXCLUDED.standard,
    is_active = EXCLUDED.is_active,
    extra = EXCLUDED.extra,
    updated_at = NOW();

-- =========================
-- 3) Seed material catalog
-- =========================
INSERT INTO material_catalog
(material_code, material_name, hardness, sigma_h_lim, sigma_f_lim, heat_treatment, standard, density_kg_m3, is_active, extra)
VALUES
('C45-N',          'Steel 45 (Normalized)',       'HB 170-217',  980.0000, 320.0000, 'Normalized',    'TCVN/ISO', 7850.0000, TRUE, '{"group":"gear"}'::jsonb),
('40Cr-QT',        '40Cr (Quenched+Tempered)',    'HRC 28-32',  1180.0000, 420.0000, 'Q&T',           'TCVN/ISO', 7850.0000, TRUE, '{"group":"gear"}'::jsonb),
('20MnCr5-Carb',   '20MnCr5 (Carburized)',        'HRC 58-62',  1500.0000, 520.0000, 'Carburized',    'DIN EN',   7820.0000, TRUE, '{"group":"gear"}'::jsonb),
('42CrMo4-QT',     '42CrMo4 (Q&T)',               'HRC 30-36',  1300.0000, 460.0000, 'Q&T',           'DIN EN',   7850.0000, TRUE, '{"group":"shaft"}'::jsonb),
('GCr15-BRG',      'GCr15 Bearing Steel',         'HRC 60-64',  1600.0000, 550.0000, 'Through hard.', 'GB/ISO',   7810.0000, TRUE, '{"group":"bearing"}'::jsonb)
ON CONFLICT (material_code) DO UPDATE
SET
    material_name = EXCLUDED.material_name,
    hardness = EXCLUDED.hardness,
    sigma_h_lim = EXCLUDED.sigma_h_lim,
    sigma_f_lim = EXCLUDED.sigma_f_lim,
    heat_treatment = EXCLUDED.heat_treatment,
    standard = EXCLUDED.standard,
    density_kg_m3 = EXCLUDED.density_kg_m3,
    is_active = EXCLUDED.is_active,
    extra = EXCLUDED.extra,
    updated_at = NOW();

-- =========================
-- 4) Seed bearing catalog
-- =========================
INSERT INTO bearing_catalog
(bearing_code, bearing_type, d_mm, outer_d_mm, width_b_mm, C_dynamic, C0_static, standard, is_active, extra)
VALUES
('6205',  'deep_groove_ball', 25.0000, 52.0000, 15.0000, 14.0000,  7.8000, 'ISO 15', TRUE, '{"series":"62"}'::jsonb),
('6206',  'deep_groove_ball', 30.0000, 62.0000, 16.0000, 19.5000, 11.2000, 'ISO 15', TRUE, '{"series":"62"}'::jsonb),
('6308',  'deep_groove_ball', 40.0000, 90.0000, 23.0000, 40.5000, 24.0000, 'ISO 15', TRUE, '{"series":"63"}'::jsonb),
('30206', 'tapered_roller',   30.0000, 62.0000, 17.2500, 35.1000, 33.5000, 'ISO 355', TRUE, '{"series":"302"}'::jsonb),
('30208', 'tapered_roller',   40.0000, 80.0000, 19.7500, 54.2000, 56.0000, 'ISO 355', TRUE, '{"series":"302"}'::jsonb)
ON CONFLICT (bearing_code) DO UPDATE
SET
    bearing_type = EXCLUDED.bearing_type,
    d_mm = EXCLUDED.d_mm,
    outer_d_mm = EXCLUDED.outer_d_mm,
    width_b_mm = EXCLUDED.width_b_mm,
    C_dynamic = EXCLUDED.C_dynamic,
    C0_static = EXCLUDED.C0_static,
    standard = EXCLUDED.standard,
    is_active = EXCLUDED.is_active,
    extra = EXCLUDED.extra,
    updated_at = NOW();

-- =========================
-- 5) Demo project + session + input + chosen motor + transmission
-- =========================
WITH owner_row AS (
    SELECT id AS owner_id
    FROM users
    WHERE email = 'engineer1@gearbox.local'
    LIMIT 1
), upsert_project AS (
    INSERT INTO projects (owner_id, code, name, description, status)
    SELECT owner_id, 'GBX-001', 'Thung tron 2 cap non-tru', 'Demo project from use-case spec', 'in_progress'
    FROM owner_row
    ON CONFLICT (owner_id, code) DO UPDATE
    SET
        name = EXCLUDED.name,
        description = EXCLUDED.description,
        status = EXCLUDED.status,
        updated_at = NOW()
    RETURNING id
)
INSERT INTO project_sessions (project_id, version_no, is_active, created_by, note)
SELECT p.id, 1, TRUE, o.owner_id, 'Initial baseline'
FROM upsert_project p
CROSS JOIN owner_row o
ON CONFLICT (project_id, version_no) DO UPDATE
SET
    is_active = TRUE,
    created_by = EXCLUDED.created_by,
    note = EXCLUDED.note
;

-- =========================
-- 5b) Project-level one-to-one summary tables
-- =========================
WITH p AS (
    SELECT pr.id AS project_id
    FROM projects pr
    JOIN users u ON u.id = pr.owner_id
    WHERE pr.code = 'GBX-001' AND u.email = 'engineer1@gearbox.local'
    LIMIT 1
)
INSERT INTO system_inputs
    (project_id, power_p, speed_n, lifetime_l, eff_coupling, eff_belt, eff_bevel_gear,
     eff_spur_gear, eff_bearing, ratio_belt_pre, ratio_gearbox_pre, source_payload)
SELECT
    project_id, 5.5000, 1450.0000, 12000.0000, 1.0000, 0.9600, 0.9700,
    0.9800, 0.9900, 2.8571, 2.9200,
    '{"seed":"baseline"}'::jsonb
FROM p
ON CONFLICT (project_id) DO UPDATE
SET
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
    source_payload = EXCLUDED.source_payload,
    updated_at = NOW()
;

WITH p AS (
    SELECT pr.id AS project_id
    FROM projects pr
    JOIN users u ON u.id = pr.owner_id
    WHERE pr.code = 'GBX-001' AND u.email = 'engineer1@gearbox.local'
    LIMIT 1
)
INSERT INTO kinematics_results
    (project_id, motor_power_selected, motor_speed_selected, u_total, u_belt, u_gearbox,
     u_bevel, u_spur, shaft_matrix_data, source_payload)
SELECT
    project_id, 6.0900, 1450.0000, 24.5000, 2.8571, 8.5264,
    2.9200, 2.9200,
    '{"shaft_1":{"P":6.09,"n":1450},"shaft_2":{"P":6.09,"n":496,"T":117.3},"load":{"P":5.5,"n":59.2}}'::jsonb,
    '{"seed":"baseline"}'::jsonb
FROM p
ON CONFLICT (project_id) DO UPDATE
SET
    motor_power_selected = EXCLUDED.motor_power_selected,
    motor_speed_selected = EXCLUDED.motor_speed_selected,
    u_total = EXCLUDED.u_total,
    u_belt = EXCLUDED.u_belt,
    u_gearbox = EXCLUDED.u_gearbox,
    u_bevel = EXCLUDED.u_bevel,
    u_spur = EXCLUDED.u_spur,
    shaft_matrix_data = EXCLUDED.shaft_matrix_data,
    source_payload = EXCLUDED.source_payload,
    updated_at = NOW()
;

WITH p AS (
    SELECT pr.id AS project_id
    FROM projects pr
    JOIN users u ON u.id = pr.owner_id
    WHERE pr.code = 'GBX-001' AND u.email = 'engineer1@gearbox.local'
    LIMIT 1
)
INSERT INTO belt_drive_calculations
    (project_id, belt_type, diameter_d1, diameter_d2, center_distance_a, belt_length_l,
     num_belts_z, initial_tension_f0, radial_force_fr, source_payload)
SELECT
    project_id, 'B', 140.0000, 400.0000, 700.0000, 2497.2000,
    5, NULL, 3100.0000, '{"seed":"baseline"}'::jsonb
FROM p
ON CONFLICT (project_id) DO UPDATE
SET
    belt_type = EXCLUDED.belt_type,
    diameter_d1 = EXCLUDED.diameter_d1,
    diameter_d2 = EXCLUDED.diameter_d2,
    center_distance_a = EXCLUDED.center_distance_a,
    belt_length_l = EXCLUDED.belt_length_l,
    num_belts_z = EXCLUDED.num_belts_z,
    initial_tension_f0 = EXCLUDED.initial_tension_f0,
    radial_force_fr = EXCLUDED.radial_force_fr,
    source_payload = EXCLUDED.source_payload,
    updated_at = NOW()
;

WITH p AS (
    SELECT pr.id AS project_id
    FROM projects pr
    JOIN users u ON u.id = pr.owner_id
    WHERE pr.code = 'GBX-001' AND u.email = 'engineer1@gearbox.local'
    LIMIT 1
)
INSERT INTO bevel_gear_calculations
    (project_id, material_1, material_2, allowable_contact_stress, allowable_bending_stress,
     module_te, z1, z2, pitch_cone_angle_1, pitch_cone_angle_2, face_width_b, source_payload)
SELECT
    project_id, 'C45-N', '40Cr-QT', 1100.0000, 320.0000,
    4.0000, 13, 38, NULL, NULL, 45.0000, '{"seed":"baseline"}'::jsonb
FROM p
ON CONFLICT (project_id) DO UPDATE
SET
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
    source_payload = EXCLUDED.source_payload,
    updated_at = NOW()
;

WITH p AS (
    SELECT pr.id AS project_id
    FROM projects pr
    JOIN users u ON u.id = pr.owner_id
    WHERE pr.code = 'GBX-001' AND u.email = 'engineer1@gearbox.local'
    LIMIT 1
)
INSERT INTO spur_gear_calculations
    (project_id, material_1, material_2, module_m, z1, z2, center_distance_aw,
     face_width_bw, contact_ratio_epsilon, source_payload)
SELECT
    project_id, 'C45-N', '40Cr-QT', 4.0000, 13, 38, 210.0000,
    45.0000, NULL, '{"seed":"baseline"}'::jsonb
FROM p
ON CONFLICT (project_id) DO UPDATE
SET
    material_1 = EXCLUDED.material_1,
    material_2 = EXCLUDED.material_2,
    module_m = EXCLUDED.module_m,
    z1 = EXCLUDED.z1,
    z2 = EXCLUDED.z2,
    center_distance_aw = EXCLUDED.center_distance_aw,
    face_width_bw = EXCLUDED.face_width_bw,
    contact_ratio_epsilon = EXCLUDED.contact_ratio_epsilon,
    source_payload = EXCLUDED.source_payload,
    updated_at = NOW()
;

-- =========================
-- 6) Minimal scenario for UC08
-- =========================
WITH s AS (
    SELECT ps.id AS session_id
    FROM project_sessions ps
    JOIN projects p ON p.id = ps.project_id
    JOIN users u ON u.id = p.owner_id
    WHERE p.code = 'GBX-001' AND u.email = 'engineer1@gearbox.local' AND ps.version_no = 1
    LIMIT 1
)
INSERT INTO design_scenarios (session_id, scenario_name, description, snapshot_payload)
SELECT session_id, 'PA-A_C45', 'Scenario A with Steel 45 baseline', '{"material":"C45-N"}'::jsonb
FROM s
ON CONFLICT (session_id, scenario_name) DO UPDATE
SET
    description = EXCLUDED.description,
    snapshot_payload = EXCLUDED.snapshot_payload
;

WITH s AS (
    SELECT ds.id AS scenario_id
    FROM design_scenarios ds
    JOIN project_sessions ps ON ps.id = ds.session_id
    JOIN projects p ON p.id = ps.project_id
    WHERE p.code = 'GBX-001' AND ds.scenario_name = 'PA-A_C45'
    LIMIT 1
)
INSERT INTO scenario_results (scenario_id, metric_name, metric_value, unit, group_name)
SELECT scenario_id, 'gearbox_mass', 82.350000, 'kg', 'overall' FROM s
UNION ALL
SELECT scenario_id, 'safety_factor_min', 1.620000, '-', 'strength' FROM s
UNION ALL
SELECT scenario_id, 'center_distance_stage2', 215.000000, 'mm', 'geometry' FROM s
;

-- =========================
-- 7) Formula library from Huy Phuc.pdf
-- =========================
INSERT INTO formula_library
(formula_code, title, module, expression_text, expression_latex, description, source_ref, is_active)
VALUES
('TOTAL_EFFICIENCY', 'Overall transmission efficiency', 'motor_selection',
 'eta_total = eta_belt * eta_bevel * eta_spur * eta_bearing^k',
 '\\eta_{total}=\\eta_{belt}\\cdot\\eta_{bevel}\\cdot\\eta_{spur}\\cdot\\eta_{bearing}^{k}',
 'Combined efficiency used before selecting motor power.',
 'Huy Phuc.pdf', TRUE),
('MOTOR_POWER_REQUIRED', 'Required motor power', 'motor_selection',
 'P_required_kw = P_work_kw / eta_total',
 'P_{required}=\\frac{P_{work}}{\\eta_{total}}',
 'Minimum motor rated power based on load and system efficiency.',
 'Huy Phuc.pdf', TRUE),
('TOTAL_RATIO', 'Total transmission ratio', 'ratio_allocation',
 'u_total = n_motor_rpm / n_output_rpm',
 'u_{total}=\\frac{n_{motor}}{n_{output}}',
 'Overall ratio used for ratio split among belt and gear stages.',
 'Huy Phuc.pdf', TRUE),
('RATIO_PRODUCT_CHECK', 'Ratio split consistency check', 'ratio_allocation',
 'u_total = u_belt * u_bevel * u_spur',
 'u_{total}=u_{belt}\\cdot u_{bevel}\\cdot u_{spur}',
 'Confirms multiplication of stage ratios equals total ratio.',
 'Huy Phuc.pdf', TRUE),
('BELT_SPEED', 'Belt velocity', 'belt_design',
 'v_belt_m_s = pi * d1_mm * n1_rpm / 60000',
 'v=\\frac{\\pi d_1 n_1}{60000}',
 'Linear velocity of the driving belt pulley.',
 'Huy Phuc.pdf', TRUE),
('BELT_WRAP_ANGLE', 'Wrap angle on small pulley', 'belt_design',
 'alpha1_deg = 180 - 57.3 * (d2_mm - d1_mm) / a_mm',
 '\\alpha_1=180-57.3\\frac{(d_2-d_1)}{a}',
 'Used in correction factor for allowable belt power.',
 'Huy Phuc.pdf', TRUE),
('BELT_LENGTH_PRELIM', 'Preliminary belt length', 'belt_design',
 'L_mm = 2*a_mm + 1.57*(d1_mm + d2_mm) + ((d2_mm - d1_mm)^2)/(4*a_mm)',
 'L=2a+1.57(d_1+d_2)+\\frac{(d_2-d_1)^2}{4a}',
 'Initial estimation of belt length for sizing and standard lookup.',
 'Huy Phuc.pdf', TRUE),
('BELT_COUNT', 'Estimated belt count', 'belt_design',
 'z_belt = P_design_kw / (P_allow_per_belt_kw * c_alpha * c_length)',
 'z=\\frac{P_{design}}{P_{allow}c_{\\alpha}c_L}',
 'Estimated number of parallel belts after correction factors.',
 'Huy Phuc.pdf', TRUE),
('SPUR_CENTER_DISTANCE', 'Spur gear center distance', 'gear_design',
 'a_w_mm = 0.5 * m_mm * (z1 + z2)',
 'a_w=\\frac{m(z_1+z_2)}{2}',
 'Basic geometric relation for spur gear center distance.',
 'Huy Phuc.pdf', TRUE),
('BEVEL_PITCH_DIAMETER', 'Bevel pitch diameters', 'gear_design',
 'd1_mm = m_mm * z1; d2_mm = m_mm * z2',
 'd_1=mz_1,\\ d_2=mz_2',
 'Simplified initial pitch diameter estimate for bevel stage.',
 'Huy Phuc.pdf', TRUE),
('SPUR_MODULE_ESTIMATE', 'Spur module estimate', 'gear_design',
 'm_est_mm = k_aw * a_w_mm',
 'm\\approx k_{aw}a_w',
 'Rule-of-thumb estimate prior to selecting standard module value.',
 'Huy Phuc.pdf', TRUE),
('SPUR_TEETH_SPLIT', 'Pinion and gear tooth count', 'gear_design',
 'z1 = (2*a_w_mm)/(m_mm*(u+1)); z2 = u*z1',
 'z_1=\\frac{2a_w}{m(u+1)},\\ z_2=uz_1',
 'Tooth split relation from module, center distance and ratio.',
 'Huy Phuc.pdf', TRUE),
('GEAR_TANGENTIAL_FORCE', 'Tangential force on gear', 'gear_strength',
 'F_t_N = 2 * T_Nmm / d_mm',
 'F_t=\\frac{2T}{d}',
 'Base load for gear contact and bending stress check.',
 'Huy Phuc.pdf', TRUE),
('CONTACT_STRESS_ESTIMATE', 'Estimated contact stress', 'gear_strength',
 'sigma_H = Z_H * Z_E * sqrt((K_H * F_t_N)/(b_mm * d1_mm))',
 '\\sigma_H=Z_HZ_E\\sqrt{\\frac{K_HF_t}{bd_1}}',
 'Calculation form for contact stress prior to pass/fail check.',
 'Huy Phuc.pdf', TRUE),
('BENDING_STRESS_ESTIMATE', 'Estimated bending stress', 'gear_strength',
 'sigma_F = (K_F * F_t_N) / (b_mm * m_mm * Y_F)',
 '\\sigma_F=\\frac{K_FF_t}{bmY_F}',
 'Calculation form for tooth root bending stress.',
 'Huy Phuc.pdf', TRUE),
('CONTACT_STRESS_CHECK', 'Contact stress verification', 'gear_strength',
 'sigma_H <= sigma_H_allow',
 '\\sigma_H \\le \\sigma_{H,allow}',
 'Pass condition for pitting/contact fatigue.',
 'Huy Phuc.pdf', TRUE),
('BENDING_STRESS_CHECK', 'Bending stress verification', 'gear_strength',
 'sigma_F <= sigma_F_allow',
 '\\sigma_F \\le \\sigma_{F,allow}',
 'Pass condition for tooth root bending fatigue.',
 'Huy Phuc.pdf', TRUE),
('SHAFT_TORQUE_FROM_POWER', 'Shaft torque from power and speed', 'shaft_design',
 'T_Nm = 9550 * P_kw / n_rpm',
 'T=\\frac{9550P}{n}',
 'Converts transmitted power and speed to torque.',
 'Huy Phuc.pdf', TRUE),
('SHAFT_EQ_STRESS', 'Equivalent shaft stress', 'shaft_design',
 'sigma_eq_MPa = sqrt(sigma_b_MPa^2 + 3*tau_t_MPa^2)',
 '\\sigma_{eq}=\\sqrt{\\sigma_b^2+3\\tau_t^2}',
 'Von Mises equivalent stress for combined bending and torsion.',
 'Huy Phuc.pdf', TRUE),
('SHAFT_SAFETY_FACTOR', 'Shaft safety factor', 'shaft_design',
 'n_s = sigma_allow_MPa / sigma_eq_MPa',
 'n_s=\\frac{\\sigma_{allow}}{\\sigma_{eq}}',
 'Shaft pass criteria against allowable stress.',
 'Huy Phuc.pdf', TRUE),
('BEARING_EQ_DYNAMIC_LOAD', 'Equivalent dynamic bearing load', 'bearing_selection',
 'P_eq = X * F_r + Y * F_a',
 'P=X F_r + Y F_a',
 'Equivalent load used for bearing life calculation.',
 'Huy Phuc.pdf', TRUE),
('BEARING_LIFE_HOURS', 'Basic rating life in hours', 'bearing_selection',
 'L10h = (10^6 / (60*n_rpm)) * (C_dynamic / P_eq)^p',
 'L_{10h}=\\frac{10^6}{60n}\\left(\\frac{C}{P}\\right)^p',
 'Bearing life estimate based on dynamic capacity and equivalent load.',
 'Huy Phuc.pdf', TRUE)
ON CONFLICT (formula_code) DO UPDATE
SET
    title = EXCLUDED.title,
    module = EXCLUDED.module,
    expression_text = EXCLUDED.expression_text,
    expression_latex = EXCLUDED.expression_latex,
    description = EXCLUDED.description,
    source_ref = EXCLUDED.source_ref,
    is_active = EXCLUDED.is_active,
    updated_at = NOW();

INSERT INTO formula_variables
(formula_id, var_symbol, var_name, unit, default_value, description)
SELECT f.id, v.var_symbol, v.var_name, v.unit, v.default_value, v.description
FROM formula_library f
JOIN (
    VALUES
    ('TOTAL_EFFICIENCY', 'eta_belt', 'Belt transmission efficiency', '-', 0.96000000, 'Efficiency of belt stage.'),
    ('TOTAL_EFFICIENCY', 'eta_bevel', 'Bevel gear stage efficiency', '-', 0.97000000, 'Efficiency of bevel stage.'),
    ('TOTAL_EFFICIENCY', 'eta_spur', 'Spur gear stage efficiency', '-', 0.98000000, 'Efficiency of spur stage.'),
    ('TOTAL_EFFICIENCY', 'eta_bearing', 'Bearing pair efficiency', '-', 0.99000000, 'Efficiency factor per bearing pair.'),
    ('TOTAL_EFFICIENCY', 'k', 'Bearing pair count exponent', '-', 3.00000000, 'Number of bearing pairs or equivalent exponent.'),
    ('MOTOR_POWER_REQUIRED', 'P_work_kw', 'Required working power', 'kW', NULL, 'Power demand at working machine.'),
    ('MOTOR_POWER_REQUIRED', 'eta_total', 'Overall efficiency', '-', NULL, 'Result from total efficiency formula.'),
    ('TOTAL_RATIO', 'n_motor_rpm', 'Motor speed', 'rpm', NULL, 'Rated motor rotational speed.'),
    ('TOTAL_RATIO', 'n_output_rpm', 'Output shaft speed', 'rpm', NULL, 'Required output speed at driven machine.'),
    ('RATIO_PRODUCT_CHECK', 'u_total', 'Total ratio', '-', NULL, 'Overall transmission ratio.'),
    ('RATIO_PRODUCT_CHECK', 'u_belt', 'Belt stage ratio', '-', NULL, 'Ratio of belt stage.'),
    ('RATIO_PRODUCT_CHECK', 'u_bevel', 'Bevel stage ratio', '-', NULL, 'Ratio of bevel stage.'),
    ('RATIO_PRODUCT_CHECK', 'u_spur', 'Spur stage ratio', '-', NULL, 'Ratio of spur stage.'),
    ('BELT_SPEED', 'd1_mm', 'Driving pulley diameter', 'mm', NULL, 'Pitch diameter of driving pulley.'),
    ('BELT_SPEED', 'n1_rpm', 'Driving pulley rotational speed', 'rpm', NULL, 'Speed at pulley 1.'),
    ('BELT_WRAP_ANGLE', 'd1_mm', 'Driving pulley diameter', 'mm', NULL, 'Pitch diameter of driving pulley.'),
    ('BELT_WRAP_ANGLE', 'd2_mm', 'Driven pulley diameter', 'mm', NULL, 'Pitch diameter of driven pulley.'),
    ('BELT_WRAP_ANGLE', 'a_mm', 'Center distance', 'mm', NULL, 'Pulley center distance.'),
    ('BELT_LENGTH_PRELIM', 'a_mm', 'Center distance', 'mm', NULL, 'Pulley center distance.'),
    ('BELT_LENGTH_PRELIM', 'd1_mm', 'Driving pulley diameter', 'mm', NULL, 'Pitch diameter of driving pulley.'),
    ('BELT_LENGTH_PRELIM', 'd2_mm', 'Driven pulley diameter', 'mm', NULL, 'Pitch diameter of driven pulley.'),
    ('BELT_COUNT', 'P_design_kw', 'Design power', 'kW', NULL, 'Corrected design power for belt drive.'),
    ('BELT_COUNT', 'P_allow_per_belt_kw', 'Allowable power per belt', 'kW', NULL, 'Catalog allowable single-belt power.'),
    ('BELT_COUNT', 'c_alpha', 'Wrap-angle factor', '-', 1.00000000, 'Correction by wrap angle.'),
    ('BELT_COUNT', 'c_length', 'Length factor', '-', 1.00000000, 'Correction by standard belt length.'),
    ('SPUR_CENTER_DISTANCE', 'm_mm', 'Module', 'mm', NULL, 'Selected standard module.'),
    ('SPUR_CENTER_DISTANCE', 'z1', 'Pinion teeth', '-', NULL, 'Tooth count of pinion.'),
    ('SPUR_CENTER_DISTANCE', 'z2', 'Gear teeth', '-', NULL, 'Tooth count of gear.'),
    ('BEVEL_PITCH_DIAMETER', 'm_mm', 'Module', 'mm', NULL, 'Selected standard module.'),
    ('BEVEL_PITCH_DIAMETER', 'z1', 'Pinion teeth', '-', NULL, 'Tooth count of pinion.'),
    ('BEVEL_PITCH_DIAMETER', 'z2', 'Gear teeth', '-', NULL, 'Tooth count of gear.'),
    ('SPUR_MODULE_ESTIMATE', 'k_aw', 'Module estimate coefficient', '-', 0.01500000, 'Empirical coefficient in selected range.'),
    ('SPUR_MODULE_ESTIMATE', 'a_w_mm', 'Center distance', 'mm', NULL, 'Estimated center distance.'),
    ('SPUR_TEETH_SPLIT', 'a_w_mm', 'Center distance', 'mm', NULL, 'Selected center distance.'),
    ('SPUR_TEETH_SPLIT', 'm_mm', 'Module', 'mm', NULL, 'Selected standard module.'),
    ('SPUR_TEETH_SPLIT', 'u', 'Gear ratio of stage', '-', NULL, 'Target ratio for the gear stage.'),
    ('GEAR_TANGENTIAL_FORCE', 'T_Nmm', 'Torque', 'N.mm', NULL, 'Torque at the checked gear.'),
    ('GEAR_TANGENTIAL_FORCE', 'd_mm', 'Pitch diameter', 'mm', NULL, 'Pitch diameter at checked wheel.'),
    ('CONTACT_STRESS_ESTIMATE', 'Z_H', 'Zone factor', '-', NULL, 'Contact geometry factor.'),
    ('CONTACT_STRESS_ESTIMATE', 'Z_E', 'Elasticity factor', '-', NULL, 'Material elasticity factor.'),
    ('CONTACT_STRESS_ESTIMATE', 'K_H', 'Load factor for contact', '-', NULL, 'Dynamic and overload factor.'),
    ('CONTACT_STRESS_ESTIMATE', 'F_t_N', 'Tangential force', 'N', NULL, 'Tangential force at pitch circle.'),
    ('CONTACT_STRESS_ESTIMATE', 'b_mm', 'Face width', 'mm', NULL, 'Tooth face width.'),
    ('CONTACT_STRESS_ESTIMATE', 'd1_mm', 'Pinion pitch diameter', 'mm', NULL, 'Pitch diameter of pinion.'),
    ('BENDING_STRESS_ESTIMATE', 'K_F', 'Load factor for bending', '-', NULL, 'Dynamic and overload factor for root stress.'),
    ('BENDING_STRESS_ESTIMATE', 'F_t_N', 'Tangential force', 'N', NULL, 'Tangential force at pitch circle.'),
    ('BENDING_STRESS_ESTIMATE', 'b_mm', 'Face width', 'mm', NULL, 'Tooth face width.'),
    ('BENDING_STRESS_ESTIMATE', 'm_mm', 'Module', 'mm', NULL, 'Selected module.'),
    ('BENDING_STRESS_ESTIMATE', 'Y_F', 'Form factor', '-', NULL, 'Tooth root form factor.'),
    ('CONTACT_STRESS_CHECK', 'sigma_H', 'Calculated contact stress', 'MPa', NULL, 'Result from contact stress estimate.'),
    ('CONTACT_STRESS_CHECK', 'sigma_H_allow', 'Allowable contact stress', 'MPa', NULL, 'Material-based allowable value.'),
    ('BENDING_STRESS_CHECK', 'sigma_F', 'Calculated bending stress', 'MPa', NULL, 'Result from bending stress estimate.'),
    ('BENDING_STRESS_CHECK', 'sigma_F_allow', 'Allowable bending stress', 'MPa', NULL, 'Material-based allowable value.'),
    ('SHAFT_TORQUE_FROM_POWER', 'P_kw', 'Transmitted power', 'kW', NULL, 'Power on shaft section.'),
    ('SHAFT_TORQUE_FROM_POWER', 'n_rpm', 'Shaft speed', 'rpm', NULL, 'Rotational speed of shaft section.'),
    ('SHAFT_EQ_STRESS', 'sigma_b_MPa', 'Bending stress', 'MPa', NULL, 'Nominal bending stress on shaft.'),
    ('SHAFT_EQ_STRESS', 'tau_t_MPa', 'Torsional shear stress', 'MPa', NULL, 'Nominal torsional stress on shaft.'),
    ('SHAFT_SAFETY_FACTOR', 'sigma_allow_MPa', 'Allowable stress', 'MPa', NULL, 'Allowable stress by material and treatment.'),
    ('SHAFT_SAFETY_FACTOR', 'sigma_eq_MPa', 'Equivalent stress', 'MPa', NULL, 'Equivalent stress from combined loading.'),
    ('BEARING_EQ_DYNAMIC_LOAD', 'X', 'Radial factor', '-', NULL, 'Catalog factor X.'),
    ('BEARING_EQ_DYNAMIC_LOAD', 'F_r', 'Radial load', 'N', NULL, 'Applied radial load.'),
    ('BEARING_EQ_DYNAMIC_LOAD', 'Y', 'Axial factor', '-', NULL, 'Catalog factor Y.'),
    ('BEARING_EQ_DYNAMIC_LOAD', 'F_a', 'Axial load', 'N', NULL, 'Applied axial load.'),
    ('BEARING_LIFE_HOURS', 'n_rpm', 'Bearing speed', 'rpm', NULL, 'Rotational speed of bearing.'),
    ('BEARING_LIFE_HOURS', 'C_dynamic', 'Dynamic load rating', 'kN', NULL, 'Catalog dynamic load rating.'),
    ('BEARING_LIFE_HOURS', 'P_eq', 'Equivalent dynamic load', 'kN', NULL, 'Result from equivalent load formula.'),
    ('BEARING_LIFE_HOURS', 'p', 'Life exponent', '-', 3.00000000, '3 for ball bearings, 10/3 for roller bearings.')
) AS v(formula_code, var_symbol, var_name, unit, default_value, description)
    ON v.formula_code = f.formula_code
ON CONFLICT (formula_id, var_symbol) DO UPDATE
SET
    var_name = EXCLUDED.var_name,
    unit = EXCLUDED.unit,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description;

COMMIT;
