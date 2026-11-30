DROP TRIGGER church_event_push ON events;
DROP TRIGGER church_announcement_push ON announcements;
DROP FUNCTION queue_church_push();
DELETE FROM chat_push_deliveries WHERE kind IN ('announcement', 'church_event');
DELETE FROM chat_push_jobs WHERE kind IN ('announcement', 'church_event');
ALTER TABLE chat_push_jobs DROP CONSTRAINT chat_push_jobs_kind_check;
ALTER TABLE chat_push_jobs ADD CONSTRAINT chat_push_jobs_kind_check
    CHECK (kind IN ('community', 'event', 'direct'));
DROP TABLE password_change_challenges;
ALTER TABLE users
    DROP COLUMN notifications_muted,
    DROP COLUMN password_change_otp_auth_time;
