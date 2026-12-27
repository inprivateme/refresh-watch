package com.refreshwatch;

import android.app.Activity;
import android.os.Bundle;

/**
 * 空 Activity，唯一作用：安装后被 am start 启动一次，
 * 把 app 从 stopped 状态唤醒（Android 15 上纯 receiver app 会一直 stopped，
 * 导致 BroadcastReceiver 收到广播但 notify 被系统丢弃）。
 * 无界面，启动后立即 finish。
 */
public class KickActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        finish();
    }
}
