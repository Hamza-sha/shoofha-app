from pydantic import BaseModel


class PhoneRequest(BaseModel):
    phone: str | None = None  # +962XXXXXXXXX
    email: str | None = None  # user@example.com


class OTPVerify(BaseModel):
    phone: str | None = None
    email: str | None = None
    code: str


class ResetPasswordRequest(BaseModel):
    phone: str | None = None
    email: str | None = None
    code: str
    new_password: str


class SignupRequest(BaseModel):
    name: str
    password: str
    phone: str | None = None
    email: str | None = None


class LoginRequest(BaseModel):
    phone: str  # Can be phone number or email (we check for @ in route)
    password: str


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    user_id: str
    name: str


class RefreshRequest(BaseModel):
    refresh_token: str


class AdminLoginRequest(BaseModel):
    email: str
    password: str

class GoogleAuthRequest(BaseModel):
    id_token: str
    email: str
    name: str
    photo_url: str | None = None


class FirebaseVerifyRequest(BaseModel):
    """Sent by the client after Firebase Phone Auth confirms the SMS code.

    The Flutter app calls user.getIdToken() post-signInWithCredential and
    forwards the result here. The backend verifies it with Firebase Admin
    and marks the matching User row as verified.
    """
    id_token: str
    # Optional hint: the phone we expected to verify (used to find/create
    # the user when Firebase's token carries a phone_number claim that
    # doesn't exactly match our stored format).
    phone: str | None = None
