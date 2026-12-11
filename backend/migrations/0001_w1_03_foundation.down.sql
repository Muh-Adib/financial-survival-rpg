-- Rollback W1-03 PostgreSQL 16 foundation cleanly without touching cluster-wide roles.
DROP SCHEMA IF EXISTS fsr_core CASCADE;
