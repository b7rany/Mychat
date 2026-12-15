ALTER TABLE "BroadcastSpeakerRequest"
  ADD CONSTRAINT "BroadcastSpeakerRequest_userId_fkey"
  FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
CREATE INDEX "BroadcastSpeakerRequest_userId_idx" ON "BroadcastSpeakerRequest"("userId");
