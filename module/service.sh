#!/system/bin/sh
# 刷新率提醒模块 service.sh —— IV/V 通用
MODDIR=/data/adb/modules/refresh_watch
APK="$MODDIR/refreshwatch.apk"
PKG=com.refreshwatch

# 等系统启动完成
for i in 1 2 3 4 5 6 7 8 9 10; do
  getprop sys.boot_completed | grep -q 1 && break
  sleep 3
done
sleep 5

# 1) 安装 APK：每次开机都用模块内的覆盖安装（保证版本一致 + 解除 stopped）
pm install -r "$APK" >/dev/null 2>&1 && echo "$(date '+%F %T') APK 已安装/更新" >> /data/adb/refresh_watch/watch.log

# 2) 授权通知权限（Android 13+）
pm grant $PKG android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
pm enable $PKG >/dev/null 2>&1

# 2.5) 启动一次 KickActivity，解除 Android 15 上纯 receiver app 的 stopped 状态
#      （stopped 状态下 receiver 虽能收到广播，但 notify 会被系统丢弃 → 不弹通知）
am start -n $PKG/.KickActivity >/dev/null 2>&1
sleep 1

# 3) 拉起守护（先按 pid 文件清掉旧实例，避免多实例乱写状态）
mkdir -p /data/adb/refresh_watch
OLDPID=$(cat /data/adb/refresh_watch/pid 2>/dev/null)
[ -n "$OLDPID" ] && kill "$OLDPID" >/dev/null 2>&1
sleep 1
nohup setsid sh "$MODDIR/watch.sh" >/dev/null 2>&1 &
