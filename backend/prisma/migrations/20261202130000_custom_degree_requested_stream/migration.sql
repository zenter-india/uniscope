-- UNI-53: a course typed under a stream the person typed themselves ("Others") is
-- queued under stream "Others"; this keeps the stream name they typed as a hint
-- for the admin, who then picks the real stream. Nullable, so nothing existing changes.
ALTER TABLE "custom_degrees" ADD COLUMN "requested_stream" VARCHAR(60);
