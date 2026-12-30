# KernelSU/Magisk 安装钩子：zip 不保留权限位，这里补上
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh"  0 0 0755
mkdir -p /data/adb/unixnu_dualboot 2>/dev/null

LOG=/data/local/tmp/unixnu_slotarm.log
{
  echo "$(date '+%m-%d %H:%M:%S') customize: install begin slot=$(getprop ro.boot.slot_suffix)"
  echo "customize: getCurrentSlot(tx1) => $(service call android.hardware.boot.IBootControl/default 1 2>&1)"
  echo "customize: setActive(0)(tx9) => $(service call android.hardware.boot.IBootControl/default 9 i32 0 2>&1)"
  echo "customize: getCurrentSlot after => $(service call android.hardware.boot.IBootControl/default 1 2>&1)"
} >> "$LOG" 2>&1
chmod 644 "$LOG" 2>/dev/null
