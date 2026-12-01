package user

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"

	"believers_palace/internal/auth"
	"believers_palace/internal/httpx"
)

type passwordRecoveryInput struct {
	Email           string `json:"email"`
	Phone           string `json:"phone"`
	FirebaseIDToken string `json:"firebaseIdToken"`
}

func (s *Service) recoveryAccount(ctx context.Context, in passwordRecoveryInput) (*User, error) {
	const mismatch = "Enter the email and verified mobile number registered to your account."
	email := strings.TrimSpace(in.Email)
	phone, err := normalizeSignupPhone(in.Phone)
	if err != nil || !validEmail(email) {
		return nil, invalid(mismatch)
	}
	u, err := s.repo.GetByEmail(ctx, email)
	if errors.Is(err, ErrNotFound) {
		return nil, invalid(mismatch)
	}
	if err != nil {
		return nil, err
	}
	if !u.PhoneVerified || u.Phone == nil || *u.Phone != phone {
		return nil, invalid(mismatch)
	}
	return u, nil
}

func (h *Handler) startPhoneRecovery(w http.ResponseWriter, r *http.Request) {
	var in passwordRecoveryInput
	r.Body = http.MaxBytesReader(w, r.Body, 16<<10)
	if httpx.DecodeJSON(r, &in) != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid verification request.", "bad_request")
		return
	}
	if _, err := h.svc.recoveryAccount(r.Context(), in); err != nil {
		h.writeServiceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) verifyPhoneRecovery(w http.ResponseWriter, r *http.Request) {
	var in passwordRecoveryInput
	r.Body = http.MaxBytesReader(w, r.Body, 16<<10)
	if httpx.DecodeJSON(r, &in) != nil {
		httpx.ErrorCode(w, http.StatusBadRequest, "Invalid verification request.", "bad_request")
		return
	}
	token, err := h.svc.issuePhoneResetToken(r.Context(), in)
	if err != nil {
		h.writeServiceError(w, err)
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	httpx.JSON(w, http.StatusOK, map[string]string{"token": token})
}

func (s *Service) issuePhoneResetToken(ctx context.Context, in passwordRecoveryInput) (string, error) {
	if s.verifySignupPhone == nil {
		return "", errSignupProofUnavailable
	}
	u, err := s.recoveryAccount(ctx, in)
	if err != nil {
		return "", err
	}
	if err := s.verifySignupPhone(ctx, in.FirebaseIDToken, *u.Phone); err != nil {
		return "", err
	}
	// The verifier above authenticated these claims. Use the sign-in time so
	// refreshed ID tokens from the same SMS sign-in cannot issue another grant.
	var claims firebasePhoneClaims
	if _, _, err := jwt.NewParser().ParseUnverified(in.FirebaseIDToken, &claims); err != nil {
		return "", errSignupProofInvalid
	}
	proof := auth.HashToken(fmt.Sprintf("phone-recovery:%s:%s:%d", u.ID, claims.Subject, claims.AuthTime))
	raw, hash, err := auth.GenerateOpaqueToken()
	if err != nil {
		return "", err
	}
	now := time.Now()
	tag, err := s.repo.pool.Exec(ctx, `
		WITH proof AS (
			INSERT INTO password_reset_tokens (user_id, token_hash, expires_at, used_at)
			VALUES ($1, $2, $3, now())
			ON CONFLICT (token_hash) DO NOTHING
			RETURNING user_id
		)
		INSERT INTO password_reset_tokens (user_id, token_hash, expires_at)
		SELECT user_id, $4, $5 FROM proof`,
		u.ID, proof, time.Unix(claims.AuthTime, 0).Add(10*time.Minute), hash, now.Add(s.resetTTL))
	if err != nil {
		return "", err
	}
	if tag.RowsAffected() == 0 {
		return "", errSignupProofInvalid
	}
	return raw, nil
}
