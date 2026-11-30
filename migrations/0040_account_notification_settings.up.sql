ALTER TABLE users
    ADD COLUMN notifications_muted BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN password_change_otp_auth_time BIGINT NOT NULL DEFAULT 0;

CREATE TABLE password_change_challenges (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE chat_push_jobs DROP CONSTRAINT chat_push_jobs_kind_check;
ALTER TABLE chat_push_jobs ADD CONSTRAINT chat_push_jobs_kind_check
    CHECK (kind IN ('community', 'event', 'direct', 'announcement', 'church_event'));

CREATE FUNCTION queue_church_push() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM chat_push_devices d JOIN users u ON u.id = d.user_id
               WHERE u.church_id = NEW.church_id AND NOT u.notifications_muted) THEN
        INSERT INTO chat_push_jobs (message_id, kind, room_id)
        VALUES (NEW.id, TG_ARGV[0], NEW.church_id);
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER church_announcement_push AFTER INSERT ON announcements
    FOR EACH ROW EXECUTE FUNCTION queue_church_push('announcement');
CREATE TRIGGER church_event_push AFTER INSERT ON events
    FOR EACH ROW EXECUTE FUNCTION queue_church_push('church_event');
