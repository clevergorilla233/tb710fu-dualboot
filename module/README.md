# unixnu_tb710fu_slotarm（LF 修复重打包版）

Android（B 槽）开机后把活动槽指回 UEFI 槽（A 槽），使任意重启都进入 UEFI 菜单；
再在 UEFI 菜单里点「启动安卓」，就形成 Android ↔ macOS 的双向往返。

- **文件**：`unixnu_tb710fu_slotarm-v1.0-lf.zip`
- **SHA-256**：`de71ce53e5ee08c4bf34c125d82c417831b0e461d71a901967e8cb4198322648`
- **大小**：4648 字节
- **适用**：TB710FU + 旧双槽 A/B 版 UniXNU UEFI（bootloader 锁定或未锁定均可，模块本身不改 AVB）
- **安装**：把 zip 放进平板，用 KernelSU / SukiSU 管理器的「从本地安装」选择它，然后安装并重启；也可在模块管理页安装完成后点模块的「操作」按钮手动切槽。

## 相较原版的改动

原版位于原作者仓库 `limingerf/unixnu-tb710uefi` 旧 `main` 的 `Android/ksu-module/`（见 README 的署名与链接）。本 zip 只在原版基础上做了以下修复与标注，逻辑未改：

1. **换行符 CRLF → LF**（关键修复）
   - 原版 `service.sh`、`action.sh` 在 Windows 上被打包成 `\r\n` 换行，Android 的 `mksh` 解析 `case ... in` 时报
     `syntax error: unexpected 'in'`，KernelSU 虽然执行了脚本但立即失败。
   - 表现：模块装上了、重启却直接又进 Android，不进 UEFI 菜单；日志 `/data/local/tmp/unixnu_slotarm.log` 没有切换记录。
   - 修复后 `service.sh` 能正常在 `sys.boot_completed=1` 后 20 秒调用 boot HAL 把活动槽切回 A。
2. **`module.prop` 标注**：`version=v1.0-lf`、`versionCode=2`，并在 `author` / `description` 里注明原版作者与本次 LF 修复重打包。
3. zip 内文件权限：`*.sh` 为 `0755`，`module.prop` 为 `0644`。

## 模块行为

- **`customize.sh`**（安装时）：确认对侧槽确实是 UniXNU UEFI（检查 `_FVH` / 标记串）后，调用 boot HAL 把活动槽切到 A 槽。
- **`service.sh`**（开机）：等 `sys.boot_completed=1` 后再等 20 秒，若开关文件 `/data/adb/unixnu_dualboot/disabled` 不存在且 A 槽确为 UniXNU UEFI，则把活动槽设为 A（`0`）。日志写到 `/data/local/tmp/unixnu_slotarm.log`。
- **`action.sh`**（模块操作按钮）：手动执行一次切槽 / 切换自动驻留开关。
- 切槽走 AIDL boot HAL，不依赖 `bootctl` 二进制：
  - 设槽：`service call android.hardware.boot.IBootControl/default 9 i32 <0|1>`（0=A，1=B）
  - 读槽：`service call android.hardware.boot.IBootControl/default 1`

## 注意

- 必须先装好双系统（A 槽为 UniXNU UEFI、B 槽为 Android），且 A 槽确为 UEFI 才会切槽；否则脚本会跳过。
- 关闭 Android OTA 自动更新，避免更新覆盖 `init_boot` / `vbmeta` 或改回槽位。
- 源文件见 `src/`（`module.prop`、`customize.sh`、`service.sh`、`action.sh`），可直接对照或自行重新打包；在 Windows 上重打包时务必保证 `.sh` 为 LF 换行。
- 更完整的原理、排错与恢复步骤见仓库根目录 README 与 `docs/DUAL-SLOT-ROUNDTRIP.md`。

## 署名

- 原版模块作者：**limingerf**（https://github.com/limingerf/unixnu-tb710uefi）
- LF 修复与重打包：clevergorilla233
