# TB710FU 免解锁双系统（Android + UniXNU UEFI / macOS）

适用于联想 **TB710FU**（小新 Pad Pro GT，SM8650Q-AB，8 GiB）**旧双槽 A/B 固件**：  
- 开机进入中文 UEFI 菜单，可选 **Android** 或 **macOS**；
- Android 开机后自动把活动槽指回 UEFI 槽，重启即回菜单，形成双向往返；
- **全程 Bootloader 锁定（`ro.boot.flash.locked=1`），未解锁、未清 userdata**。

> 本文档为实测记录与组件整理，包含原作者署名与链接，以及一个修复了 CRLF 换行的槽位驻留模块打包。  
> 刷机有变砖风险，请先备份分区并确认 9008 EDL 可用；操作风险自负。

---

## 原作者与组件来源（必读）

本方案用到的 **UniXNU UEFI 固件** 与 **macOS 包** 均由原作者发布，本仓库**不包含**固件 / macOS 镜像本体，版权归原作者所有。请从下列来源获取：

| 组件 | 原作者 / 项目 | 链接 | 说明 |
|---|---|---|---|
| **UniXNU UEFI 固件**（`unixnu-tb710uefi`，旧双槽 A/B 版） | **limingerf** | https://github.com/limingerf/unixnu-tb710uefi | 中文 UEFI 菜单、显示/触控/按键/电池/UFS/CDC 驱动、双槽切换；本方案使用其 `0b309aa` 重构之前的旧 `main`（带 `Android/ksu-module` 与 `Tb710fuBootSlotLib`） |
| **macOS 包 / 移植**（`UniXNU-tb710fu`，TB710FU 原生 macOS 27.3 适配） | **limingerf** | https://github.com/limingerf/UniXNU-tb710fu | macOS 镜像、引导参数、刷机说明与构建产物以该作者仓库 / 发布渠道为准 |
| UniXNU 上游框架 | **UniXNU** | https://github.com/UniXNU/UniXNU | 非 Apple ARM64 设备经 UEFI 运行 macOS/iOS |
| UEFI 基座 | **Project-Silicium / Mu-Silicium** | https://github.com/Project-Silicium/Mu-Silicium | EDK2 基座 |
| DarwinBoot | **UniXNU** | https://github.com/UniXNU/DarwinBoot | 内核加载与 16 KiB 页支持 |
| SukiSU Ultra（LKM root） | **SukiSU-Nova** | https://github.com/SukiSU-Nova/SukiSU-Nova | Android 侧免解锁 root（LKM 模式） |
| 槽位驻留模块（`unixnu_tb710fu_slotarm`）原版 | **limingerf** | https://github.com/limingerf/unixnu-tb710uefi （旧 `main` 的 `Android/ksu-module/`） | 本仓库发布的 zip 在其基础上**修复了 `.sh` 的 CRLF 换行**并重打包，见 `module/README.md` |

> 如果原作者对本仓库的转载/修改有异议，请提 Issue，我会立刻调整或撤下相关内容。

---

## 免解锁（BL locked）刷入 macOS 的技术要点

原理：**不关校验、不解锁，而是让自定义镜像落进设备原有的 AVB 信任链。**

1. **设备信任根是 AOSP testkey**
   - 原厂 `vbmeta_a / vbmeta_b` 公钥 SHA-1 = `2597c218aae470a130f61162feaae70afd97f011`（`SHA256_RSA4096`，即公开的 AOSP `testkey_rsa4096`）；`vbmeta_system` 链为 `testkey_rsa2048`（`cdbb7717…`）。
   - 原厂 `vbmeta` 的 `Flags = 0`（正常校验，**不是** `Flags = 2` 关校验）。
2. **UEFI 包成 Android boot v4 镜像并重签**
   - 同包 boot shim + UEFI FD，使用 testkey 执行 `avbtool add_hash_footer`（`SHA256_RSA4096`、rollback `1736035200`、Flags 0）；
   - 同槽 `vbmeta` 的 hash 描述符（`vendor_boot` / `init_boot` / `dtbo`）配套重签，`boot` 为 chain 分区（rollback loc 3）。
3. **写入走 9008 EDL（Firehose）直写 UFS**
   - locked 下 `fastboot flash` 被拒；用 Qualcomm 签名 loader 经 EDL 写 LUN4 引导分区与 LUN0 `unixnu` 分区，写完逐段回读 sha256。
4. **macOS 不在 AVB 校验范围**
   - `unixnu` 分区（LUN0）放 SHNGROOT 根镜像与 `scratch-data.img` 虚拟盘，由 UEFI + ESP 引导；AVB 只校验 `boot_* / vendor_boot_* / vbmeta_*`。
5. **红线**
   - **不要设 `vbmeta Flags=2` 关闭校验**（实测红屏 `Your device is corrupt`）；
   - `init_boot` / `boot` 等镜像尾部 AVB footer 与 `vbmeta` 摘要必须**同源同 testkey**；混搭原厂/补丁镜像即红屏。

---

## 免解锁双系统技术要点

在上一节 testkey 链的基础上，双系统**同样不解锁**：

