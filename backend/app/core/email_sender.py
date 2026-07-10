"""
Email sender utility for OTP codes.
Uses Python's built-in smtplib — no extra dependencies needed.
For production: configure SMTP settings in .env

Gmail setup:
  1. Enable 2-Step Verification on your Google account
  2. Go to https://myaccount.google.com/apppasswords
  3. Generate an App Password for "Mail"
  4. Put that 16-char password in .env as SMTP_PASSWORD
"""

import asyncio
import logging
import smtplib
import ssl
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from functools import partial

from .config import get_settings

logger = logging.getLogger(__name__)


def is_smtp_configured() -> bool:
    """Check if SMTP credentials are properly set (not placeholder values)."""
    settings = get_settings()
    if not settings.smtp_user or not settings.smtp_password:
        return False
    # Detect common placeholder values
    placeholders = {"your-email@gmail.com", "your-app-password", "", "changeme"}
    if settings.smtp_user.lower() in placeholders:
        return False
    if settings.smtp_password.lower() in placeholders:
        return False
    return True


async def send_otp_email(to_email: str, otp_code: str) -> bool:
    """Send OTP code via email. Returns True on success."""
    settings = get_settings()

    if not is_smtp_configured():
        logger.error(
            "SMTP not configured. Set SMTP_USER and SMTP_PASSWORD in .env. "
            "For Gmail, use an App Password from https://myaccount.google.com/apppasswords"
        )
        return False

    if not to_email or "@" not in to_email:
        logger.error(f"Invalid recipient email: {to_email}")
        return False

    html_body = f"""
    <div dir="rtl" style="font-family: 'Segoe UI', Tahoma, sans-serif; max-width: 480px; margin: 0 auto; padding: 30px; background: #f8f9fa; border-radius: 16px;">
        <div style="text-align: center; margin-bottom: 24px;">
            <h1 style="color: #1B2757; margin: 0; font-size: 28px;">Shoofha</h1>
            <p style="color: #666; margin-top: 4px;">شوفها</p>
        </div>
        <div style="background: white; border-radius: 12px; padding: 32px; text-align: center; box-shadow: 0 2px 8px rgba(0,0,0,0.06);">
            <p style="color: #333; font-size: 16px; margin-bottom: 8px;">رمز التحقق الخاص بك:</p>
            <div style="font-size: 40px; font-weight: 900; letter-spacing: 12px; color: #1B2757; background: #f0f2f5; border-radius: 12px; padding: 16px 24px; display: inline-block; margin: 16px 0;">
                {otp_code}
            </div>
            <p style="color: #888; font-size: 13px; margin-top: 16px;">الرمز صالح لمدة 5 دقائق فقط</p>
            <p style="color: #aaa; font-size: 12px;">إذا ما طلبت هذا الرمز، تجاهل هذه الرسالة.</p>
        </div>
    </div>
    """

    msg = MIMEMultipart("alternative")
    msg["Subject"] = f"Shoofha — رمز التحقق: {otp_code}"
    msg["From"] = settings.smtp_from_email
    msg["To"] = to_email
    msg.attach(MIMEText(f"رمز التحقق: {otp_code}", "plain", "utf-8"))
    msg.attach(MIMEText(html_body, "html", "utf-8"))

    try:
        loop = asyncio.get_running_loop()
        await loop.run_in_executor(None, partial(_send_smtp, msg, settings))
        logger.info(f"OTP email sent successfully to {to_email}")
        return True
    except smtplib.SMTPAuthenticationError as e:
        logger.error(
            f"SMTP authentication failed. Check SMTP_USER/SMTP_PASSWORD in .env. "
            f"For Gmail, use an App Password (not your account password). Error: {e}"
        )
        return False
    except smtplib.SMTPRecipientsRefused as e:
        logger.error(f"Recipient refused by SMTP server: {to_email}. Error: {e}")
        return False
    except smtplib.SMTPException as e:
        logger.error(f"SMTP error sending to {to_email}: {e}")
        return False
    except ConnectionError as e:
        logger.error(
            f"Cannot connect to SMTP server {settings.smtp_host}:{settings.smtp_port}. "
            f"Check network and SMTP_HOST/SMTP_PORT in .env. Error: {e}"
        )
        return False
    except Exception as e:
        logger.error(f"Unexpected error sending OTP email to {to_email}: {e}")
        return False


def _send_smtp(msg: MIMEMultipart, settings):
    """Blocking SMTP send — runs in thread executor."""
    port = settings.smtp_port

    if port == 465:
        # SSL connection (SMTPS)
        context = ssl.create_default_context()
        with smtplib.SMTP_SSL(settings.smtp_host, port, timeout=15, context=context) as server:
            server.login(settings.smtp_user, settings.smtp_password)
            server.send_message(msg)
    else:
        # STARTTLS connection (port 587 or other)
        with smtplib.SMTP(settings.smtp_host, port, timeout=15) as server:
            server.ehlo()
            context = ssl.create_default_context()
            server.starttls(context=context)
            server.ehlo()
            server.login(settings.smtp_user, settings.smtp_password)
            server.send_message(msg)
