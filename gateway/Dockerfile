# Pont MQTT -> API Earth-Eyes IoT
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 TAMPON=/tampon/tampon.jsonl
WORKDIR /app
RUN pip install --no-cache-dir "paho-mqtt>=2.0" requests
COPY bridge.py simulateur.py ./
RUN mkdir -p /tampon && useradd --create-home pont && chown pont /tampon
USER pont
CMD ["python", "bridge.py"]
