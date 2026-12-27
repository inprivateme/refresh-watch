#!/system/bin/sh
# ============================================================
#  刷新率掉落检测 + 提醒守护（1 IV / 1 V 通用）v2.2
#  - 每 2 秒读实际渲染帧率 dumpsys display renderFrameRate
#  - 低电量（省电模式开 或 电量<=阈值）时：不弹通知、不自动改回
#  - 非低电量掉帧（<100Hz 且 peak 也被降到 60）→ 弹 ALERT 通知：
#      5 秒内点按钮：restore=改回120 / keep60=维持到手动改回 / ignore=忽略本次
#      5 秒无操作：自动执行 restore（改回120）
#  状态: armed / notified / ignored / keep60 / lowbat
# ============================================================
STATE=/data/adb/refresh_watch
MARK=/data/data/com.refreshwatch/files/action.flag
THRESH=100          # 低于此值算掉帧（Hz）
INTERVAL=2          # 检测间隔（秒）
COUNTDOWN=5         # 无操作自动改回的倒计时（秒）
LOW_BAT_PCT=20      # 电量<=此值视为低电量
LOG="$STATE/watch.log"
STATEFILE="$STATE/status"
TSTAMP="$STATE/notified_at"

mkdir -p "$STATE"
log() { echo "$(date '+%F %T') $*" >> "$LOG"; }

# 单实例：pid 文件里那个若确实是本脚本且不是自己 → 退出
[ -f "$STATE/pid" ] && OP=$(cat "$STATE/pid" 2>/dev/null)
if [ -n "$OP" ] && [ "$OP" != "$$" ] && [ -r "/proc/$OP/cmdline" ]; then
  CMDLINE=$(tr -d '\0' < "/proc/$OP/cmdline" 2>/dev/null)
  if [ -n "$CMDLINE" ] && echo "$CMDLINE" | grep -q "refresh_watch/watch.sh"; then
    exit 0
  fi
fi
echo $$ > "$STATE/pid"
rm -f "$MARK"
echo armed > "$STATEFILE"

# ---- 辅助函数 ----
get_rr() {  # 实际渲染帧率
  dumpsys display 2>/dev/null | grep -m1 -oE 'renderFrameRate [0-9.]+' | awk '{print $2}'
}
is_low_bat() {  # 省电模式开 或 电量<=阈值 → 返回0
  lp=$(settings get global low_power 2>/dev/null)
  [ "$lp" = "1" ] && return 0
  lvl=$(dumpsys battery 2>/dev/null | grep -iE 'level' | head -1 | grep -oE '[0-9]+')
  if [ -n "$lvl" ] && [ "$lvl" -le "$LOW_BAT_PCT" ] 2>/dev/null; then
    return 0
  fi
  return 1
}
set_peak120() {
  # 改回 120。peak=120 + min=60 = Sony"使用高刷新率"开关打开时的原生值。
  settings put system peak_refresh_rate 120.0
  settings put system min_refresh_rate 60.0
  am broadcast -a android.intent.action.DISPLAY_CHANGED >/dev/null 2>&1
}
clear_notif() {
  am broadcast -a com.refreshwatch.CANCEL -n com.refreshwatch/.AlertReceiver >/dev/null 2>&1
}
send_alert() {
  rr="$1"
  # 每次发通知前无条件拉一次 KickActivity（空界面、瞬间完成）
  am start -n com.refreshwatch/.KickActivity >/dev/null 2>&1
  sleep 1
  am broadcast -a com.refreshwatch.ALERT --es reason "实测 ${rr}Hz" \
    -n com.refreshwatch/.AlertReceiver >/dev/null 2>&1
}

log "watch v2.2 启动 pid=$$ thresh=$THRESH interval=$INTERVAL countdown=${COUNTDOWN}s lowbat<=${LOW_BAT_PCT}%"

