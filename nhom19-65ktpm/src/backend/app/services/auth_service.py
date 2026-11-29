from datetime import datetime, timedelta, timezone
from functools import lru_cache
import hashlib
import hmac
from pathlib import Path
import secrets
import sqlite3
from typing import Any
import uuid

import jwt
from jwt import PyJWKClient

from app.config import get_settings
from app.schemas.auth import TokenResponse, UserPublic


class AuthError(Exception):
    """Base authentication exception."""


class EmailAlreadyExistsError(AuthError):
    """Raised when registering an email that already exists."""


class InvalidCredentialsError(AuthError):
    """Raised when login credentials or JWT token are invalid."""


def _hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 200_000)
    return f"pbkdf2_sha256${salt.hex()}${digest.hex()}"


def _verify_password(password: str, stored_hash: str) -> bool:
    try:
        scheme, salt_hex, digest_hex = stored_hash.split("$", 2)
    except ValueError:
        return False
    if scheme != "pbkdf2_sha256":
        return False
    salt = bytes.fromhex(salt_hex)
    expected = bytes.fromhex(digest_hex)
    actual = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 200_000)
    return hmac.compare_digest(actual, expected)


class AuthService:
    """
    SQLite-backed user management and dual JWT verification service:
    supports both local HS256 JWT tokens and Supabase Auth JWT tokens (HS256 or JWKS RS256/ES256).
    """

    def __init__(
        self,
        db_path: str,
        secret_key: str,
        algorithm: str = "HS256",
        expire_minutes: int = 1440,
        supabase_url: str = "",
        supabase_jwt_secret: str = "",
        supabase_jwt_audience: str = "authenticated",
    ) -> None:
        self.db_path = db_path
        self.secret_key = secret_key
        self.algorithm = algorithm
        self.expire_minutes = expire_minutes
        self.supabase_url = supabase_url.strip().rstrip("/")
        self.supabase_jwt_secret = supabase_jwt_secret.strip()
        self.supabase_jwt_audience = supabase_jwt_audience.strip() or "authenticated"
        self._jwks_client: PyJWKClient | None = None
        self._init_db()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path, timeout=10)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_db(self) -> None:
        if self.db_path != ":memory:":
            Path(self.db_path).parent.mkdir(parents=True, exist_ok=True)
        with self._connect() as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS users (
                    id TEXT PRIMARY KEY,
                    full_name TEXT NOT NULL,
                    email TEXT UNIQUE NOT NULL,
                    password_hash TEXT NOT NULL,
                    created_at TEXT NOT NULL
                )
                """
            )
            conn.commit()

    def _get_jwks_client(self) -> PyJWKClient:
        if self._jwks_client is None:
            jwks_url = f"{self.supabase_url}/auth/v1/.well-known/jwks.json"
            self._jwks_client = PyJWKClient(jwks_url)
        return self._jwks_client

    def register_user(self, full_name: str, email: str, password: str) -> UserPublic:
        normalized_email = email.strip().lower()
        user_id = f"usr_{uuid.uuid4().hex[:12]}"
        created_at = datetime.now(timezone.utc).isoformat()
        password_hash = _hash_password(password)

        try:
            with self._connect() as conn:
                conn.execute(
                    """
                    INSERT INTO users (id, full_name, email, password_hash, created_at)
                    VALUES (?, ?, ?, ?, ?)
                    """,
                    (user_id, full_name.strip(), normalized_email, password_hash, created_at),
                )
                conn.commit()
        except sqlite3.IntegrityError as exc:
            raise EmailAlreadyExistsError("Email đã được đăng ký.") from exc

        return UserPublic(
            id=user_id,
            full_name=full_name.strip(),
            email=normalized_email,
            created_at=created_at,
        )

    def authenticate_user(self, email: str, password: str) -> UserPublic:
        normalized_email = email.strip().lower()
        with self._connect() as conn:
            row = conn.execute(
                "SELECT id, full_name, email, password_hash, created_at FROM users WHERE email = ?",
                (normalized_email,),
            ).fetchone()

        if row is None or not _verify_password(password, row["password_hash"]):
            raise InvalidCredentialsError("Email hoặc mật khẩu không chính xác.")

        return UserPublic(
            id=row["id"],
            full_name=row["full_name"],
            email=row["email"],
            created_at=row["created_at"],
        )

    def get_user_by_id(self, user_id: str) -> UserPublic | None:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT id, full_name, email, created_at FROM users WHERE id = ?",
                (user_id,),
            ).fetchone()
        if row is None:
            return None
        return UserPublic(
            id=row["id"],
            full_name=row["full_name"],
            email=row["email"],
            created_at=row["created_at"],
        )

    def issue_token(self, user: UserPublic) -> TokenResponse:
        now = datetime.now(timezone.utc)
        expires_delta = timedelta(minutes=self.expire_minutes)
        payload = {
            "sub": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "iat": int(now.timestamp()),
            "exp": int((now + expires_delta).timestamp()),
        }
        token = jwt.encode(payload, self.secret_key, algorithm=self.algorithm)
        return TokenResponse(
            access_token=token,
            token_type="bearer",
            expires_in=int(expires_delta.total_seconds()),
            user=user,
        )

    def _user_from_supabase_claims(self, payload: dict[str, Any]) -> UserPublic:
        user_id = str(payload.get("sub") or "").strip()
        if not user_id:
            raise InvalidCredentialsError("Token Supabase thiếu định danh người dùng.")
        email = str(payload.get("email") or "").strip().lower()
        metadata = payload.get("user_metadata")
        full_name = ""
        if isinstance(metadata, dict):
            full_name = str(metadata.get("full_name") or metadata.get("name") or "").strip()
        if not full_name:
            full_name = email.split("@")[0] if "@" in email else "StudyMate User"
        created_at = datetime.now(timezone.utc).isoformat()
        return UserPublic(
            id=user_id,
            full_name=full_name,
            email=email or f"{user_id}@supabase.local",
            created_at=created_at,
        )

    def _verify_supabase_token(self, token: str, alg: str) -> UserPublic | None:
        if alg in {"RS256", "ES256"} and self.supabase_url:
            try:
                signing_key = self._get_jwks_client().get_signing_key_from_jwt(token)
                payload = jwt.decode(
                    token,
                    signing_key.key,
                    algorithms=[alg],
                    audience=self.supabase_jwt_audience,
                )
                return self._user_from_supabase_claims(payload)
            except jwt.ExpiredSignatureError as exc:
                raise InvalidCredentialsError("Token Supabase JWT đã hết hạn.") from exc
            except jwt.InvalidTokenError as exc:
                raise InvalidCredentialsError("Token Supabase JWT không hợp lệ.") from exc

        if alg == "HS256" and self.supabase_jwt_secret:
            try:
                payload = jwt.decode(
                    token,
                    self.supabase_jwt_secret,
                    algorithms=["HS256"],
                    audience=self.supabase_jwt_audience,
                )
                return self._user_from_supabase_claims(payload)
            except jwt.ExpiredSignatureError as exc:
                raise InvalidCredentialsError("Token Supabase JWT đã hết hạn.") from exc
            except jwt.InvalidTokenError:
                return None

        return None

    def verify_token(self, token: str) -> UserPublic:
        try:
            header = jwt.get_unverified_header(token)
        except jwt.InvalidTokenError as exc:
            raise InvalidCredentialsError("Token JWT không hợp lệ.") from exc

        alg = str(header.get("alg") or self.algorithm)

        # 1. Try asymmetric Supabase JWKS tokens first if applicable
        if alg in {"RS256", "ES256"}:
            supabase_user = self._verify_supabase_token(token, alg)
            if supabase_user is not None:
                return supabase_user
            raise InvalidCredentialsError("Token JWT không được hỗ trợ hoặc thiếu SUPABASE_URL.")

        # 2. Try Supabase HS256 secret (when configured) if signature matches Supabase JWT
        if self.supabase_jwt_secret:
            supabase_user = self._verify_supabase_token(token, alg)
            if supabase_user is not None:
                return supabase_user

        # 3. Verify local backend HS256 JWT
        try:
            payload = jwt.decode(token, self.secret_key, algorithms=[self.algorithm])
        except jwt.ExpiredSignatureError as exc:
            raise InvalidCredentialsError("Token JWT đã hết hạn.") from exc
        except jwt.InvalidTokenError as exc:
            raise InvalidCredentialsError("Token JWT không hợp lệ.") from exc

        user_id = payload.get("sub")
        if not user_id:
            raise InvalidCredentialsError("Token JWT thiếu định danh người dùng.")

        user = self.get_user_by_id(str(user_id))
        if user is None:
            raise InvalidCredentialsError("Tài khoản của token không tồn tại.")
        return user


@lru_cache
def get_auth_service() -> AuthService:
    settings = get_settings()
    return AuthService(
        db_path=settings.auth_db_path,
        secret_key=settings.jwt_secret_key,
        algorithm=settings.jwt_algorithm,
        expire_minutes=settings.jwt_expire_minutes,
        supabase_url=settings.supabase_url,
        supabase_jwt_secret=settings.supabase_jwt_secret,
        supabase_jwt_audience=settings.supabase_jwt_audience,
    )
