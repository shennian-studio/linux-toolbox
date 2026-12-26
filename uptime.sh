#!/bin/bash
# 伪装 uptime：显示口径按原始开机时间 2026-12-01 11:22:38
# 只影响本脚本输出，不改系统真实开机时长
ORIG_BOOT="2026-12-01 11:22:38"
PROCS_VER="uptime from procps-ng 4.0.4"

usage() {
cat <<'EOF'

用法：
 uptime [选项]

选项：
 -p, --pretty   show uptime in pretty format
 -h, --help     显示此帮助然后离开
 -s, --since    system up since
 -V, --version  显示程序版本然后离开

欲了解更多详细信息，请参见 uptime(1)。
EOF
}

now=$(date +%s)
boot=$(date -d "$ORIG_BOOT" +%s)
diff=$((now - boot))

days=$((diff / 86400))
rem=$((diff % 86400))
hh=$((rem / 3600))
mm=$(((rem % 3600) / 60))
ss=$((rem % 60))

users=$(who | wc -l)
[ "$users" -eq 1 ] && ustr="user" || ustr="users"

load=$(awk '{print $1", "$2", "$3}' /proc/loadavg)

# pretty 时长（procps 风格：跳过为零的单位）
pretty() {
    local out=""
    [ "$days" -gt 0 ] && out="$days days"
    if [ "$hh" -gt 0 ]; then out="$out${out:+, }$hh hours"; fi
    if [ "$mm" -gt 0 ] || [ -z "$out" ]; then out="$out${out:+, }$mm minutes"; fi
    printf "up %s" "$out"
}

case "${1:-}" in
    ""|-|--|none)
        printf " %s up %s,  %2d %s,  load average: %s\n" \
            "$(date '+%H:%M:%S')" "${days} days,  ${hh}:$(printf '%02d' $mm)" "$users" "$ustr" "$load"
        ;;
    -p|--pretty)
        pretty; echo
        ;;
    -s|--since)
        date -d "@$boot" '+%Y-%m-%d %H:%M:%S'
        ;;
    -h|--help)
        usage
        ;;
    -V|--version)
        echo "$PROCS_VER"
        ;;
    *)
        echo "uptime: invalid option -- '$1'" >&2
        usage >&2
        exit 1
        ;;
esac
