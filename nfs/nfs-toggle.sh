#!/bin/bash

NFS_SERVER="192.168.31.82"
NFS_PATH="/mnt/shared"
MOUNT_POINT="/mnt/shared"

# 已挂载则跳过（开机自启用，不 toggle）
if mountpoint -q "$MOUNT_POINT" 2>/dev/null; then
    exit 0
fi

# 网络没就绪则跳过
for i in 1 2 3 4 5 6 7 8 9 10; do
    if ping -c1 -W2 "$NFS_SERVER" >/dev/null 2>&1; then
        break
    fi
    sleep 3
done

# 软挂载，目标不在则超时放弃，不阻塞登录
mkdir -p "$MOUNT_POINT"
if mount -t nfs -o soft,timeo=50,retrans=2 "${NFS_SERVER}:${NFS_PATH}" "$MOUNT_POINT" 2>/dev/null; then
    notify-send "NFS" "已挂载: $MOUNT_POINT" -i folder-remote
else
    notify-send "NFS" "挂载失败，目标不可达" -i dialog-warning
    exit 0
fi