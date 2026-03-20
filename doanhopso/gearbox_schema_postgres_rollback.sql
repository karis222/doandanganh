BEGIN;

DROP VIEW IF EXISTS vw_session_formula_report;

DROP INDEX IF EXISTS idx_calculation_run_values_formula;
DROP INDEX IF EXISTS idx_calculation_run_values_run;
DROP INDEX IF EXISTS idx_calculation_runs_created_by;
DROP INDEX IF EXISTS idx_calculation_runs_session_module;
DROP INDEX IF EXISTS idx_formula_variables_formula;
DROP INDEX IF EXISTS idx_formula_library_module_active;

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

COMMIT;
