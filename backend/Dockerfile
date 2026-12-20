# Serveur FastAPI Earth-Eyes IoT
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 RELOAD=false HOST=0.0.0.0 PORT=8000
WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .
# Base SQLite et clé Firebase : montées en volumes, jamais copiées dans l'image (.dockerignore).
RUN mkdir -p /data /app/secrets && useradd --create-home serveur && chown -R serveur /data /app
USER serveur
ENV DB_PATH=/data/ferme.db

EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/sante', timeout=4)"
CMD ["python", "app.py"]
