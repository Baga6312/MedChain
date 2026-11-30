FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Install dependencies
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Create non-root application user
RUN addgroup --system django \
    && adduser --system --ingroup django django

# Copy application files with correct ownership
COPY --chown=django:django . .

RUN LOG_FILE_PATH=/tmp/build.jsonl DJANGO_SECRET_KEY=x DJANGO_DEBUG=0 DJANGO_ALLOWED_HOSTS=x REDIS_URL=x MEDIA_URL=/media/ MEDIA_ROOT=/app/media STORAGE_BACKEND=django.core.files.storage.FileSystemStorage DB_NAME=x DB_USER=x DB_PASSWORD=x DB_HOST=x DB_PORT=5432 python manage.py collectstatic --noinput

# Create media directory and assign ownership
RUN mkdir -p /app/media/avatars /app/logs \
    && chown -R django:django /app/media /app/logs \
    && chmod -R 755 /app/media \
    && chmod 0777 /app/logs

# Run as non-root user
USER django

EXPOSE 8000

CMD ["sh", "-c", "gunicorn config.wsgi:application --bind 0.0.0.0:${BACKEND_PORT:-8000} --worker-tmp-dir /dev/shm"]
