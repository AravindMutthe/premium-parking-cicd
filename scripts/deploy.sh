#!/usr/bin/env bash
# Idempotent Lambda deploy: create function + public Function URL on first
# run, update the image on every later run. Prints function_url to stdout
# via $GITHUB_OUTPUT when available.
set -euo pipefail

FUNCTION_NAME="${FUNCTION_NAME:-premium-parking-api}"
IMAGE_URI="${IMAGE_URI:?IMAGE_URI is required}"
EXECUTION_ROLE_ARN="${LAMBDA_EXECUTION_ROLE_ARN:?LAMBDA_EXECUTION_ROLE_ARN is required}"
REGION="${AWS_REGION:-ap-south-1}"

if aws lambda get-function --function-name "$FUNCTION_NAME" --region "$REGION" >/dev/null 2>&1; then
  echo "Updating existing function $FUNCTION_NAME"
  aws lambda update-function-code \
    --function-name "$FUNCTION_NAME" \
    --image-uri "$IMAGE_URI" \
    --region "$REGION" >/dev/null
  aws lambda wait function-updated --function-name "$FUNCTION_NAME" --region "$REGION"
else
  echo "Creating function $FUNCTION_NAME"
  aws lambda create-function \
    --function-name "$FUNCTION_NAME" \
    --package-type Image \
    --code "ImageUri=$IMAGE_URI" \
    --role "$EXECUTION_ROLE_ARN" \
    --memory-size 512 \
    --timeout 30 \
    --region "$REGION" >/dev/null
  aws lambda wait function-active --function-name "$FUNCTION_NAME" --region "$REGION"
fi

if ! aws lambda get-function-url-config --function-name "$FUNCTION_NAME" --region "$REGION" >/dev/null 2>&1; then
  echo "Creating public Function URL"
  aws lambda create-function-url-config \
    --function-name "$FUNCTION_NAME" \
    --auth-type NONE \
    --region "$REGION" >/dev/null
fi

# Public Function URL needs BOTH permissions (current AWS requirement).
# Tolerate ResourceConflict so re-runs stay idempotent.
add_permission() {
  local sid="$1"; shift
  if ! out=$(aws lambda add-permission \
      --function-name "$FUNCTION_NAME" \
      --statement-id "$sid" \
      --principal "*" \
      --region "$REGION" "$@" 2>&1); then
    if echo "$out" | grep -q ResourceConflictException; then
      echo "Permission $sid already exists"
    else
      echo "$out" >&2
      return 1
    fi
  fi
}
add_permission FunctionURLAllowPublicAccess \
  --action lambda:InvokeFunctionUrl --function-url-auth-type NONE
add_permission FunctionURLInvokeFunction \
  --action lambda:InvokeFunction

FUNCTION_URL=$(aws lambda get-function-url-config \
  --function-name "$FUNCTION_NAME" --region "$REGION" \
  --query FunctionUrl --output text)
echo "Function URL: $FUNCTION_URL"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "function_url=$FUNCTION_URL" >> "$GITHUB_OUTPUT"
fi
