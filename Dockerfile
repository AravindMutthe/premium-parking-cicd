FROM public.ecr.aws/docker/library/python:3.12-slim

# AWS Lambda Web Adapter: lets this normal Flask HTTP server run on Lambda
COPY --from=public.ecr.aws/awsguru/aws-lambda-adapter:1.1.0 /lambda-adapter /opt/extensions/lambda-adapter

WORKDIR /app

COPY requirements-runtime.txt .
RUN pip install --no-cache-dir -r requirements-runtime.txt

COPY app.py .

# Commit SHA is baked in at build time so /health reports the deployed commit
ARG COMMIT_SHA=dev
ENV APP_VERSION=${COMMIT_SHA}
ENV PORT=8080
ENV AWS_LWA_READINESS_CHECK_PATH=/health

EXPOSE 8080
CMD ["python", "app.py"]