while :; do
  # 1) 处理 APK 按钮标记（只接受 8 秒内的，避免残留通知重放误触发）
  if [ -f "$MARK" ]; then
    raw=$(cat "$MARK" 2>/dev/null)
    rm -f "$MARK"
    op=$(echo "$raw" | cut -d'|' -f1)
    mts=$(echo "$raw" | cut -d'|' -f2)
    nowm=$(date +%s)
    if [ -z "$op" ]; then
      log "空标记 op，忽略（raw=$raw）"
    elif [ -n "$mts" ] && [ "$mts" -lt $((nowm - 8)) ] 2>/dev/null; then
      log "丢弃过期标记 op=$op（ts=$mts, now=$nowm）"
      op=""
    fi
    case "$op" in
      restore)
        set_peak120
        echo armed > "$STATEFILE"
        rm -f "$TSTAMP"
        log "点【立即改回120】→ peak/min=120，状态 armed"
        ;;
      keep60)
        echo keep60 > "$STATEFILE"
        rm -f "$TSTAMP"
        log "点【维持60Hz】→ 状态 keep60（等手动改回120）"
        ;;
      ignore)
        echo ignored > "$STATEFILE"
        rm -f "$TSTAMP"
        log "点【忽略本次】→ 状态 ignored"
        ;;
      *) [ -n "$op" ] && log "未知标记 op='$op'" ;;
    esac
  fi

  cur=$(cat "$STATEFILE" 2>/dev/null)

  # 2) 低电量：抑制一切提醒与自动改回
  if is_low_bat; then
    if [ "$cur" != "lowbat" ]; then
      clear_notif
      rm -f "$TSTAMP"
      echo lowbat > "$STATEFILE"
      log "低电量（省电开或<=${LOW_BAT_PCT}%）→ 抑制提醒，状态 lowbat"
    fi
    sleep "$INTERVAL"
    continue
  fi

  # 3) 从低电量恢复 → 重新武装
  if [ "$cur" = "lowbat" ]; then
    echo armed > "$STATEFILE"
    log "退出低电量 → 状态 armed"
    cur=armed
  fi

  rr=$(get_rr)
  rr_int=${rr%%.*}
  [ -z "$rr_int" ] && { sleep "$INTERVAL"; continue; }

  case "$cur" in
    notified)
      # 倒计时：满 COUNTDOWN 秒无点击 → 自动改回
      now=$(date +%s)
      t0=$(cat "$TSTAMP" 2>/dev/null)
      if [ -n "$t0" ] && [ $((now - t0)) -ge "$COUNTDOWN" ]; then
        set_peak120
        echo armed > "$STATEFILE"
        rm -f "$TSTAMP"
        clear_notif
        log "倒计时 ${COUNTDOWN}s 无操作 → 自动改回120，状态 armed"
      fi
      ;;
    ignored)
      if [ "$rr_int" -ge "$THRESH" ]; then
        echo armed > "$STATEFILE"
        log "帧率恢复 ${rr}Hz → 状态 armed"
      fi
      ;;
    keep60)
      pk=$(settings get system peak_refresh_rate 2>/dev/null)
      pv=${pk%%.*}
      if [ -n "$pv" ] && [ "$pv" -ge "$THRESH" ] 2>/dev/null && [ "$rr_int" -ge "$THRESH" ]; then
        echo armed > "$STATEFILE"
        log "检测到手动改回120（peak=$pk, ${rr}Hz）→ 状态 armed"
      fi
      ;;
    *)  # armed
      if [ "$rr_int" -lt "$THRESH" ]; then
        pk=$(settings get system peak_refresh_rate 2>/dev/null)
        pv=${pk%%.*}
        if [ -n "$pv" ] && [ "$pv" -ge "$THRESH" ] 2>/dev/null; then
          fg=$(dumpsys activity activities 2>/dev/null | grep -m1 -oE 'topResumedActivity=ActivityRecord\{[^}]* u0 [^ ]+' | sed 's/.* u0 //')
          [ -z "$fg" ] && fg=$(dumpsys window 2>/dev/null | grep -m1 -oE 'mCurrentFocus=Window\{[^}]* [^/]+/' | sed 's#.* ##; s#/$##')
          log "实测 ${rr}Hz 但 peak=${pk}（系统正常，App主动限帧：$fg）→ 不打扰"
        else
          send_alert "$rr"
          echo notified > "$STATEFILE"
          date +%s > "$TSTAMP"
          log "掉帧 ${rr}Hz peak=${pk} → 弹通知（${COUNTDOWN}s 后自动改回），状态 notified"
        fi
      fi
      ;;
  esac

  sleep "$INTERVAL"
done
