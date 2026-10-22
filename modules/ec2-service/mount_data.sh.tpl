#!/bin/bash
# Mounts the persistent data volume at ${mount_point} before the containers use it.
# Runs once per instance (cloud-init user data). Rendered by Terraform: $${...} is bash.
set -euxo pipefail
exec > >(tee -a /var/log/mount-data.log) 2>&1

VOL_ID="${volume_id}"
MOUNT="${mount_point}"
# Nitro instances expose EBS as NVMe; the by-id name carries the volume ID without the dash
DEV="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_$${VOL_ID/-/}"

# Terraform attaches the volume after the instance starts
for _ in $(seq 1 60); do [ -e "$DEV" ] && break; sleep 5; done
[ -e "$DEV" ] || { echo "data volume $VOL_ID was never attached"; exit 1; }

# Containers use restart: always and are already running from the AMI's data; stop them first
systemctl stop docker.socket docker

if ! blkid "$DEV"; then
  # First use: format, then seed it with the data baked into the AMI
  mkfs.ext4 -L data "$DEV"
  if [ -d "$MOUNT" ] && [ -n "$(ls -A "$MOUNT")" ]; then
    mkdir -p /mnt/seed
    mount "$DEV" /mnt/seed
    rsync -aHAX "$MOUNT"/ /mnt/seed/
    umount /mnt/seed
  fi
fi

mkdir -p "$MOUNT"
mount "$DEV" "$MOUNT"

systemctl start docker
