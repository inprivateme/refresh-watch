package com.refreshwatch;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;

import java.io.File;
import java.io.FileWriter;

/**
 * 刷新率提醒 APK —— 无界面，只做通知 UI。
 * 收到 com.refreshwatch.ALERT  →  弹带按钮通知
 * 点"改回120"/"忽略本次" → 写标记文件，由 root 模块脚本轮询执行
 */
public class AlertReceiver extends BroadcastReceiver {
    public static final String CHANNEL = "refresh_watch_alert";
    public static final String ACTION_ALERT = "com.refreshwatch.ALERT";
    public static final String ACTION_CLICK = "com.refreshwatch.CLICK";
    public static final String ACTION_CANCEL = "com.refreshwatch.CANCEL";
    public static final String EXTRA_OP = "op";
    // 写到自身内部私有目录，root 模块可直接读；不受 scoped storage 影响
    public static final String MARK_DIR = "/data/data/com.refreshwatch/files";
    public static final String MARK_FILE = "action.flag";

    @Override
    public void onReceive(Context c, Intent i) {
        String a = i.getAction();
        if (ACTION_ALERT.equals(a)) {
            showAlert(c, i.getStringExtra("reason"));
        } else if (ACTION_CANCEL.equals(a)) {
            NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm != null) nm.cancel(1001);
        } else if (ACTION_CLICK.equals(a)) {
            String op = i.getStringExtra(EXTRA_OP);
            writeMark(c, op == null ? "ignore" : op);
            // 点按钮后立刻清掉通知
            NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm != null) nm.cancel(1001);
        }
    }

    private void showAlert(Context c, String reason) {
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel ch = new NotificationChannel(
                    CHANNEL, "刷新率提醒", NotificationManager.IMPORTANCE_HIGH);
            ch.setDescription("检测到实际刷新率掉到 60Hz 时提醒");
            nm.createNotificationChannel(ch);
        }

        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) flags |= PendingIntent.FLAG_IMMUTABLE;

        Intent fix  = new Intent(ACTION_CLICK).setPackage(c.getPackageName()).putExtra(EXTRA_OP, "restore");
        Intent keep = new Intent(ACTION_CLICK).setPackage(c.getPackageName()).putExtra(EXTRA_OP, "keep60");
        Intent ign  = new Intent(ACTION_CLICK).setPackage(c.getPackageName()).putExtra(EXTRA_OP, "ignore");
        PendingIntent pFix  = PendingIntent.getBroadcast(c, 1, fix, flags);
        PendingIntent pKeep = PendingIntent.getBroadcast(c, 2, keep, flags);
        PendingIntent pIgn  = PendingIntent.getBroadcast(c, 3, ign, flags);

        Notification.Builder b = (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                ? new Notification.Builder(c, CHANNEL) : new Notification.Builder(c);
        String body = "实际刷新率掉到 60Hz"
                + (reason == null || reason.isEmpty() ? "" : "（" + reason + "）")
                + "。5 秒后自动改回 120Hz，或选择：";
        b.setSmallIcon(android.R.drawable.ic_dialog_alert)
         .setContentTitle("刷新率掉落提醒")
         .setContentText(body)
         .setStyle(new Notification.BigTextStyle().bigText(body))
         .setAutoCancel(false)
         .setOngoing(true)
         .addAction(android.R.drawable.ic_menu_upload, "立即改回120", pFix)
         .addAction(android.R.drawable.ic_menu_save, "维持60Hz", pKeep)
         .addAction(android.R.drawable.ic_menu_close_clear_cancel, "忽略本次", pIgn);

        nm.notify(1001, b.build());
    }

    private void writeMark(Context c, String op) {
        try {
            File dir = new File(MARK_DIR);
            if (!dir.exists()) dir.mkdirs();
            // 写入 op + 秒级时间戳（毫秒会让 toybox sh 的 32 位算术溢出）
            FileWriter w = new FileWriter(new File(dir, MARK_FILE), false);
            w.write(op + "|" + (System.currentTimeMillis() / 1000));
            w.close();
        } catch (Throwable ignored) {}
    }
}
