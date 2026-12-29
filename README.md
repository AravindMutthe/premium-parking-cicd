# Premium Parking CI/CD

**Live service:** https://4pllwsxnqjrhewxxtsst5kpkgy0cwiov.lambda-url.ap-south-1.on.aws/
(`/health` reports the deployed commit SHA as `version`)

End-to-end CI/CD pipeline that runs on every commit to `main` and deploys to
AWS Lambda (Mumbai, `ap-south-1`), where the latest code is running and
observable.

## Workload Credit.

The application — a small Python 3.12 + Flask task-manager REST API with
`/health`, Prometheus `/metrics`, and pytest tests — is by
**Chandrashekhar** ([Chandrashekhar-cloud/cicd-flask-app](https://github.com/Chandrashekhar-cloud/cicd-flask-app)),
used here with credit as the workload for this pipeline exercise. The CI/CD
pipeline, AWS infrastructure, container adaptation, and deployment
automation in this repository are the work being demonstrated.

## Architecture

```
git push (main)
      |
      v
GitHub Actions
  1. Test        pytest + coverage gate (>= 80%)
  2. Auth        OIDC -> AWS IAM role (short-lived, no stored keys)
  3. Build       Docker image tagged with the commit SHA
  4. Push        Amazon ECR (scan-on-push, keep last 5 images)
  5. Scan        Trivy container vulnerability scan (CRITICAL/HIGH)
  6. Deploy      AWS Lambda container image + public Function URL
  7. Verify      smoke test: live /health must report the pushed SHA
```

## Choices and why

- **GitHub Actions** — CI/CD next to the code, no server to maintain.
- **OIDC instead of access keys** — GitHub mints a short-lived token; AWS
  trusts only this repository's `main` branch (immutable subject format with
  owner/repo IDs). No long-lived AWS credentials exist in GitHub.
- **Least-privilege IAM** — the deploy role can only push to this one ECR
  repository and deploy this one Lambda function; the execution role has
  basic CloudWatch Logs permissions only. See `infra/bootstrap.yaml`.
- **Docker + ECR, SHA-tagged** — immutable, traceable releases; rollback is
  redeploying a previous SHA tag. The same image could move to ECS later.
- **Lambda + Web Adapter** — the Flask app runs unmodified as a normal HTTP
  server inside the container; Lambda scales to zero and stays near-free at
  this usage. Logs go to CloudWatch Logs.
- **Trivy + ECR scan-on-push** — shift-left container security in CI and at
  the registry.
- **Smoke test gate** — the pipeline only passes when the live `/health`
  reports the exact commit that was pushed, proving latest code is running.

## Endpoints (live)

- `GET /` — app info, version (deployed commit SHA), endpoint list
- `GET /health` — status, version, uptime
- `GET /api/tasks` (+ POST/PATCH/DELETE) — task CRUD (in-memory demo data)
- `GET /api/info`, `GET /api/stats` — runtime info and stats
- `GET /metrics` — Prometheus metrics (request counter, duration histogram)

## One-time setup

1. Deploy `infra/bootstrap.yaml` (CloudFormation, `ap-south-1`) — creates the
   ECR repository, GitHub OIDC provider, deploy role, execution role.
2. Set GitHub Actions variables from the stack outputs:
   `AWS_ROLE_ARN`, `LAMBDA_EXECUTION_ROLE_ARN` (identifiers, not secrets).
3. Push to `main`. The pipeline creates the Lambda function and its public
   Function URL on first run, and updates the image on every later run.

## Cost

Lambda at this usage is within always-free limits; ECR storage for a few
images is a few US cents per month. Delete the CloudFormation stack and the
Lambda function to remove everything.

## Production next steps

API Gateway with an authorizer in front of Lambda, canary deployments with
automatic rollback on CloudWatch alarms, a real database for tasks, staging
environment per pull request, and Trivy as a failing gate instead of
report-only.
