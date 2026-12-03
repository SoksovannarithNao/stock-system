#!/bin/sh
# Fails iOS release builds that are missing production configuration.
#
# Flutter writes the base64-encoded --dart-define values into the generated
# xcconfig as DART_DEFINES, which Xcode exposes to script phases as an
# environment variable. Debug and profile builds are left alone.
set -eu

if [ "${CONFIGURATION:-}" != "Release" ]; then
  exit 0
fi

decode_base64() {
  printf '%s' "$1" | /usr/bin/base64 -D 2>/dev/null \
    || printf '%s' "$1" | /usr/bin/base64 --decode 2>/dev/null \
    || printf '%s' "$1" | /usr/bin/base64 -d 2>/dev/null
}

APP_ENV=""
API_BASE_URL=""

if [ -n "${DART_DEFINES:-}" ]; then
  OLD_IFS=$IFS
  IFS=','
  for encoded in $DART_DEFINES; do
    decoded=$(decode_base64 "$encoded" || true)
    case "$decoded" in
      APP_ENV=*) APP_ENV="${decoded#APP_ENV=}" ;;
      API_BASE_URL=*) API_BASE_URL="${decoded#API_BASE_URL=}" ;;
    esac
  done
  IFS=$OLD_IFS
fi

APP_ENV=$(printf '%s' "$APP_ENV" | tr '[:upper:]' '[:lower:]')

case "$APP_ENV" in
  staging|prod) ;;
  *)
    echo "error: iOS release builds require --dart-define=APP_ENV=staging or prod; got '${APP_ENV:-dev (default)}'." >&2
    exit 1
    ;;
esac

if [ -z "$API_BASE_URL" ]; then
  echo "error: $APP_ENV builds require --dart-define=API_BASE_URL=https://..." >&2
  exit 1
fi

case "$API_BASE_URL" in
  https://*|HTTPS://*) ;;
  *)
    echo "error: $APP_ENV API_BASE_URL must use HTTPS." >&2
    exit 1
    ;;
esac
