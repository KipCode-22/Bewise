"""Erreur métier unique, convertie en réponse HTTP propre par FastAPI."""
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse


class AppError(Exception):
    """`code` : identifiant stable que l'application peut tester (ex. OTP_REQUIRED), en plus du message lisible."""

    def __init__(self, status_code: int, detail: str, code: str | None = None, headers: dict | None = None) -> None:
        super().__init__(detail)
        self.status_code = status_code
        self.detail = detail
        self.code = code
        self.headers = headers


async def _app_error_handler(_request: Request, exc: AppError) -> JSONResponse:
    headers = {"WWW-Authenticate": "Bearer"} if exc.status_code == 401 else {}
    headers.update(exc.headers or {})
    content = {"detail": exc.detail} if exc.code is None else {"detail": exc.detail, "code": exc.code}
    return JSONResponse(status_code=exc.status_code, content=content, headers=headers or None)


def register_exception_handlers(app: FastAPI) -> None:
    app.add_exception_handler(AppError, _app_error_handler)
