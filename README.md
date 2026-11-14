# Finance App

Application mobile intelligente de gestion des finances personnelles.
Flutter (mobile) · FastAPI (API) · PostgreSQL (base de données).

## Lancer le backend (Docker)

```bash
cp .env.example .env          # puis éditer les mots de passe
docker compose up --build
```
- API : http://localhost:8000/health · Documentation interactive : http://localhost:8000/docs
- Base : http://localhost:8000/health/db doit répondre `{"status":"ok","database":"up"}`

## Tests backend (sans Docker)

```bash
cd backend
python -m venv .venv && source .venv/bin/activate    # Windows : .venv\Scripts\activate
pip install -r requirements-dev.txt
pytest
```

## Mobile

Voir `docs/etape-0.md`.
