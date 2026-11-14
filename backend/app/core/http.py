from fastapi import Request


def client_ip(request: Request) -> str | None:
    """Adresse IP du client (derrière un proxy, ce sera l'IP du proxy : à revoir au déploiement)."""
    return request.client.host if request.client else None
