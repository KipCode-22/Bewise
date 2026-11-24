from pydantic import BaseModel, EmailStr, Field


class RegisterRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)


class LoginRequest(BaseModel):
    email: str
    password: str
    # Code de l'application d'authentification, demandé seulement si la double authentification est activée.
    otp: str | None = Field(default=None, max_length=12)


class RefreshRequest(BaseModel):
    refresh_token: str


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    code: str = Field(min_length=6, max_length=12)  # code à 6 chiffres reçu par email (espaces tolérés)
    new_password: str = Field(min_length=8, max_length=128)


class ChangePasswordRequest(BaseModel):
    """Une preuve suffit : le mot de passe actuel, OU le code à 6 chiffres reçu par email."""

    current_password: str | None = None
    code: str | None = Field(default=None, min_length=6, max_length=12)
    new_password: str = Field(min_length=8, max_length=128)


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int  # durée de vie de l'access token, en secondes


class MessageResponse(BaseModel):
    message: str


class TwoFactorStatus(BaseModel):
    enabled: bool
    required: bool  # obligatoire pour ce compte (administrateur, si la configuration l'exige)


class TwoFactorSetup(BaseModel):
    """Clé à saisir dans l'application d'authentification (ou le lien otpauth:// à ouvrir / scanner)."""

    secret: str
    otpauth_uri: str


class TwoFactorCode(BaseModel):
    code: str = Field(min_length=6, max_length=12)
