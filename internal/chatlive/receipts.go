package chatlive

import (
	"net/http"

	"believers_palace/internal/auth"
	"believers_palace/internal/httpx"
	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgtype"
)

func (p Postgres) GroupReceipts(h *Hub) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		room := Room{Kind: chi.URLParam(r, "kind"), ID: chi.URLParam(r, "roomId")}
		var uuid pgtype.UUID
		var input struct {
			Delivered int64 `json:"deliveredThrough"`
			Read      int64 `json:"readThrough"`
		}
		r.Body = http.MaxBytesReader(w, r.Body, 1024)
		if (room.Kind != "community" && room.Kind != "event") || uuid.Scan(room.ID) != nil ||
			httpx.DecodeJSON(r, &input) != nil || input.Read < 0 || input.Delivered < input.Read {
			httpx.Error(w, http.StatusBadRequest, "valid room and receipt required")
			return
		}
		ctx := r.Context()
		user := auth.MustFromContext(ctx)
		if !h.authorize(ctx, user, room) {
			httpx.Error(w, http.StatusForbidden, "chat access is required")
			return
		}
		if input.Delivered > 0 {
			_, err := p.Pool.Exec(ctx, `
				WITH community AS (
					SELECT chat_seq FROM communities WHERE $1='community' AND id=$2 FOR KEY SHARE
				), event AS (
					SELECT chat_seq FROM events WHERE $1='event' AND id=$2 FOR KEY SHARE
				), boundary AS (
					SELECT chat_seq AS latest FROM community
					UNION ALL SELECT chat_seq FROM event
				), changed AS (
					INSERT INTO group_chat_receipts (kind, room_id, user_id, delivered_through, read_through)
					SELECT $1,$2,$3,LEAST($4,latest),LEAST($5,latest) FROM boundary WHERE latest>0
					ON CONFLICT (kind,room_id,user_id) DO UPDATE
					SET delivered_through=GREATEST(group_chat_receipts.delivered_through,EXCLUDED.delivered_through),
					    read_through=GREATEST(group_chat_receipts.read_through,EXCLUDED.read_through)
					WHERE group_chat_receipts.delivered_through<EXCLUDED.delivered_through
					   OR group_chat_receipts.read_through<EXCLUDED.read_through
					RETURNING room_id
				)
				SELECT pg_notify('chat_changes',jsonb_build_object('kind',$1,'id',room_id)::text) FROM changed`,
				room.Kind, room.ID, user.UserID, input.Delivered, input.Read)
			if err != nil {
				httpx.Error(w, http.StatusServiceUnavailable, "could not record chat receipt")
				return
			}
		}
		var delivered, read int64
		err := p.Pool.QueryRow(ctx, `
			SELECT COALESCE(MAX(delivered_through),0) AS delivered,
			       COALESCE(MAX(read_through),0) AS read
			FROM group_chat_receipts WHERE kind=$1 AND room_id=$2 AND user_id<>$3`,
			room.Kind, room.ID, user.UserID).Scan(&delivered, &read)
		if err != nil {
			httpx.Error(w, http.StatusServiceUnavailable, "could not load chat receipts")
			return
		}
		httpx.JSON(w, http.StatusOK, map[string]int64{"deliveredThrough": delivered, "readThrough": read})
	}
}
