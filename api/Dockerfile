FROM python:3.13-slim
WORKDIR /app
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
COPY requirements.txt .
RUN python -m pip install --no-cache-dir --upgrade "pip==26.2" \
    && python -m pip install --no-cache-dir -r requirements.txt
COPY app.py .
USER 10001:10001
EXPOSE 8081
HEALTHCHECK --interval=15s --timeout=3s CMD ["python","-c","import urllib.request; urllib.request.urlopen('http://127.0.0.1:8081/healthz',timeout=2)"]
CMD ["gunicorn","--bind","0.0.0.0:8081","--workers","2","--threads","2","--graceful-timeout","28","--access-logfile","-","--error-logfile","-","app:app"]
