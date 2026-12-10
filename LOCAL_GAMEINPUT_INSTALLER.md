# 本地自用 GameInput 无 HSC 安装版说明

> 状态：本地自用，不提交上游，不推送 GitHub。  
> 记录日期：2026-12-10。  
> 源码分支：`test/gameinput`，基线提交：`ea144cc fix(poll): count XInput activity as user activity`。

## 1. 这个版本是什么

这是一个基于上游最新源码、叠加本地 GameInput 实验改动的自用版 BatteryHub。

目标：

- 保留 XInput + GameInput 两个手柄活动源，使纯手柄操作时仍能正常刷新电量；
- 保留 idle-aware polling，避免 BatteryHub 的 HID 读取重置 Windows 显示器空闲计时器；
- 禁用软件内自动更新，避免上游正式版覆盖本地改动；
- 不打包 `headsetcontrol.exe`，减少无关依赖；
- 与原版 BatteryHub 保持独立安装身份，避免原版和本地版互相覆盖。

## 2. 当前产物

安装包：

```text
dist\BatteryHub-GameInputLocal-Setup-1.1.1-nohsc.exe
```

安装包 SHA256：

```text
6E467FC7E5E63CF49B3AC5515FA8DC98FE26F0068077A6F10515032F2F1CECC4
```

校验文件：

```text
dist\SHA256SUMS-gameinput-nohsc.txt
```

主程序 `BatteryHub.exe` 是构建安装包时的中间产物，清理工作区后不保留；它已被打进上面的安装包。需要单文件时，用第 7 节的一键脚本重新生成。

当时构建产物的 SHA256 记录：

```text
F3DA09C5746301E3C22D023B2C3B17D5B7E55D236F36900C2985101950FE1F2D
```

当时冒烟测试命令：

```powershell
BatteryHub.exe --list
```

测试结果：识别到 Logitech G502 X LIGHTSPEED 和 MOONDROP EDGE。

## 3. 安装身份

本地版刻意与原版 BatteryHub 分离：

| 项目 | 值 |
|---|---|
| 应用名 | `BatteryHub GameInput Local` |
| 版本 | `1.1.1` |
| 构建通道 | `dev` |
| AppId | `BDC0EFAD-9C5C-49E5-BF30-2D394D195CBE` |
| 默认目录 | `%LOCALAPPDATA%\Programs\BatteryHub GameInput Local` |
| 开始菜单项 | `BatteryHub GameInput Local` |
| 卸载项 | `BatteryHub GameInput Local` |
| 自启动项 | `BatteryHubGameInputLocal` |
| 安装包文件名 | `BatteryHub-GameInputLocal-Setup-1.1.1-nohsc.exe` |

`dev` 通道会让软件内自动更新禁用。右键菜单里的更新项不会用于升级这个本地版本。

以后要更新本地版，做法是重新编译并重新运行本地安装包，而不是点软件内“检查更新”。

## 4. 无 HSC 的具体含义

安装包不包含 `headsetcontrol.exe`。

安装脚本中：

- `[Files]` 只写入：
  - `BatteryHub.exe`
  - `LICENSE.txt`
  - `THIRD_PARTY_NOTICES.txt`
- `[InstallDelete]` 会删除目标目录里残留的 `headsetcontrol.exe`
- 不使用上游 `installer\build-installer.ps1`，因为那个脚本会下载并打包 HeadsetControl

这不影响这些设备：

- Logitech 鼠标
- G502 X
- Razer Basilisk X
- 飞智手柄
- Xbox / XInput 兼容手柄
- DS5
- 走标准蓝牙电量路径的耳机

可能受影响的是：只有 HeadsetControl 通道才支持电量的耳机。

## 5. 本地源码改动

当前仍在本地工作区，未提交：

```text
 M src/drivers/drivers.h
 M src/main.cpp
?? src/drivers/gameinput.cpp
?? src/drivers/gameinput.h
?? installer/local-gameinput/
```

关键代码：

- `src/drivers/gameinput.cpp`：动态加载 `gameinput.dll`，手写最小 COM vtable，读取手柄状态变化；
- `src/drivers/gameinput.h`：声明 `LastGameInputActivityTick()`；
- `src/drivers/drivers.h`：声明 XInput / GameInput 活动检测函数；
- `src/main.cpp`：`SessionIdleMs()` 同时考虑键鼠、XInput、GameInput 活动源。

本地策略：XInput 和 GameInput 都保留。XInput 是轻量兜底，GameInput 覆盖 DS5 这类不走 XInput 的手柄活动。

## 6. 本地构建工具

编译器：

```text
C:\mingw_portable\mingw64\bin
```

Inno Setup：

```text
%LOCALAPPDATA%\Programs\Inno Setup 7
```

已安装版本：Inno Setup 7.1.1。  
下载包 SHA256 已按官方发布页校验，数字签名有效。

## 7. 以后重新编译并打包

修改源码后，在这个目录执行：

```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\21\WorkBuddy\2026-12-07-10-30-27\upstream_pr\installer\local-gameinput\build-and-package-local.ps1" -Version 1.1.1 -Channel dev
```

这个脚本会依次完成：

1. 生成 `build\version.h`
2. 生成语言资源 `build\languages.txt`
3. 用 MinGW 编译 `BatteryHub.exe`
4. 调用 Inno Setup 编译本地无 HSC 安装包
5. 写 `dist\SHA256SUMS-gameinput-nohsc.txt`

如果只改了安装脚本、没改源码，可以只运行：

```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\21\WorkBuddy\2026-12-07-10-30-27\upstream_pr\installer\local-gameinput\build-local-gameinput.ps1" -Version 1.1.1
```

不要运行上游的：

```text
installer\build-installer.ps1
```

因为那会打包 HSC，并使用官方身份。

## 8. 安装与切换注意事项

安装前建议先退出原版 BatteryHub。

原因：

- 两个版本可以分别安装；
- 但源码里的 mutex 仍叫 `Local\WirelessBatteryTray`；
- 所以同一时间只能运行一个 BatteryHub 进程；
- 如果原版正在运行，本地版启动后可能立刻退出。

两个版本互不影响的部分：

- 安装目录
- 卸载项
- 开始菜单快捷方式
- 自启动项

仍共享的部分：

- 应用内部配置注册表 `Software\WirelessBattery`
- 历史记录等设置位置

本地版卸载时不会删除 `Software\WirelessBattery`，因此不会破坏原版配置。

## 9. GitHub 状态

本工作没有改动 GitHub 上的 issue、PR、commit 或分支远端状态。

当前远端 PR 和 issue 保持原样：

- Issue #4274
- PR #4275，head 仍为 `ea144cc`

本地 GameInput 实验不提交、不推送。
