<p align="center">
  <img src="docs/images/banner.png" alt="Droidspaces：在 Motorola RAZR Fold 上运行带 systemd 的 Linux 容器" width="100%">
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.ru.md">Русский</a> · <b>中文</b>
</p>

# 适用于 Motorola razr fold (blanc_g) 的 Droidspaces 内核

为 **Motorola razr fold 2026**（`blanc_g`，骁龙 SM8845 "canoe"，Android 16）构建支持
[Droidspaces](https://github.com/ravindu644/Droidspaces-OSS) 的 GKI 6.12 内核，构建过程可复现，源码来自 Motorola
官方发布的源码标签。下面是完整的分步说明：如何构建、验证、获取 root 并安装。

> **只适用于一个手机版本：`W3WBS36.36-123-2-1`**（原厂内核
> `6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k`）。在其他版本上，原厂模块将无法匹配。
> **版本不对就会 bootloop（无限重启）。** 在 C 部分的检查全部通过之前不要刷机，并且始终保留当前 `boot` 分区的备份
> （A 部分）。

上方图片展示的是目标效果。目前实际可用的内容见下表。

**只想直接使用？** 不需要构建任何东西：见[快速安装](#quick-install)。

## 当前状态

| | |
|---|---|
| ✅ | 从 Motorola 的标签 `MMI-W3WBS36.36-123-2-1`（kernel-msm issue #906）构建；所有源码版本都固定在 `TAGS.lock` 中。 |
| ✅ | 纯净构建（不含任何 Droidspaces 改动）的符号 CRC 与手机一致：**431 个中 431 个**原厂模块匹配。 |
| ✅ | 带 Droidspaces 的构建保持了这一点：**431/431** 匹配，`rust_binder.ko` 的 231 个导入全部匹配，Rust 符号 CRC 差异为 0。 |
| ✅ | 通过 `fastboot boot` 可在手机上启动：加载的模块与原厂内核相同，共 **535 个**。APatch root 可正常使用。 |
| ✅ | `droidspaces check` 找到了所有 MUST HAVE 和 RECOMMENDED 功能。 |
| ✅ | 已在作者的手机上永久刷入：正常重启后，Droidspaces 应用中的 Debian 13 容器及其终端可以运行。**请先永久安装内核并重启，再首次启动容器**（见[第 12 节](#known-issue)）。 |
| ✅ | 已在 Debian 13 容器内检查：`systemctl is-system-running` 为 `running`，没有失败的单元；SysV 共享内存和信号量可以创建和删除；overlayfs 和 cgroup v2 均存在。 |
| ✅ | Docker 26.1.5（Debian 13 的 `docker.io`）可在容器内运行，存储驱动为 cgroup v2 上的 `overlay2`，`docker run hello-world` 成功。Docker 警告内存、CPU 和 IO 限制不可用：cgroup 控制器没有委派到容器内，因此 `--memory` 和 `--cpus` 不会产生限制。 |

<a id="quick-install"></a>
## 快速安装：使用预编译内核（无需构建）

适合只想在这台手机上使用 Droidspaces 的人。[最新发布](https://github.com/sikkatu/razr-fold-droidspaces-kernel/releases/latest)里的 `boot.img` 就是由本仓库构建的内核，所以不需要构建机器，
也可以跳过 B 和 C 部分。

**你需要：** 系统版本为 `W3WBS36.36-123-2-1` 的 razr fold，已解锁 Bootloader（解锁会清除手机数据），通过
[APatch](https://github.com/bmax121/APatch) 获取的 root，USB 数据线，电脑上的 `adb` 和 `fastboot`，以及
[Droidspaces 应用](https://github.com/ravindu644/Droidspaces-OSS/releases)。在其他版本上不要刷机：原厂模块无法匹配，手机会 bootloop。

**1. 检查版本并备份 `boot`。** 备份就是你的回滚手段。

```bash
adb devices                                         # the phone must be listed as "device"
adb shell getprop | grep -F W3WBS36.36-123-2-1      # must print at least one line
S=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r'); echo "active slot suffix: $S"      # _a or _b
adb shell "su -c 'dd if=/dev/block/by-name/boot$S of=/sdcard/Download/boot${S}_backup.img bs=4M'"
adb pull /sdcard/Download/boot${S}_backup.img ~/boot${S}_backup.img && sha256sum ~/boot${S}_backup.img
```

**2. 下载镜像。** 从[最新发布](https://github.com/sikkatu/razr-fold-droidspaces-kernel/releases/latest)下载 `.img` 和 `.sha256`，校验后复制到手机。这是**未打补丁**的镜像，还没有 root。

```bash
F=boot-blanc_g-W3WBS36.36-123-2-1-droidspaces.img    # the name of the file you downloaded
cd ~/Downloads && sha256sum -c $F.sha256              # must print: OK
adb push ~/Downloads/$F /sdcard/Download/boot_ds.img
```

**3. 用 APatch 打补丁。** 在手机上打开 APatch 管理器，点击 **Install**（补丁图标），选择 `boot_ds.img`，输入你的
SuperKey，等待显示 "success"。（手机运行其他内核时，管理器显示 "not installed"，这是正常的。）然后取回结果：

```bash
P=$(adb shell 'ls -t /sdcard/Download/apatch_patched_*.img | head -1' | tr -d '\r'); echo "$P"
adb pull "$P" ~/boot_ds_apatch.img
```

**4. 刷入当前槽位并重启。** 只刷 `boot`。如果想先测试而不写入，把刷机那一行换成
`fastboot boot ~/boot_ds_apatch.img`；下次重启会回到原来的内核。

```bash
adb reboot bootloader
fastboot getvar current-slot                          # prints: current-slot: a   (or b)
fastboot flash boot_a ~/boot_ds_apatch.img            # use the slot printed above
fastboot reboot
```

**5. 安装 Droidspaces。** 从 [Droidspaces 发布页](https://github.com/ravindu644/Droidspaces-OSS/releases)安装 APK，授予 root，让应用安装后端。随后应用会要求重启：
**请重启，这是必须的**，否则容器启动后会立即退出。重启后检查内核和功能：

```bash
adb shell 'su -c "uname -r; /data/local/Droidspaces/bin/droidspaces check"'
```

预期结果：`6.12.38-android16-5-maybe-dirty-4k`，并且所有 MUST HAVE 和 RECOMMENDED 项都被找到（Macvlan 和 Process limit
是有意缺失的）。然后在应用中创建容器，例如 Debian 13。

**如果手机无法启动，或想换回原厂内核，** 请刷入第 1 步的备份：见 [F 部分](#part-f)。OTA 更新后，这个内核不再匹配手机：
不要把它刷到其他版本上。下面的完整指南只适合想自己构建内核的人。

## 目录

1. [这是什么，如何工作](#what-it-is)
2. [环境要求](#requirements)
3. [步骤总览](#overview)
4. [A 部分：准备手机并收集原厂文件](#part-a)
5. [B 部分：准备构建机器并获取源码](#part-b)
6. [C 部分：构建与验证](#part-c)
7. [D 部分：在手机上测试并获取 root](#part-d)
8. [E 部分：安装并检查 Droidspaces](#part-e)
9. [F 部分：永久刷入与回滚](#part-f)
10. [构建选项](#build-options)
11. [验证脚本检查什么](#verification)
12. [如果容器启动后立即退出](#known-issue)
13. [故障排查](#troubleshooting)
14. [仓库结构](#layout)
15. [未决事项](#open-points)
16. [致谢](#credits)

<a id="what-it-is"></a>
## 1. 这是什么，如何工作

Droidspaces 在 Android 上以容器方式运行完整的 Linux 发行版（含 systemd）。它需要手机原厂内核没有的一些内核选项：
SysV IPC、IPC 与 PID 命名空间、devtmpfs、POSIX 消息队列，以及几个 netfilter 模块（完整列表见
`configs/droidspaces.fragment`）。

难点在于手机会加载约 430 个**原厂厂商模块**（`vendor_dlkm`、`system_dlkm`）。启用 `CONFIG_MODVERSIONS` 后，每个模块都带有
它所用每个内核符号的 CRC。只要内核对其中任何一个符号算出不同的 CRC，该模块就会被拒绝加载，手机随即 bootloop。
修改内核选项会改变结构体布局，而结构体布局会改变 CRC。因此本项目做了三件事：

1. **使用 Motorola 自己的源码树**（构建标签处的 `kernel-common`，而不是原版 Google GKI），因此纯净构建本身就具有手机的
   CRC。这一点逐个模块验证（`scripts/phase3-crc.sh`）。
2. **只启用 Droidspaces 文档中注明在 GKI 上不破坏 ABI 的选项。** 有意关闭 `CONFIG_CGROUP_DEVICE`、`CONFIG_CGROUP_PIDS`
   和 `CONFIG_CFS_BANDWIDTH`。第一次尝试启用 `CONFIG_CGROUP_DEVICE` 时，`css_set` 从 456 字节增加到 480 字节，
   431 个原厂模块中有 394 个检查失败（`logs/phase4-crc.txt`、`logs/phase6-structs.txt`）。
3. **应用 Droidspaces 自带的 GKI 6.12 kABI 补丁。** 它把 `sysvsem` / `sysvshm` 移入 `task_struct` 中原有的 28 字节空洞
   （标记为 `__kabi_ignored`），因此没有任何现有成员移动。预编译的 `rust_binder.ko` 还导入了一些 Rust 符号，其名称和 CRC
   取决于 `bindgen` 所见的内容，所以 `scripts/rust-compat.py` 对 `bindgen` 隐藏 SysV IPC，并保留一个辅助函数
   （`rust_helper_from_kuid`）的编译，使这些名称和 CRC 也保持一致。

由于 CRC 匹配，**只需要替换 `boot.img`**。原厂的 `vendor_dlkm`、`system_dlkm`、`vendor_boot`、`dtbo`、`vbmeta` 和
`init_boot` 都不动。不会关闭 `CONFIG_MODVERSIONS`，也不会强制加载模块。

构建出的内核显示 `6.12.38-android16-5-maybe-dirty-4k`（原厂为 `…-gc11e7c3c844a-ab16026945-4k`）。这是预期行为：当模块带有 CRC
时，内核会跳过模块版本字符串中的 release 部分，而且 Android 的 first-stage init 仅按 major.minor 查找模块目录。

<a id="requirements"></a>
## 2. 环境要求

**构建机器**（原生 x86-64 Linux；ARM 版 Mac 无法运行 AOSP 的 x86 工具链）

- 32 GB 以上内存（有 swap 更好），约 200 GB 可用磁盘（仅同步源码就约 60 GB）。
- 能快速访问 `github.com` 和 `android.googlesource.com`。
- 软件包（Debian/Ubuntu 包名）：`git python3 patch curl dwarves binutils`，以及 Google 的 `repo` 工具。
  编译器（clang）和构建系统（Bazel/Kleaf）随同步下来的源码树一起提供。
- `dwarves` 提供 `pahole`，`binutils` 提供 `strings`；验证脚本都会用到。

**手机**

- Motorola razr fold `blanc_g`，版本 **`W3WBS36.36-123-2-1`**，**已解锁 bootloader**（解锁会清除手机数据）。
- 使用 [APatch](https://github.com/bmax121/APatch) 获取 root（读取原厂文件和运行 Droidspaces 都需要）。
- USB 数据线，以及连接手机的电脑上的 `adb` 和 `fastboot`
  （[platform-tools](https://developer.android.com/tools/releases/platform-tools)）。这可以是与构建机器不同的电脑。
- [Droidspaces 应用](https://github.com/ravindu644/Droidspaces-OSS/releases)。

<a id="overview"></a>
## 3. 步骤总览

| 部分 | 内容 | 在哪里做 | 耗时 |
|---|---|---|---|
| A | 检查手机版本、备份 `boot`、复制原厂模块 / 配置 / BTF | 手机 + 电脑 | 10 分钟 |
| B | 安装工具、克隆本仓库、获取 Motorola 源码 | 构建机器 | 约 1 小时（下载） |
| C | 纯净构建作为 CRC 基准、带 Droidspaces 的构建、验证 | 构建机器 | 1 小时到数小时 |
| D | `fastboot boot` 测试、用 APatch 打补丁、检查 root | 手机 + 电脑 | 20 分钟 |
| E | 安装 Droidspaces，运行 `droidspaces check` | 手机 | 10 分钟 |
| F | 永久刷入（Droidspaces 需要）或回滚 | 手机 + 电脑 | 5 分钟 |

<a id="part-a"></a>
## 4. A 部分：准备手机并收集原厂文件

请在**原厂**内核上进行，先不要尝试本仓库的任何东西。连接手机并打开 USB 调试。

**A1. 确认手机版本正确。**

```bash
adb devices                                         # 手机必须显示为 "device"
adb shell uname -r                                  # 期望值：6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k
adb shell getprop | grep -F W3WBS36.36-123-2-1      # 必须至少输出一行
```

如果没有输出，请对照 *设置 → 关于手机 → 版本号* 与 `W3WBS36.36-123-2-1`。如果内核字符串或版本不同，请停止：本仓库不适用于你的版本。

**A2. 备份当前的 `boot` 分区。** 这是你的回滚手段。它是手机当前正在使用的镜像（如果你已经在用 APatch，则包含 APatch）。

```bash
S=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r'); echo "当前槽位后缀：$S"      # _a 或 _b
adb shell "su -c 'dd if=/dev/block/by-name/boot$S of=/sdcard/Download/boot${S}_backup.img bs=4M'"
adb pull /sdcard/Download/boot${S}_backup.img ~/boot${S}_backup.img && sha256sum ~/boot${S}_backup.img
```

请把这个文件（例如 `~/boot_a_backup.img`）保存在安全的地方。

**A3. 复制验证时用来对比的原厂文件。** 它们放在构建机器上、仓库旁边的 `stock/` 目录中（git 会忽略该目录）。
请先克隆仓库（见 B3），然后在仓库目录内运行以下命令。如果手机连接的是另一台电脑，请在那台电脑上运行 `adb` 的命令，再把
`stock/` 目录拷过来。

```bash
cd ~/razr-fold-droidspaces-kernel
mkdir -p stock
adb exec-out 'su -c "cat /proc/config.gz"'           > stock/config.gz
adb exec-out 'su -c "cat /sys/kernel/btf/vmlinux"'   > stock/btf-vmlinux.bin
adb shell 'su -c "rm -rf /sdcard/stock; mkdir -p /sdcard/stock; cp -r /vendor_dlkm/lib/modules /sdcard/stock/vendor_dlkm_modules; cp -r /system_dlkm/lib/modules /sdcard/stock/system_dlkm_modules"'
adb pull /sdcard/stock/vendor_dlkm_modules stock/
adb pull /sdcard/stock/system_dlkm_modules stock/
adb shell 'rm -rf /sdcard/stock'
```

检查结果：

```bash
find stock -name '*.ko' | wc -l                      # 431
zcat stock/config.gz | grep -c '^CONFIG_'            # 几千行
ls -l stock/btf-vmlinux.bin                          # 几 MB，不是 0
```

<a id="part-b"></a>
## 5. B 部分：准备构建机器并获取源码

**B1. 安装工具。**

```bash
sudo apt install -y git python3 patch curl dwarves binutils
mkdir -p ~/bin
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o ~/bin/repo && chmod +x ~/bin/repo
export PATH="$HOME/bin:$PATH"                        # 也请把这一行加入 ~/.bashrc
git config --global user.name  "Your Name"           # repo init 需要用户名和邮箱
git config --global user.email "you@example.com"
```

**B2. 检查网络。** 以下两条命令都必须有响应：

```bash
git ls-remote https://github.com/MotorolaMobilityLLC/kernel-common.git refs/tags/MMI-W3WBS36.36-123-2-1
git ls-remote https://android.googlesource.com/kernel/manifest refs/heads/common-android16-6.12
```

**B3. 克隆本仓库。**

```bash
git clone https://github.com/sikkatu/razr-fold-droidspaces-kernel.git ~/razr-fold-droidspaces-kernel
cd ~/razr-fold-droidspaces-kernel
```

（如果还没有收集 `stock/` 文件，现在回到 A3。）

**B4. 验证所有固定的版本仍然存在。**

```bash
scripts/verify-tags.sh
git diff --stat TAGS.lock
```

没有 `MISSING` 行，并且 `git diff` 没有输出：你将构建的就是作者构建的那些提交。

**B5. 获取源码**（约 60 GB，可断点续传；如果中断，重新运行同一条命令即可）。

```bash
scripts/bootstrap.sh ~/kp-canoe
```

脚本会基于 AOSP GKI 清单（`common-android16-6.12`）执行 `repo init`，从
`manifests/moto-canoe-W3WBS36.36-123-2-1.xml` 添加 Motorola 的覆盖清单，然后运行 `repo sync`。它还会设置几个全局 git 选项
（低速自动中止、更大的 post buffer），让卡住的下载自动重试而不是一直挂起。输出末尾会列出 `OK common/Makefile`、
`OK soc-repo/build.config.msm.canoe`、`OK build/kernel/kleaf`、`OK prebuilts/clang`。请确认内核源码就是 Motorola 发布的那一份：

```bash
git -C ~/kp-canoe/kernel_platform/common rev-parse HEAD      # 49d57031b25ce1587c0bc107ab5afd6a35b9f834
```

<a id="part-c"></a>
## 6. C 部分：构建与验证

所有命令都在仓库目录中运行（`cd ~/razr-fold-droidspaces-kernel`）。构建产物始终位于
`~/kp-canoe/kernel_platform/out/msm-kernel-canoe-perf/dist`，下一次构建会覆盖它，所以每次构建后都要把结果复制出去。

**C1. 纯净构建：CRC 基准。** 完全不含 Droidspaces 改动。它证明工具链和源码树能复现手机内核的 ABI。

```bash
DROIDSPACES=0 scripts/build.sh perf ~/kp-canoe
mkdir -p ~/pristine-perf && rm -rf ~/pristine-perf/dist
cp -a ~/kp-canoe/kernel_platform/out/msm-kernel-canoe-perf/dist ~/pristine-perf/dist
scripts/run-logged.sh phase3-crc scripts/phase3-crc.sh
```

输出中应有这一行：`modules checked: 431   fully matching: 431   with mismatches: 0   unreadable: 0`。
如果不匹配的数量不是 0，**请停止**：你的源码树不是 Motorola 发布的那一份，由它构建出的任何东西都不能安全启动。
（请把 `logs/phase3-crc.txt` 附到 issue 中。）

**C2. 带 Droidspaces 的构建和完整验证。** 一个脚本完成构建，把结果保存到 `~/ds3-perf`，并对照原厂文件和纯净基准运行所有检查：

```bash
scripts/phase11-build-check.sh ~/kp-canoe ~/ds3-perf
```

它需要 `~/pristine-perf/symvers/all.symvers`（由 C1 生成）、`stock/` 目录和几 GB 的可用磁盘。在 24 核机器上增量重建约需
12 分钟；首次完整构建更久。如果你只想要内核，并愿意承担跳过检查的风险，`scripts/build.sh perf ~/kp-canoe` 只做构建。

**C3. 阅读末尾打印的汇总**（详情见 `logs/phase11-*.txt`）。期望结果：

```
modules checked: 431   fully matching: 431   with mismatches: 0   unreadable: 0
--- vs Droidspaces build: same CRC 231, DIFFERENT CRC 0, name NOT in Module.symvers 0
common Rust names with a different CRC: 0   common C names with a different CRC: 0
truly vanished (no shifted twin): 0   truly new: 0
!! task_struct layout differs (see diff above). Members after the first difference moved.
differing lines: 41   (stock-only '<': 16, built-only '>': 25)
ALL OPTIONS PRESENT
```

有两行需要解释：

- `task_struct layout differs`：只要 diff 不为空，脚本就会打印这句话。预期的 diff（见 `logs/phase11-abi.txt` 开头）只包含
  **新增**的行：`sysvsem`（偏移 164）和 `sysvshm`（偏移 172），它们位于原有的对齐空洞内部，没有任何现有成员移动。
  如果 diff 中出现*其他*行，或以 `<` 开头的行，说明布局确实改变了：不要刷机。（"members after the first difference moved"
  是脚本的通用措辞，不适用于在空洞内新增成员的情形。）
- `differing lines: 41` 是与原厂 `config.gz` 的配置差异。其中应包含 Droidspaces 的选项，另外还有关闭的
  `CONFIG_TRIM_UNUSED_KSYMS` 和 `CONFIG_MODULE_SIG_PROTECT*`（来自 `--notrim` 构建），以及调试信息压缩方式的切换。出现其他内容则值得检查。

**C4. 你的启动镜像**是 `~/ds3-perf/dist/boot.img`（96 MiB，boot 头 v4，只含内核，没有 ramdisk：与原厂格式相同）。
记下它的校验和：

```bash
sha256sum ~/ds3-perf/dist/boot.img
```

<a id="part-d"></a>
## 7. D 部分：在手机上测试并获取 root

`fastboot boot` **只加载一次镜像，不写入任何内容**。如果手机卡死，长按电源键直到重启：它会回到你已有的 `boot` 分区。
请在连接手机的电脑上运行这些命令（如果那是另一台机器，先把 `boot.img` 拷过去；下面的 `B` 是它的路径）。

**D1. 一次性启动未打补丁的镜像。**（此测试中没有 root。）

```bash
B=~/ds3-perf/dist/boot.img
adb shell 'cut -d" " -f1 /proc/modules | sort' > /tmp/mods_before.txt
adb reboot bootloader
for i in $(seq 30); do fastboot devices | grep -q fastboot && break; sleep 1; done
if fastboot boot "$B"; then
  for i in $(seq 90); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 3; done
  adb shell 'uname -r; getprop sys.boot_completed; echo ns: $(ls /proc/self/ns); ls -d /proc/sysvipc'
  adb shell 'cut -d" " -f1 /proc/modules | sort' > /tmp/mods_after.txt
  echo "模块数 之前/之后：$(wc -l < /tmp/mods_before.txt) / $(wc -l < /tmp/mods_after.txt)"
  diff /tmp/mods_before.txt /tmp/mods_after.txt && echo "模块集合相同"
else
  echo "fastboot boot 失败；让手机恢复：fastboot reboot"
fi
```

期望结果：

- `uname -r` 输出 `6.12.38-android16-5-maybe-dirty-4k`。如果输出的是原厂的 `…-gc11e7c3c844a-…`，说明手机没有接受该镜像，
  仍然启动了旧内核。
- `sys.boot_completed` 为 `1`；命名空间列表中有 `user`、`pid`、`ipc`；存在 `/proc/sysvipc`。
- 两次的模块集合相同（作者手机上是 535 和 535）。

**D2. 用 APatch 给镜像打补丁**（Droidspaces 需要在此内核上有 root）。

```bash
adb push ~/ds3-perf/dist/boot.img /sdcard/Download/boot_ds.img
```

在手机上：打开 APatch 管理器，点击**安装**（补丁图标），选择 `boot_ds.img`，输入你的 SuperKey（与你已在使用的相同；
手机运行这个未打补丁的内核时，管理器显示"未安装"，这是正常的），等待"成功"。然后取回结果并启动一次：

```bash
F=$(adb shell 'ls -t /sdcard/Download/apatch_patched_*.img | head -1' | tr -d '\r'); echo "$F"
adb pull "$F" ~/boot_ds_apatch.img
adb reboot bootloader; for i in $(seq 30); do fastboot devices | grep -q fastboot && break; sleep 1; done
fastboot boot ~/boot_ds_apatch.img
```

**D3. Android 启动后，检查新内核上的 root：**

```bash
adb wait-for-device; adb shell 'su -c "id; uname -r; grep -cE . /proc/modules"'
```

期望：`uid=0`、`6.12.38-android16-5-maybe-dirty-4k`，以及 `535` 个模块。APatch 管理器显示"工作中"。

注意：**任何一次重启都会让手机回到 `boot` 分区里已安装的内核**。在你只使用 `fastboot boot` 期间，每次重启后都要重复 D2 的最后两行，
或者按 F 部分让它永久生效。

<a id="part-e"></a>
## 8. E 部分：安装并检查 Droidspaces

**E1. 安装应用。** 从 [Droidspaces 发布页](https://github.com/ravindu644/Droidspaces-OSS/releases)下载 APK，安装，授予 root，
并让它安装后端（后端位于 `/data/local/Droidspaces`）。随后应用会要求**重启，并且必须重启**：不重启的话，容器启动后会立即退出（见第 12 节）。重启会丢掉 D2 中用 `fastboot boot` 加载的临时内核，所以请先完成 F 部分，再重启，然后继续 E2。

**E2. 检查内核功能。** Termux 的 PATH 中没有 `droidspaces`，所以请使用完整路径：

```bash
adb shell 'su -c "/data/local/Droidspaces/bin/droidspaces check"'
```

期望：所有 MUST HAVE 和 RECOMMENDED 项都找到。有两个可选项被有意缺省：**Macvlan** 和 **Process limit**
（`CONFIG_CGROUP_PIDS`）。Droidspaces 自己说明 `CGROUP_PIDS`、`CFS_BANDWIDTH` 和 `CGROUP_DEVICE` 在 GKI 上会破坏 kABI，
而本项目优先保证原厂模块仍能加载。

**E3. 在应用中创建并启动容器**（例如应用列表中的 Debian 13），然后在 Termux 中连接：

```bash
su -c "/data/local/Droidspaces/bin/droidspaces --name='debian' enter"
```

**E4. 容器启动后，在容器内运行的检查：**

```bash
uname -r                               # 本仓库构建的内核
systemctl is-system-running            # running（或 degraded）
ipcmk -M 4096; ipcmk -S 1; ipcs -m -s  # SysV IPC 可用，这是 Droidspaces 的要求
```

之后可以像在任何 Debian 上一样安装 Docker。

<a id="part-f"></a>
## 9. F 部分：永久刷入与回滚

只有在 D 部分通过并且持有 A2 的备份之后才做这一步。作者正是这样做的（把 APatch 打过补丁的镜像刷入当前槽位，然后重启），手机现在运行正常，Droidspaces 可用。**这也是使用 Droidspaces 的前提**：请在首次启动容器之前完成。

**F1. 只把打过补丁的镜像刷入当前槽位。**

```bash
adb reboot bootloader
fastboot getvar current-slot                          # 输出：current-slot: a   （或 b）
fastboot flash boot_a ~/boot_ds_apatch.img            # 使用上面输出的槽位
fastboot reboot
```

**只**刷入 `boot`。不要动 `vbmeta`、`vendor_boot`、`dtbo`、`init_boot` 和 `vendor_dlkm`：安全性依赖于 CRC 匹配，
其他分区都是手机自己的。

**F2. 回滚**（手机无法启动时也用它恢复）：

```bash
# 在 bootloader 中进行（Motorola 上为电源键 + 音量减，或：adb reboot bootloader）
fastboot flash boot_a ~/boot_a_backup.img             # A2 中的文件，同一个槽位
fastboot reboot
```

OTA 更新后，手机会替换自己的内核和模块，此时本仓库不再匹配：不要把它刷到另一个版本上。

<a id="build-options"></a>
## 10. 构建选项

`scripts/build.sh` 的环境变量（默认值加粗）：

| 变量 | 取值 | 含义 |
|---|---|---|
| `DROIDSPACES` | **1**, 0 | `0` 构建纯净内核（CRC 基准）。 |
| `DS_KABI` | **ds**, reloc, use | 使用 `patches/droidspaces/` 中哪个 `task_struct` 补丁。`ds` 是 Droidspaces 自己为 GKI 6.12+ 提供的补丁；`reloc` 和 `use` 是较早的变体。 |
| `RUST_COMPAT` | **1**, 0 | 是否运行 `scripts/rust-compat.py`。`0` 会跳过，仅用于对比：此时 `rust_binder.ko` 将无法加载。 |
| `PRODUCT` | **blanc_g** | 传给 `build_kernel_product.sh` 的 Moto 产品名。 |
| `FORCE_LOAD_MODULES` | **0**, 1 | **危险。** 绕过模块 CRC 检查。这里永远不需要。 |

参数：`scripts/build.sh [variant=perf] [workdir=~/kp-canoe]`。`perf` 是与手机匹配的变体。

<a id="verification"></a>
## 11. 验证脚本检查什么

| 脚本 | 检查内容 |
|---|---|
| `verify-tags.sh` | 清单中每个版本都能在 GitHub 上解析；写入 `TAGS.lock` |
| `check-config.sh <Image>` | `configs/required-options.txt` 中的每个选项在真实内核镜像内嵌的配置里都是 `=y`（Kconfig 会静默丢弃依赖未满足的选项） |
| `check-modules.py`、`phase3-crc.sh` | 每个原厂 `.ko` 所导入符号的 CRC（既包括旧的 `__versions` 表，也包括存放长 Rust 名称的扩展表 `__version_ext_*`）与构建出的内核对比 |
| `rust-diag.py` | Rust 符号的名称与 CRC，纯净构建对比带 Droidspaces 的构建，以及原厂 `rust_binder.ko` 导入的所有符号 |
| `check-abi.sh`、`phase3b.sh` | 原厂内核（来自手机的 BTF）与构建结果的 `task_struct` 布局，以及与手机 `config.gz` 的配置差异 |
| `phase10-recheck.sh`、`phase11-build-check.sh` | 上述检查的端到端重跑；第 11 阶段还会重新构建 |
| `run-logged.sh <名称> <命令...>` | 运行命令并把输出保存到 `logs/<名称>.txt` |

`logs/` 目录是证据链，每个阶段一个文件：1 标签与源码，2 纯净构建，3 与原厂模块的 CRC 对比，4 第一次带 Droidspaces 的构建
（含 `CGROUP_DEVICE`：394/431 不匹配），5 至 6 符号与结构体分析，7 不含 `CGROUP_DEVICE` 的构建（剩 1 个不匹配），8 ABI 与 binder
事实，9 boot 镜像头，10 扩展 modversions 与 `rust_binder.ko` 诊断，11 带 `rust-compat.py` 的最终构建（0 个不匹配）。

<a id="known-issue"></a>
## 12. 如果容器启动后立即退出

**现象。** 在 Droidspaces 应用中，容器提示 "started with PID …"，几毫秒后进程就消失了。`droidspaces enter` 提示容器没有运行。
`Logs/<名称>/log` 的结尾是：

```
Booting 'debian' (init: /sbin/init)...
[SEC] Bounding set hardened (dropped 10 caps).
Container 'debian' is running in background.
[monitor] Detected container SHUTDOWN (exit: 1)        <- 约 14 毫秒之后
```

并且 `Logs/<名称>/console` 始终为空。

**解决办法。** 永久安装内核（F 部分），并在安装完 Droidspaces 后端后**按应用的要求重启手机**。在作者的手机上，当内核只是通过
`fastboot boot` 加载、并且拒绝了应用的重启请求时，容器正是这样退出的。永久刷入并正常重启之后，Debian 13 容器及其终端都能正常工作。
确切原因没有被单独定位出来，所以请把重启视为必须步骤。

**故障期间已排除的原因**（如果重启后仍出现同样现象，这些信息有用）：rootfs 镜像完好（`/sbin/init` → `systemd`，动态加载器和库都在，
ext4 镜像能正常挂载），内核日志里没有 panic 或 OOM，`droidspaces check` 也通过。在 Droidspaces 源码中，init 的 `execve` 失败总会写入日志，
而这里没有任何记录，说明 init 已被执行，随后在几毫秒内结束。注意，Droidspaces（`src/monitor/monitor.c`）对真正的退出码 1，
以及 init 被除 SIGHUP 以外的任何信号杀死，都会报告 "exit: 1"。如果重启后问题依旧，请提交 issue 并附上
`/data/local/Droidspaces/Logs/<名称>/log`。

<a id="troubleshooting"></a>
## 13. 故障排查

| 问题 | 处理方法 |
|---|---|
| `repo sync` 卡住或失败 | 重新运行 `scripts/bootstrap.sh`；它可以断点续传，并会用更少的并发重试。 |
| `rust-compat failed, not building` | 脚本在源码树中找不到锚点，没有做任何修改；它会打印检查过的那几行。你的源码树与 `TAGS.lock` 不一致：重新执行 B4 和 B5。 |
| `phase11-build-check.sh` 报 `only … MB free` | 删除旧的 `~/*-perf` 目录。 |
| `missing ~/pristine-perf/symvers/all.symvers` | 先执行 C1。 |
| `no stock/*_dlkm_modules` | 在仓库目录内执行 A3。 |
| 纯净构建的 `phase3-crc` 出现不匹配 | 停止，见 C1。 |
| `fastboot devices` 没有输出 | 手机不在 bootloader 中，或缺少 USB 规则；试试 `sudo fastboot devices`。 |
| `fastboot boot` 报错 | 请把原文贴到 issue 中。手机没有被改动；执行 `fastboot reboot`。 |
| 手机忽略镜像（`uname -r` 仍是原厂的） | bootloader 没有接受该镜像。请确认使用的是 96 MiB 的 `boot.img`，而不是 `Image` 或 `boot-gz.img`。 |
| D1 之后 APatch 管理器显示"未安装" | 在未打补丁的测试内核上这是正常的。执行 D2。 |
| 永久刷入后 bootloop | F2：刷回 A2 的备份。 |
| Termux 中提示 `droidspaces: inaccessible or not found` | 使用 `/data/local/Droidspaces/bin/droidspaces`。 |
| 容器立即退出 | 见[第 12 节](#known-issue)。 |

<a id="layout"></a>
## 14. 仓库结构

| 路径 | 内容 |
|---|---|
| `scripts/` | 构建、标签验证、CRC / ABI / 配置检查（见第 11 节） |
| `configs/droidspaces.fragment` | 添加到基础配置的内核选项 |
| `configs/required-options.txt` | 最终内核中必须为 `=y` 的选项 |
| `configs/qcom-dtc-BUILD.bazel` | Qualcomm `dtc` 仓库的替换 Bazel 文件（Moto 的 `BUILD.dtc` 已过时） |
| `patches/droidspaces/` | `task_struct` 的 kABI 补丁（默认是 `droidspaces-upstream-6.12-sysvipc.patch`） |
| `manifests/` | 给 `repo` 用的 Motorola 覆盖清单（`moto-canoe-W3WBS36.36-123-2-1.xml`） |
| `TAGS.lock` | 每个源码仓库的确切提交 |
| `logs/` | 每个阶段的输出 |
| `docs/` | 源码树说明，以及 README 使用的图片 |
| `stock/` | **不在 git 中**：你手机的原厂模块、配置和 BTF（A 部分） |

<a id="open-points"></a>
## 15. 未决事项

- `kernel_platform-build-kernel` 没有对应这一版本的标签，停留在 `MMI-W3WB36.36-48-5`。
- 原厂 `vendor_dlkm` 中约有 148 个模块是 `canoe_perf_dist` 不会构建的，所以本项目既不重建也不刷入 `vendor_dlkm` /
  `system_dlkm`。其中约 16 个模块，Motorola 的 GitHub 上有源码仓库，但没有对应这一版本的标签（mm-drivers、mmrm-driver、
  video-driver、datarmnet、datarmnet-ext）。
- 清单中尚未包含 `vendor-qcom-opensource-data-kernel`，而 Motorola 实际上已为这一版本打了标签。
- 原厂模块有 890 个导入指向由其他原厂模块（而非内核）导出的符号，因此无法静态比较它们的 CRC。启动测试（与原厂相同的 535 个模块）
  覆盖了这部分。
- 容器内 Docker 的资源限制（`--memory`、`--cpus`）无效，因为 cgroup 控制器没有委派到容器内。普通容器和网络可以正常工作。

<a id="credits"></a>
## 16. 致谢

- 感谢 Motorola Mobility 发布这一版本的内核源码（kernel-msm issue #906）。
- [zorrobyte/razr-fold-2026-kernel-build](https://github.com/zorrobyte/razr-fold-2026-kernel-build)，本项目的构建辅助脚本源自它。
- [ravindu644/Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) 提供运行时、内核配置指南和 GKI 6.12 的 kABI 补丁。
- Google 的 AOSP / Android Common Kernel 以及 Kleaf 构建系统。
