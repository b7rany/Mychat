-- Apply after MessageMention has been created.
ALTER TABLE "MessageMention" ADD COLUMN IF NOT EXISTS "readAt" TIMESTAMP(3);
