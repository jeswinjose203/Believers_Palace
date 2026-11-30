package user

import (
	"context"
	"errors"
	"net/http"
	"time"

	"believers_palace/internal/auth"
	"believers_palace/internal/httpx"
	"github.com/golang-jwt/jwt/v5"
	"github.com/jackc/pgx/v5"
)

func (h *Handler) startPasswordChange(w http.ResponseWriter, r *http.Request) {
	var in struct {
		OldPassword string `json:"oldPassword"`
	}
	r.Body = http.MaxBytesReader(w, r.Body, 16<<10)
	if httpx.DecodeJSON(r, &in) != nil || len(in.OldPassword) == 0 || len(in.OldPassword) > 72 {
		h.writeServiceError(w, invalid("Enter your current password."))
		return
	}
	s := h.svc
	ctx := r.Context()
	id := auth.MustFromContext(ctx).UserID
	u, err := s.repo.GetByID(ctx, id)
	if err != nil {
		h.writeServiceError(w, err)
		return
	}
	if !auth.CheckPassword(u.PasswordHash, in.OldPassword) {
		h.writeServiceError(w, invalid("Your current password is incorrect."))
		return
	}
	if !u.PhoneVerified || u.Phone == nil {
		h.writeServiceError(w, invalid("Verify your phone number before changing your password."))
		return
	}
	phone, err := normalizeSignupPhone(*u.Phone)
	if err != nil {
		h.writeServiceError(w, err)
		return
	}
	if s.verifySignupPhone == nil {
		h.writeServiceError(w, errSignupProofUnavailable)
		return
	}
	raw, hash, err := auth.GenerateOpaqueToken()
	if err != nil {
		h.writeServiceError(w, err)
		return
	}
	tag, err := s.repo.pool.Exec(ctx, `
		INSERT INTO password_change_challenges (user_id, token_hash)
		VALUES ($1,$2)
		ON CONFLICT (user_id) DO UPDATE SET token_hash=EXCLUDED.token_hash, created_at=now()
		WHERE password_change_challenges.created_at <= now()-interval '30 seconds'`, id, hash)
	if err != nil {
		h.writeServiceError(w, err)
		return
	}
	if tag.RowsAffected() == 0 {
		httpx.ErrorCode(w, http.StatusTooManyRequests, "Wait before requesting another code.", "rate_limited")
		return
	}
	httpx.JSON(w, http.StatusOK, map[string]string{"challenge": raw, "phone": phone})
}

func (h *Handler) completePasswordChange(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Challenge       string `json:"challenge"`
		OldPassword     string `json:"oldPassword"`
		NewPassword     string `json:"newPassword"`
		FirebaseIDToken string `json:"firebaseIdToken"`
	}
	r.Body = http.MaxBytesReader(w, r.Body, 16<<10)
	if httpx.DecodeJSON(r, &in) != nil || len(in.Challenge) == 0 || len(in.Challenge) > 128 ||
		len(in.OldPassword) == 0 || len(in.OldPassword) > 72 ||
		len(in.NewPassword) < 8 || len(in.NewPassword) > 72 {
		h.writeServiceError(w, invalid("Enter your current password and a new password between 8 and 72 bytes."))
		return
	}
	id := auth.MustFromContext(r.Context()).UserID
	if err := h.svc.changePassword(r.Context(), id, in.Challenge, in.OldPassword, in.NewPassword, in.FirebaseIDToken); err != nil {
		h.writeServiceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Service) changePassword(ctx context.Context, id, challenge, oldPassword, newPassword, proof string) error {
	u, err := s.repo.GetByID(ctx, id)
	if err != nil {
		return err
	}
	if !u.PhoneVerified || u.Phone == nil || !auth.CheckPassword(u.PasswordHash, oldPassword) {
		return invalid("Your current password or verified phone number could not be confirmed.")
	}
	challengeHash := auth.HashToken(challenge)
	var created time.Time
	err = s.repo.pool.QueryRow(ctx, `SELECT created_at FROM password_change_challenges
		WHERE user_id=$1 AND token_hash=$2 AND created_at > now()-interval '10 minutes'`, id, challengeHash).Scan(&created)
	if errors.Is(err, pgx.ErrNoRows) {
		return errSignupProofInvalid
	}
	if err != nil {
		return err
	}
	if s.verifySignupPhone == nil {
		return errSignupProofUnavailable
	}
	phone, err := normalizeSignupPhone(*u.Phone)
	if err != nil {
		return err
	}
	if err = s.verifySignupPhone(ctx, proof, phone); err != nil {
		return err
	}
	// These claims come from the same token whose signature and phone were verified above.
	var claims firebasePhoneClaims
	if _, _, err = jwt.NewParser().ParseUnverified(proof, &claims); err != nil || claims.AuthTime < created.Unix() {
		return errSignupProofInvalid
	}
	hash, err := auth.HashPassword(newPassword)
	if err != nil {
		return err
	}
	tx, err := s.repo.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	tag, err := tx.Exec(ctx, `DELETE FROM password_change_challenges
		WHERE user_id=$1 AND token_hash=$2 AND created_at > now()-interval '10 minutes'`, id, challengeHash)
	if err != nil {
		return err
	}
	if tag.RowsAffected() != 1 {
		return errSignupProofInvalid
	}
	tag, err = tx.Exec(ctx, `UPDATE users
		SET password_hash=$2, password_change_otp_auth_time=$5, updated_at=now()
		WHERE id=$1 AND password_hash=$3 AND phone_verified AND phone=$4
		  AND password_change_otp_auth_time < $5`, id, hash, u.PasswordHash, *u.Phone, claims.AuthTime)
	if err != nil {
		return err
	}
	if tag.RowsAffected() != 1 {
		return errSignupProofInvalid
	}
	if _, err := tx.Exec(ctx, `DELETE FROM password_reset_tokens WHERE user_id=$1`, id); err != nil {
		return err
	}
	return tx.Commit(ctx)
}
