package user

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// ErrTokenInvalid is returned when a refresh or reset token is unknown,
// expired, already used, or revoked.
var ErrTokenInvalid = errors.New("token is invalid or expired")

type tokenWriter interface {
	Exec(context.Context, string, ...any) (pgconn.CommandTag, error)
}

func storeRefreshToken(ctx context.Context, db tokenWriter, userID, tokenHash string, expiresAt time.Time) error {
	const q = `
		INSERT INTO refresh_tokens (user_id, token_hash, expires_at)
		VALUES ($1, $2, $3)`
	if _, err := db.Exec(ctx, q, userID, tokenHash, expiresAt); err != nil {
		return fmt.Errorf("store refresh token: %w", err)
	}
	return nil
}

// refreshToken is the subset of a stored refresh-token row used for validation.
type refreshToken struct {
	ID     string
	UserID string
}

// ConsumeRefreshToken validates a refresh token by its hash and atomically
// revokes it (rotation). It returns the owning user ID on success. A token that
// is unknown, expired, or already revoked yields ErrTokenInvalid.
func (r *Repository) ConsumeRefreshToken(ctx context.Context, tokenHash string) (userID string, err error) {
	const q = `
		UPDATE refresh_tokens
		SET revoked_at = now()
		WHERE token_hash = $1
		  AND revoked_at IS NULL
		  AND expires_at > now()
		RETURNING user_id`
	err = r.pool.QueryRow(ctx, q, tokenHash).Scan(&userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", ErrTokenInvalid
	}
	if err != nil {
		return "", fmt.Errorf("consume refresh token: %w", err)
	}
	return userID, nil
}

// RevokeRefreshToken revokes a single refresh token by its hash. It is
// idempotent: revoking an unknown or already-revoked token is not an error.
func (r *Repository) RevokeRefreshToken(ctx context.Context, tokenHash string) error {
	const q = `
		UPDATE refresh_tokens
		SET revoked_at = now()
		WHERE token_hash = $1 AND revoked_at IS NULL`
	if _, err := r.pool.Exec(ctx, q, tokenHash); err != nil {
		return fmt.Errorf("revoke refresh token: %w", err)
	}
	return nil
}

// RevokeAllRefreshTokens revokes every active refresh token for a user
// (log out everywhere).
func (r *Repository) RevokeAllRefreshTokens(ctx context.Context, userID string) error {
	const q = `
		WITH revoked AS (
			UPDATE refresh_tokens SET revoked_at = now()
			WHERE user_id = $1 AND revoked_at IS NULL
		)
		DELETE FROM chat_push_devices WHERE user_id = $1`
	if _, err := r.pool.Exec(ctx, q, userID); err != nil {
		return fmt.Errorf("revoke all refresh tokens: %w", err)
	}
	return nil
}

// StorePasswordResetToken persists the hash of a single-use reset token.
func (r *Repository) StorePasswordResetToken(ctx context.Context, userID, tokenHash string, expiresAt time.Time) error {
	const q = `
		INSERT INTO password_reset_tokens (user_id, token_hash, expires_at)
		VALUES ($1, $2, $3)`
	if _, err := r.pool.Exec(ctx, q, userID, tokenHash, expiresAt); err != nil {
		return fmt.Errorf("store password reset token: %w", err)
	}
	return nil
}

// resetPassword consumes the grant and updates the account in a single statement.
func (r *Repository) resetPassword(ctx context.Context, tokenHash, passwordHash string) error {
	const q = `
		WITH consumed AS (
			UPDATE password_reset_tokens SET used_at = now()
			WHERE token_hash = $1 AND used_at IS NULL AND expires_at > now()
			RETURNING user_id
		), updated AS (
			UPDATE users SET password_hash = $2, updated_at = now()
			WHERE id IN (SELECT user_id FROM consumed)
			RETURNING id
		), revoked AS (
			UPDATE refresh_tokens SET revoked_at = now()
			WHERE user_id IN (SELECT id FROM updated) AND revoked_at IS NULL
		), removed_devices AS (
			DELETE FROM chat_push_devices WHERE user_id IN (SELECT id FROM updated)
		)
		SELECT id FROM updated`
	var userID string
	err := r.pool.QueryRow(ctx, q, tokenHash, passwordHash).Scan(&userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrTokenInvalid
	}
	return err
}