1. **两槽镜像各自配套**
   - UEFI 槽：`boot` + `vendor_boot` + `vbmeta` 三件套（testkey 重签）；
   - Android 槽：原厂五件套（`boot` / `vendor_boot` / `dtbo` / `init_boot` / `vbmeta`）；若打 SukiSU 补丁，则 `init_boot` + `vbmeta` 必须配套重签。
2. **LKM root 不靠解锁**
   - SukiSU v4.2.1 LKM（KMI `android14-6.1`，内核 `6.1.112-android14-11`）只改 `init_boot`（**2048 扇区 × 4096 B = 8 MiB**，不是 1 MiB！）的 ramdisk，再用 testkey 重签 `vbmeta` 的 `init_boot` hash 描述符（**保持 Flags=0**）。
3. **切槽不依赖 locked fastboot**
   - UEFI 菜单「启动安卓」：固件自己改 LUN4 GPT 属性（attr byte6：活动槽 `0x3F` / 对侧 `0x3A`；其余 `_a/_b`：`0x04` / `0x00`）、互换 TypeGUID、重算主备 GPT CRC、清 LUN0 `misc` 前 832 B BCB、写 `bBootLunEn`（`boot_lun` 1=A / 2=B）后复位。
   - Android 回菜单：槽位驻留模块通过 **AIDL boot HAL** 调用 `service call android.hardware.boot.IBootControl/default 9 i32 <0|1>` 设置活动槽（读槽用 `... 1`；`0=A`、`1=B`），无需 `bootctl` 二进制。
   - 坏槽 / `unbootable`：9008 EDL 改 GPT 属性复位（见 skill §3C、§9）。
4. **模块开机回票**
   - 安装 `module/unixnu_tb710fu_slotarm-v1.0-lf.zip`：`customize.sh` 安装时切一次槽；`service.sh` 开机完成 + 20 s 后再切一次；`action.sh` 可手动开关自动驻留。
   - 只有确认对侧槽确实是本项目 UEFI（检查 `_FVH` / 标记串）才切槽；开关文件 `/data/adb/unixnu_dualboot/disabled`；日志 `/data/local/tmp/unixnu_slotarm.log`。
5. **不清 userdata**
   - 不执行 `fastboot flashing unlock` / `erase userdata`；但**必须关闭 Android OTA 自动更新**，否则会覆盖 `init_boot`/`vbmeta`、破坏槽位与 testkey 链。
6. **脚本换行红线（本次踩坑）**
   - 模块的 `service.sh` / `action.sh` 若为 Windows CRLF（`\r\n`），mksh 会报 `syntax error: unexpected 'in'`，KernelSU 虽执行但立即失败 → 表现为「装了模块但重启不进菜单」。本仓库的 zip 已修复为 LF（见 `module/README.md`）。

---

## 仓库内容

```
README.md                                  本文件：免解方案 + 来源署名
docs/DUAL-SLOT-ROUNDTRIP.md                实测技术文档（布局、切槽规则、故障修复、验收）
skills/tb710fu-dualboot/SKILL.md           双系统槽位操作 / 排障 Agent Skill
skills/tb710fu-dualboot/scripts/*.py       EDL 探测 / 槽位修复 / CDC 串口脚本
module/unixnu_tb710fu_slotarm-v1.0-lf.zip  可直接安装的槽位驻留模块（LF 修复重打包）
module/src/                                模块源文件（module.prop / service.sh / action.sh / customize.sh）
module/README.md                           模块说明、校验值、原版差异
```

---

## 实测环境与已验证范围

- 设备：TB710FU（8 GiB，SM8650Q-AB），Android 16 / ZUXOS_1.5.04.392（slot `_b`）
- 布局：A 槽（slot 0）= 旧双槽 UniXNU UEFI；B 槽（slot 1）= 原厂 Android 五件套；LUN0 `userdata` 128 GiB + `unixnu` 86.71 GiB（macOS 根 16.42 GiB + Data 虚拟盘上限 64 GiB）+ `super` 19 GiB
- 已验证：UEFI 菜单选 Android 进入 Android 桌面；Android 安装模块后重启回 UEFI 菜单并选 macOS 启动；`ro.boot.flash.locked=1` 全程保持
- **未完成项**：本次 macOS 图形登录界面（空密码 / 改密码）未能进入桌面，属于 macOS 账户/Data 侧问题，与刷机 / 双系统切换链路无关；复现或修复进展请以原作者 `limingerf/UniXNU-tb710fu` 为准

---

## 风险提示

- 仅在 **TB710FU 8 GiB + 旧双槽固件** 上实测；其他内存版本或单槽 ESP 新版固件流程不同，勿直接套用。
- LUN4 所有读写长度按 **4096 B 扇区** 计算；`init_boot` 为 8 MiB。
- 不要混用原厂与补丁的 `boot`/`vendor_boot`/`dtbo`/`init_boot`/`vbmeta`。
- 不要动 macOS `unixnu` 分区和 Android `userdata`（除非有意清空）。
- 更多排错见 `skills/tb710fu-dualboot/SKILL.md`。

## 致谢

感谢 **limingerf** 的 [unixnu-tb710uefi](https://github.com/limingerf/unixnu-tb710uefi) 与 [UniXNU-tb710fu](https://github.com/limingerf/UniXNU-tb710fu)，以及 **UniXNU**、**Project-Silicium**、**SukiSU-Nova** 等上游项目的开源工作。
