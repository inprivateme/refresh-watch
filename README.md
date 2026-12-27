# RefreshWatch（刷新率掉落提醒）

Xperia 1 IV / 1 V 通用的 Magisk 模块 + 无界面通知 APK：当**实际渲染帧率**掉到 60Hz 时弹出通知，可选择改回 120Hz、维持 60Hz 或忽略本次；5 秒无操作自动改回 120Hz。

## 解决什么问题

Sony 系统偶尔会出现「设置里选了 120Hz，实际却掉回 60Hz」（通常被篡改的是 `settings system` 的 `peak_refresh_rate`）。本模块每 2 秒读取 `dumpsys display` 的 `renderFrameRate`，实测掉帧时提醒并处理。

- **区分真掉帧与 App 限帧**：只有 `peak_refresh_rate` 也被降到 60 才提醒；App 主动限帧（微信支付、人脸验证等）不误报，并在日志记录触发的 App 名。
- **低电量不打扰**：省电模式开或电量 ≤20% 时视为系统正常降频，不提醒、不自动改回，恢复后重新武装。
- **UI 开关同步**：改回 120 时写入 `peak_refresh_rate=120.0` + `min_refresh_rate=60.0`（即 Sony「使用高刷新率」开关打开时的原生值）。
- 状态机：`armed / notified / ignored / keep60 / lowbat`，掉帧期间只提醒一次。

## 通知选项

- 5 秒内无操作 → 自动改回 120Hz
- **立即改回120** → 立即改回
- **维持60Hz** → 一直保持，直到用户在设置里手动改回 120
- **忽略本次** → 本次不处理，帧率恢复 120 后重新武装

## 工作原理

1. `module/watch.sh`（root 守护）：每 2 秒读 `renderFrameRate`，判定 <100Hz 且 `peak_refresh_rate<100` 才告警；通过 `am broadcast` 让 APK 发通知；轮询 `/data/data/com.refreshwatch/files/action.flag` 执行按钮动作。
2. `apk/`（`com.refreshwatch`）：无界面，只负责用自己 uid 发带按钮的通知（Android 14 起 shell uid 无法给通知挂 PendingIntent）；`KickActivity` 用于解除 Android 15 纯 receiver 应用的 stopped 状态。
3. `module/service.sh`：开机安装/更新 APK、授通知权限、拉起守护。

## 安装

Magisk → 模块 → 从本地安装 `refresh_watch_v2.2.zip` → 重启。卸载时 `uninstall.sh` 会停守护并清 `/data/adb/refresh_watch`；APK 可 `pm uninstall com.refreshwatch`。

## 目录结构

```
apk/AndroidManifest.xml
apk/src/com/refreshwatch/AlertReceiver.java
apk/src/com/refreshwatch/KickActivity.java
module/module.prop
module/service.sh
module/watch.sh
module/uninstall.sh
.github/workflows/release.yml   # push 自动编译 + 发布 Release
ci_signing_key.b64              # CI 签名 key（base64），与历史安装包同一把 key
```

## 版本

- v2.2 / versionCode 13（当前）：App 限帧不误报（看 peak）、日志记录触发 App 名、5 秒无操作自动改回 120、低电量不打扰、Android 14/15 适配
- 更早版本：见 commit 记录
