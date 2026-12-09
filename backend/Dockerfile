FROM python:3.12-slim

LABEL org.opencontainers.image.source="https://github.com/yangrandeza/Manga3" \
      org.opencontainers.image.licenses="MIT"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PORT=8095

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app ./app
COPY smoke_test.py ./smoke_test.py

EXPOSE 8095

CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8095} --workers 1 --timeout-keep-alive 30"]
