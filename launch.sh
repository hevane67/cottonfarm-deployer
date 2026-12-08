
#!/usr/bin/env bash
set -Eeuo pipefail

COMPARTMENT_ID="$OCI_CLI_TENANCY"
SUBNET_ID="${OCI_SUBNET_ID:?Missing OCI_SUBNET_ID secret}"
IMAGE_ID="${OCI_IMAGE_ID:?Missing OCI_IMAGE_ID secret}"

ADS=(
  "FhOm:EU-FRANKFURT-1-AD-1"
  "FhOm:EU-FRANKFURT-1-AD-2"
  "FhOm:EU-FRANKFURT-1-AD-3"
)

SSH_FILE="$RUNNER_TEMP/cottonfarm.pub"
printf '%s\n' "$SSH_PUBLIC_KEY" > "$SSH_FILE"

check_instance() {
  local result

  result=$(oci compute instance list \
    --compartment-id "$COMPARTMENT_ID" \
    --all \
    --output json) || {
      echo "Could not check existing instances."
      return 2
    }

  if echo "$result" | jq -e \
    '.data[]? | select(."display-name" == "cottonfarm" and ."lifecycle-state" != "TERMINATED")' \
    >/dev/null; then
    return 0
  fi

  return 1
}

echo "Starting continuous cottonfarm deployment loop."

while true; do
  if check_instance; then
    echo "cottonfarm already exists. Stopping."
    exit 0
  else
    status=$?
    if [ "$status" -eq 2 ]; then
      exit 1
    fi
  fi

  for AD in "${ADS[@]}"; do
    echo
    echo "========================================"
    echo "Trying availability domain: $AD"
    echo "========================================"

    if check_instance; then
      echo "Instance already exists. Stopping."
      exit 0
    else
      status=$?
      if [ "$status" -eq 2 ]; then
        exit 1
      fi
    fi

    set +e
    OUTPUT=$(oci compute instance launch \
      --availability-domain "$AD" \
      --compartment-id "$COMPARTMENT_ID" \
      --display-name "cottonfarm" \
      --shape "VM.Standard.A1.Flex" \
      --shape-config '{"ocpus":2,"memoryInGBs":12}' \
      --image-id "$IMAGE_ID" \
      --subnet-id "$SUBNET_ID" \
      --ssh-authorized-keys-file "$SSH_FILE" \
      --assign-public-ip true \
      --vnic-display-name "vnic-cottonfarm" \
      --hostname-label "cottonfarm" \
      --assign-private-dns-record true \
      --boot-volume-size-in-gbs 200 \
      --query 'data.id' \
      --raw-output 2>&1)
    STATUS=$?
    set -e

    if [ "$STATUS" -eq 0 ]; then
      echo "========================================"
      echo "cottonfarm HAS BEEN CREATED."
      echo "Instance OCID: $OUTPUT"
      echo "Stopping the loop."
      exit 0
    fi

    echo "$OUTPUT"

    if echo "$OUTPUT" | grep -qiE \
      'out of host capacity|out of capacity|OutOfHostCapacity'; then
      echo "No capacity in $AD. Trying next domain."
      continue
    fi

    if echo "$OUTPUT" | grep -qiE \
      'TooManyRequests|too many requests|429'; then
      echo "Rate limited."
      echo "Waiting 3 mins before retrying."
      sleep 180
      break
    fi

    echo "Unexpected OCI error. Stopping for investigation."
    exit "$STATUS"
  done

  echo
  echo "All availability domains exhausted."
  echo "Waiting 180 seconds before another complete cycle."
  sleep 180
done
