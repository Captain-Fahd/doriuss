-- The entity has always required display_name; make the column agree (CONTEXT.md known issue #1).
UPDATE users SET display_name = username WHERE display_name IS NULL;
ALTER TABLE users ALTER COLUMN display_name SET NOT NULL;
