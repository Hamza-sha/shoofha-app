# Shoofha Backend

باك إند تطبيق شوفها — FastAPI + PostgreSQL

## Quick Start

### 1. Install Dependencies
```bash
cd backend
pip install -r requirements.txt
```

### 2. Configure Environment & Database
لتسهيل التشغيل محلياً دون الحاجة لتنصيب PostgreSQL، تم ضبط قاعدة البيانات الافتراضية لتكون **SQLite**:
1. انسخ ملف الإعدادات:
   ```bash
   cp .env.example .env
   ```
2. تأكد أن سطر قاعدة البيانات في ملف `.env` هو:
   ```env
   DATABASE_URL=sqlite+aiosqlite:///./shoofha.db
   ```

### 3. Seed Data (إنشاء البيانات التجريبية)
قم بتشغيل سكربت التغذية لإنشاء المتاجر والريلز والمستخدمين الافتراضيين:
```bash
python seed.py
```

### 4. Run Server (تشغيل السيرفر)
شغّل السيرفر على المنفذ `8888` (المنفذ المعتمد في تطبيق Flutter):
```bash
uvicorn main:app --reload --port 8888
```

### 6. Open API Docs
- Swagger UI: http://localhost:8000/docs
- ReDoc: http://localhost:8000/redoc

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/api/v1/auth/signup` | تسجيل حساب جديد |
| POST | `/api/v1/auth/login` | تسجيل دخول |
| POST | `/api/v1/auth/send-otp` | إرسال رمز تحقق |
| POST | `/api/v1/auth/verify-otp` | تأكيد رمز التحقق |
| GET | `/api/v1/users/me` | بيانات المستخدم |
| GET | `/api/v1/stores` | قائمة المتاجر |
| GET | `/api/v1/products` | قائمة المنتجات |
| GET | `/api/v1/categories` | التصنيفات |
| GET | `/api/v1/reels` | الريلز |
| GET | `/api/v1/cart` | السلة |
| POST | `/api/v1/orders` | إنشاء طلب |
| GET | `/api/v1/messages/conversations` | المحادثات |
| POST | `/api/v1/upload/image` | رفع صورة |

## Test Accounts (after seed)

| Name | Phone | Password |
|------|-------|----------|
| أحمد محمد | +962791234567 | 123456 |
| سارة علي | +962792345678 | 123456 |
| محمد خالد | +962793456789 | 123456 |
| نور حسن | +962794567890 | 123456 |

## Tech Stack
- **FastAPI** — async Python web framework
- **PostgreSQL** — database
- **SQLAlchemy 2.0** — async ORM
- **Alembic** — migrations
- **JWT** — authentication
- **Pydantic v2** — validation
