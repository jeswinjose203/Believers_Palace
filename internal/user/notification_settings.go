package user

import (
	"net/http"

	"believers_palace/internal/auth"
	"believers_palace/internal/httpx"
)

func (h *Handler) getNotificationSettings(w http.ResponseWriter, r *http.Request) {
	var muted bool
	ctx := r.Context()
	id := auth.MustFromContext(ctx).UserID
	if err := h.svc.repo.pool.QueryRow(ctx, "SELECT notifications_muted FROM users WHERE id=$1", id).Scan(&muted); err != nil {
		h.writeServiceError(w, err)
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]bool{"muted": muted})
}

func (h *Handler) setNotificationSettings(w http.ResponseWriter, r *http.Request) {
	var input struct {
		Muted *bool `json:"muted"`
	}
	r.Body = http.MaxBytesReader(w, r.Body, 1024)
	if httpx.DecodeJSON(r, &input) != nil || input.Muted == nil {
		h.writeServiceError(w, invalid("Choose whether to mute notifications."))
		return
	}
	ctx := r.Context()
	id := auth.MustFromContext(ctx).UserID
	if _, err := h.svc.repo.pool.Exec(ctx, `
		WITH updated AS (
			UPDATE users SET notifications_muted=$2 WHERE id=$1 RETURNING id, notifications_muted
		)
		DELETE FROM chat_push_deliveries d USING chat_push_devices device, updated u
		WHERE u.notifications_muted AND device.user_id=u.id AND d.token=device.token AND d.user_id=u.id`,
		id, *input.Muted); err != nil {
		h.writeServiceError(w, err)
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]bool{"muted": *input.Muted})
}
