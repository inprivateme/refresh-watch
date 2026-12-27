#!/system/bin/sh
# 卸载：停守护、清状态（APK 由系统正常卸载；如需可 pm uninstall）
kill "$(cat /data/adb/refresh_watch/pid 2>/dev/null)" >/dev/null 2>&1
rm -rf /data/adb/refresh_watch
