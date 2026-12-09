#!/usr/bin/env bash
# Taskbar 를 빌드하고 Developer ID 인증서로 서명합니다.
# 서명 신원이 빌드마다 같아서 손쉬운 사용·화면 기록 권한이 다시 빌드한 뒤에도 유지됩니다.
# 실행: le run apple-signing -- scripts/build-signed.sh [Debug|Release]
set -euo pipefail

CONFIG="${1:-Debug}"
if [[ "$CONFIG" != "Debug" && "$CONFIG" != "Release" ]]; then
  echo "오류: 구성은 Debug 또는 Release 여야 합니다." >&2
  exit 1
fi

for var in APPLE_CERTIFICATE APPLE_CERTIFICATE_PASSWORD APPLE_SIGNING_IDENTITY; do
  if [[ -z "${!var:-}" ]]; then
    echo "오류: 환경 변수 $var 가 설정되어 있지 않습니다. le run apple-signing -- scripts/build-signed.sh 로 실행해 주세요." >&2
    exit 1
  fi
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP="$ROOT/build/Build/Products/$CONFIG/Taskbar.app"

WORK_DIR="$(mktemp -d)"
KEYCHAIN="$WORK_DIR/signing.keychain-db"
CERT_FILE="$WORK_DIR/certificate.p12"
ORIGINAL_KEYCHAINS=()
KEYCHAIN_CREATED=0

cleanup() {
  if ((KEYCHAIN_CREATED)); then
    if ((${#ORIGINAL_KEYCHAINS[@]} > 0)); then
      security list-keychains -d user -s ${ORIGINAL_KEYCHAINS[@]+"${ORIGINAL_KEYCHAINS[@]}"} >/dev/null 2>&1 || true
    fi
    security delete-keychain "$KEYCHAIN" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

# 1. 빌드합니다. 서명은 3단계에서 하므로 여기서는 끕니다.
xcodegen generate
xcodebuild -project Taskbar.xcodeproj -scheme Taskbar -configuration "$CONFIG" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO ENABLE_DEBUG_DYLIB=NO ENABLE_PREVIEWS=NO build

if [[ ! -d "$APP" ]]; then
  echo "오류: 빌드 결과를 찾을 수 없습니다: $APP" >&2
  exit 1
fi

# 2. 임시 키체인을 만들고 인증서를 가져옵니다.
while IFS= read -r line; do
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%\"}"
  line="${line#\"}"
  [[ -n "$line" ]] && ORIGINAL_KEYCHAINS+=("$line")
done < <(security list-keychains -d user)

KEYCHAIN_PASSWORD="$(uuidgen)$(uuidgen)"

if ! printf '%s' "$APPLE_CERTIFICATE" | base64 -D > "$CERT_FILE" 2>/dev/null \
   || [[ ! -s "$CERT_FILE" ]]; then
  echo "오류: APPLE_CERTIFICATE 를 base64 로 디코딩하지 못했습니다. base64 로 인코딩한 .p12 인지 확인해 주세요." >&2
  exit 1
fi

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
KEYCHAIN_CREATED=1
security set-keychain-settings -lut 3600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security list-keychains -d user -s "$KEYCHAIN" ${ORIGINAL_KEYCHAINS[@]+"${ORIGINAL_KEYCHAINS[@]}"}

if ! security import "$CERT_FILE" -k "$KEYCHAIN" -P "$APPLE_CERTIFICATE_PASSWORD" \
     -T /usr/bin/codesign -T /usr/bin/security >/dev/null 2>&1; then
  echo "오류: 인증서를 가져오지 못했습니다. APPLE_CERTIFICATE 가 base64 .p12 인지, APPLE_CERTIFICATE_PASSWORD 가 맞는지 확인해 주세요." >&2
  exit 1
fi
security set-key-partition-list -S apple-tool:,apple:,codesign: \
  -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null

# 로그인 키체인에 같은 이름의 인증서가 여럿 있어도 임시 키체인의 인증서만 쓰도록 SHA-1 로 지정합니다.
IDENTITY_HASH="$(security find-identity -v -p codesigning "$KEYCHAIN" \
  | grep -F "$APPLE_SIGNING_IDENTITY" | head -n 1 | awk '{print $2}')"
if [[ -z "$IDENTITY_HASH" ]]; then
  echo "오류: 임시 키체인에서 서명 인증서 \"$APPLE_SIGNING_IDENTITY\" 를 찾지 못했습니다." >&2
  exit 1
fi

# 3. 앱을 서명합니다.
codesign --force --options runtime --timestamp=none \
  --entitlements App/Taskbar.entitlements \
  --keychain "$KEYCHAIN" --sign "$IDENTITY_HASH" "$APP"

# 4. 검증합니다.
codesign --verify --strict --verbose=2 "$APP"
codesign -dr - "$APP"
codesign -dvv "$APP" 2>&1 | grep '^Authority=' || true

echo "완료: $APP"
