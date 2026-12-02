from fastapi import Request

from app.core.config import settings


def client_ip(request: Request) -> str | None:
    """Adresse IP du client, utilisée pour la limite des tentatives de connexion et le journal.

    Derrière un proxy de confiance (TRUST_PROXY_HEADERS=true, ex. Vercel), la vraie adresse est dans X-Real-IP ou la
    première entrée de X-Forwarded-For ; sinon, c'est l'adresse de la connexion (développement, Docker local).
    """
    if settings.trust_proxy_headers:
        real_ip = request.headers.get("x-real-ip", "").strip()
        if real_ip:
            return real_ip[:45]
        forwarded = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
        if forwarded:
            return forwarded[:45]
    return request.client.host if request.client else None
