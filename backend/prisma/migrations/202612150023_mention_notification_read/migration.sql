-- This migration sorts before the MessageMention table creation migration.
-- Add the column only when upgrading a database where the table already exists.
DO $$
BEGIN
  IF to_regclass('"MessageMention"') IS NOT NULL THEN
    ALTER TABLE "MessageMention" ADD COLUMN IF NOT EXISTS "readAt" TIMESTAMP(3);
  END IF;
END $$;
