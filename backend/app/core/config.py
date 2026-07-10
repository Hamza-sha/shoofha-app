import os
import secrets
from pydantic import model_validator
from pydantic_settings import BaseSettings
from functools import lru_cache


class Settings(BaseSettings):
    # Database
    # SQLite (default for development):
    #   sqlite+aiosqlite:///./shoofha.db
    # PostgreSQL (production):
    #   postgresql+asyncpg://user:password@localhost:5432/shoofha
    database_url: str = "sqlite+aiosqlite:///./shoofha.db"

    # JWT — ⚠️ MUST be overridden via .env in production
    secret_key: str = "gen-placeholder"
    algorithm: str = "HS256"
    access_token_expire_minutes: int = 1440  # 24 hours
    refresh_token_expire_days: int = 30

    # App
    app_name: str = "Shoofha"
    debug: bool = False  # Override via .env — never True in production
    allowed_origins: str = "http://localhost:3000,http://localhost:8080,http://localhost:8888"

    # OTP
    otp_secret: str = secrets.token_urlsafe(32)
    otp_expire_minutes: int = 5

    # Upload
    upload_dir: str = "./uploads"
    max_upload_size_mb: int = 10

    # SMTP (Email for OTP)
    smtp_host: str = "smtp.gmail.com"
    smtp_port: int = 587
    smtp_user: str = ""
    smtp_password: str = ""  # Gmail: use App Password
    smtp_from_email: str = "noreply@shoofha.com"

    # Redis
    redis_url: str = "redis://localhost:6379/0"

    # Admin Seed Account — ⚠️ MUST be overridden via .env
    admin_email: str = "admin@shoofha.com"
    admin_password: str = secrets.token_urlsafe(20)
    admin_phone: str = "+962700000000"
    
    # Stripe
    stripe_secret_key: str = ""
    stripe_publishable_key: str = ""
    stripe_webhook_secret: str = ""

    # Firebase Admin
    firebase_service_account_path: str = "./firebase-service-account.json"
    firebase_storage_bucket: str = ""

    # Storage mode: "local" or "firebase"
    storage_mode: str = "local"

    # Cloudflare Stream
    cloudflare_account_id: str = ""
    cloudflare_api_token: str = ""

    @model_validator(mode="after")
    def validate_production_settings(self) -> "Settings":
        if not self.debug:
            if "sqlite" in self.database_url:
                raise ValueError("SQLite is not allowed in production mode. Please set a valid PostgreSQL/MySQL database URL.")
            if self.secret_key == "gen-placeholder" or len(self.secret_key) < 32:
                raise ValueError("JWT secret_key must be set explicitly with a strong key (at least 32 characters) in .env in production.")
            if self.admin_email == "admin@shoofha.com":
                raise ValueError("Default admin_email ('admin@shoofha.com') is not allowed in production. Please override it in your .env.")
            if self.admin_phone == "+962700000000":
                raise ValueError("Default admin_phone ('+962700000000') is not allowed in production. Please override it in your .env.")
        return self

    class Config:
        env_file = os.path.join(
            os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
            ".env"
        )
        extra = "ignore"


@lru_cache()
def get_settings() -> Settings:
    # If key is default and it's dev, generate random key for local run
    s = Settings()
    if s.secret_key == "gen-placeholder" and s.debug:
        s.secret_key = secrets.token_urlsafe(64)
    return s
