"""Codes à usage unique basés sur le temps (TOTP, RFC 6238), pour la double authentification.

Compatible avec Google Authenticator, Microsoft Authenticator, FreeOTP... : HMAC-SHA1, 6 chiffres, période de 30 s.
Bibliothèque standard uniquement (hmac, hashlib, base64) : aucune dépendance de plus.
"""
import base64
import hashlib
import hmac
import secrets
import struct
from datetime import datetime
from urllib.parse import quote

PERIOD = 30
DIGITS = 6
WINDOW = 1  # tolère un pas avant/après (horloge du téléphone un peu décalée)


def generate_secret() -> str:
    """Clé secrète aléatoire de 160 bits, encodée en base32 (ce que l'application d'authentification attend)."""
    return base64.b32encode(secrets.token_bytes(20)).decode("ascii").rstrip("=")


def _key(secret: str) -> bytes:
    padded = secret.upper() + "=" * (-len(secret) % 8)
    return base64.b32decode(padded)


def code_at_step(secret: str, step: int, digits: int = DIGITS, digest=hashlib.sha1) -> str:
    """Code du pas `step` (RFC 4226 : troncature dynamique du HMAC)."""
    mac = hmac.new(_key(secret), struct.pack(">Q", step), digest).digest()
    offset = mac[-1] & 0x0F
    number = struct.unpack(">I", mac[offset : offset + 4])[0] & 0x7FFFFFFF
    return str(number % 10**digits).zfill(digits)


def current_step(at: datetime) -> int:
    return int(at.timestamp()) // PERIOD


def verify(secret: str, code: str, at: datetime, last_used_step: int | None = None) -> int | None:
    """Renvoie le pas correspondant au code (pour empêcher sa réutilisation), ou None s'il est faux.

    Un code déjà utilisé (pas inférieur ou égal au dernier accepté) est refusé : on ne peut pas rejouer un code volé.
    """
    cleaned = "".join(ch for ch in code if ch.isdigit())
    if len(cleaned) != DIGITS:
        return None
    now = current_step(at)
    for step in range(now - WINDOW, now + WINDOW + 1):
        if last_used_step is not None and step <= last_used_step:
            continue
        if hmac.compare_digest(code_at_step(secret, step), cleaned):
            return step
    return None


def provisioning_uri(secret: str, account: str, issuer: str = "beWise") -> str:
    """Lien « otpauth:// » : l'application d'authentification le lit (QR code) ou on saisit la clé à la main."""
    label = quote(f"{issuer}:{account}")
    return f"otpauth://totp/{label}?secret={secret}&issuer={quote(issuer)}&algorithm=SHA1&digits={DIGITS}&period={PERIOD}"
