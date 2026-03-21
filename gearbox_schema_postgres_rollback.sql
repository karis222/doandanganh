BEGIN;

DROP VIEW IF EXISTS vw_session_formula_report;

DROP INDEX IF EXISTS idx_spur_gear_calculations_project;
DROP INDEX IF EXISTS idx_bevel_gear_calculations_project;
DROP INDEX IF EXISTS idx_belt_drive_calculations_project;
DROP INDEX IF EXISTS idx_kinematics_results_project;
DROP INDEX IF EXISTS idx_system_inputs_project;

DROP INDEX IF EXISTS idx_calculation_run_values_formula;
DROP INDEX IF EXISTS idx_calculation_run_values_run;
DROP INDEX IF EXISTS idx_calculation_runs_created_by;
DROP INDEX IF EXISTS idx_calculation_runs_session_module;
DROP INDEX IF EXISTS idx_formula_variables_formula;
DROP INDEX IF EXISTS idx_formula_library_module_active;
DROP INDEX IF EXISTS idx_gear_strength_checks_passed;
DROP INDEX IF EXISTS idx_gear_stages_material_gear;
DROP INDEX IF EXISTS idx_gear_stages_material_pinion;
DROP INDEX IF EXISTS idx_gear_stages_session;
DROP INDEX IF EXISTS idx_selected_motors_motor_id;

DROP TABLE IF EXISTS spur_gear_calculations;
DROP TABLE IF EXISTS bevel_gear_calculations;
DROP TABLE IF EXISTS belt_drive_calculations;
DROP TABLE IF EXISTS kinematics_results;
DROP TABLE IF EXISTS system_inputs;
DROP TABLE IF EXISTS gear_strength_checks;
DROP TABLE IF EXISTS gear_stages;
DROP TABLE IF EXISTS belt_designs;
DROP TABLE IF EXISTS transmission_allocations;
DROP TABLE IF EXISTS selected_motors;
DROP TABLE IF EXISTS input_specs;

DROP TABLE IF EXISTS calculation_run_values;
DROP TABLE IF EXISTS calculation_runs;
DROP TABLE IF EXISTS formula_variables;
DROP TABLE IF EXISTS formula_library;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_type WHERE typname = 'calc_module') THEN
        DROP TYPE calc_module;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_type WHERE typname = 'gear_type') THEN
        DROP TYPE gear_type;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_type WHERE typname = 'load_mode') THEN
        DROP TYPE load_mode;
    END IF;
END $$;

COMMIT;
