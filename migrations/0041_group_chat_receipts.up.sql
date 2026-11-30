CREATE TABLE group_chat_receipts (
    kind TEXT NOT NULL CHECK (kind IN ('community', 'event')),
    room_id UUID NOT NULL,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    delivered_through BIGINT NOT NULL,
    read_through BIGINT NOT NULL,
    PRIMARY KEY (kind, room_id, user_id),
    CHECK (delivered_through >= read_through AND read_through >= 0)
);

CREATE FUNCTION delete_group_chat_receipts() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM group_chat_receipts WHERE kind=TG_ARGV[0] AND room_id=OLD.id;
    RETURN NULL;
END;
$$;

CREATE TRIGGER delete_community_chat_receipts AFTER DELETE ON communities
    FOR EACH ROW EXECUTE FUNCTION delete_group_chat_receipts('community');
CREATE TRIGGER delete_event_chat_receipts AFTER DELETE ON events
    FOR EACH ROW EXECUTE FUNCTION delete_group_chat_receipts('event');
