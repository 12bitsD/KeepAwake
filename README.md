<div align="center">

<picture>
  <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/12bitsD/KeepAwake/main/docs/assets/logo-compact-dark.svg">
  <source media="(max-width: 600px) and (prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/12bitsD/KeepAwake/main/docs/assets/logo-compact-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/12bitsD/KeepAwake/main/docs/assets/logo-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/12bitsD/KeepAwake/main/docs/assets/logo-light.svg">
  <img alt="KeepAwake — native macOS menu bar utility" src="https://raw.githubusercontent.com/12bitsD/KeepAwake/main/docs/assets/logo-light.svg" width="800" height="200" fetchpriority="high">
</picture>

<p>
  <a href="https://github.com/12bitsD/KeepAwake/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/12bitsD/KeepAwake?style=flat-square&amp;color=black&amp;label=release"></a>
  <a href="https://github.com/12bitsD/KeepAwake/releases/latest"><img alt="macOS 12 or later, Apple Silicon" src="https://img.shields.io/badge/macOS_12%2B-arm64-black?style=flat-square"></a>
  <a href="Sources/main.swift"><img alt="Swift and AppKit" src="https://img.shields.io/badge/Swift-AppKit-black?style=flat-square"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-black?style=flat-square"></a>
</p>

<p>
  <a href="#安装">安装</a> ·
  <a href="#功能">功能</a> ·
  <a href="#使用">使用</a> ·
  <a href="#工作原理">工作原理</a> ·
  <a href="#从源码构建">源码构建</a>
</p>

</div>

一个轻量、原生的 macOS 菜单栏防熄屏工具。一个开关、一组计时器，让 Mac 只在需要时保持清醒。

**Swift / AppKit · 无第三方依赖 · 不联网 · 不修改系统电源设置**

## 安装

<table role="presentation">
  <tr>
    <td width="50%" valign="top">
      <strong>01 / 下载</strong><br><br>
      <a href="https://github.com/12bitsD/KeepAwake/releases/download/v1.2.0/KeepAwake-1.2.0-macos-arm64.dmg"><strong>下载 KeepAwake v1.2.0 DMG</strong></a><br><br>
      Apple Silicon Mac（arm64）<br>
      macOS 12.0 或更高版本
    </td>
    <td width="50%" valign="top">
      <strong>02 / 拖入应用程序</strong><br><br>
      打开 DMG，将 <code>KeepAwake.app</code> 拖入 <code>Applications</code>。<br><br>
      从“应用程序”启动，然后推出 DMG 镜像。
    </td>
  </tr>
</table>

> 当前附件使用 ad-hoc 签名，未提供 Apple Developer ID 签名或公证。如 macOS 阻止打开，请在“系统设置 → 隐私与安全性”中查看并确认是否允许运行。

## 功能

<table role="presentation">
  <tr>
    <td width="50%" valign="top">
      <strong>01 / 一键防熄屏</strong><br>
      同时阻止显示器睡眠和系统闲置睡眠，菜单一键切换。
    </td>
    <td width="50%" valign="top">
      <strong>02 / 精确计时</strong><br>
      预设 1 分钟至 1 小时，也可自定义 1–10080 分钟或无限期。
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <strong>03 / 到期处理</strong><br>
      显示倒计时，到期自动恢复；可选立即关闭显示器。
    </td>
    <td width="50%" valign="top">
      <strong>04 / 合盖运行</strong><br>
      接通电源时阻止合盖系统睡眠，内置显示屏正常关闭。
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <strong>05 / 无感驻留</strong><br>
      只驻留菜单栏，不占用 Dock；记住时长和功能选项。
    </td>
    <td width="50%" valign="top">
      <strong>06 / 干净退出</strong><br>
      手动关闭或退出应用时，自动清理对应防休眠进程。
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <strong>07 / 全屏最低亮度</strong><br>
      一键将所有可控屏幕降到最低亮度，关闭时逐屏恢复原值。
    </td>
    <td width="50%" valign="top">
      <strong>08 / 全局快捷键</strong><br>
      默认 ⌃⌥⌘B，可在菜单中录制自己的亮度模式快捷键。
    </td>
  </tr>
</table>

## 使用

<p align="center">
  <strong>01 / 点击杯子</strong> →
  <strong>02 / 选择时长</strong> →
  <strong>03 / 开启防熄屏</strong>
</p>

应用启动后默认不开启防熄屏。选择预设或自定义整数分钟数（默认“无限期”），再点击“开启防熄屏”；实心杯子表示正在保持唤醒。

“到时自动息屏”和“合盖保持唤醒”默认开启，可在菜单中分别调整。只有有限时长自然到期时才可能自动息屏；无限期、手动关闭或退出应用都不会触发息屏。

### 最低亮度模式

点击“开启最低亮度模式”，或在 KeepAwake 驻留时按 **⌃⌥⌘B**，会将所有可控屏幕降到最低亮度。再次点击或按下同一快捷键，逐屏恢复开启前的亮度或色彩表。该模式独立于防熄屏开关和倒计时。

点击“亮度快捷键”可录制新组合键；快捷键至少包含 Command 或 Control，Esc 取消录制。配置会保存在本机，重启应用后仍生效。无需辅助功能权限。

正常关闭模式或退出应用时会恢复原亮度。硬件亮度在异常退出后会由下次启动尝试恢复，gamma 色彩表会随进程退出由系统恢复；暂时断开或不可控制的屏幕会保留硬件恢复记录，重连后重试。

## 工作原理

KeepAwake 调用 macOS 自带的 `caffeinate`，不安装后台服务。计时由应用自身管理，子进程跟随应用生命周期退出。

**合盖保持唤醒 / 开启**

```bash
/usr/bin/caffeinate -dis -w <PID>
```

接通电源时额外阻止合盖系统睡眠。

**合盖保持唤醒 / 关闭**

```bash
/usr/bin/caffeinate -di -w <PID>
```

仅阻止显示器和系统闲置睡眠。

<details>
  <summary><strong>参数与到期行为</strong></summary>
  <br>
  <ul>
    <li><code>-d</code>：阻止显示器闲置睡眠。</li>
    <li><code>-i</code>：阻止系统闲置睡眠。</li>
    <li><code>-s</code>：阻止系统睡眠，包括接通电源时的合盖睡眠。</li>
    <li><code>-w</code>：跟随 KeepAwake 的进程生命周期。</li>
  </ul>
  <p>有限时长自然到期且开启“到时自动息屏”时，应用运行 <code>/usr/bin/pmset displaysleepnow</code>。该命令只请求显示器睡眠，不执行锁屏命令。</p>
  <p>保持唤醒期间切换合盖模式会重启 <code>caffeinate</code>，并保留原倒计时。</p>
</details>

**最低亮度模式**

内置屏通过 DisplayServices 读写亮度；Apple Silicon 外接屏优先通过 IOAVService 使用 DDC/CI 的 MCCS `VCP 0x10` 读写硬件亮度，并兼容 AppleCLCD2 与 IOMobileFramebufferShim 两类设备节点。DDC 不可用或回复异常时，自动改用 gamma 软件调光，关闭模式时恢复原始色彩表。显示器操作串行执行，硬件最低亮度写入前保存每块屏幕的原始值。模式不会发送显示器电源关闭命令。

全局快捷键使用 Carbon `RegisterEventHotKey`，只在 KeepAwake 运行时切换亮度模式，不会启动或退出应用。

## 从源码构建

**01 / 编译**

需要 Swift 编译器，可由 Xcode Command Line Tools 提供。构建产物位于 `build/KeepAwake.app`。

```bash
git clone https://github.com/12bitsD/KeepAwake.git
cd KeepAwake
./build.sh
open build/KeepAwake.app
```

**02 / 安装到当前用户**

构建脚本为当前机器架构生成原生可执行文件。

```bash
INSTALL_DIR="$HOME/Applications" ./build.sh
open "$HOME/Applications/KeepAwake.app"
```

## 边界

- 合盖保持唤醒需要连接电源适配器；它让系统继续运行，不让内置显示屏在合盖后保持亮起。
- 不阻止屏幕锁定，不绕过系统安全设置，也不覆盖管理员或其他系统策略强制的电源设置。
- 自动息屏后是否锁定仍由 macOS 的密码策略决定，KeepAwake 不会修改该策略。
- 最低亮度是显示器支持的最低硬件亮度，不保证背光完全关闭。
- 外接屏优先使用 DDC/CI 调整硬件亮度；DDC 不可用时使用 gamma 软件调光。DisplayLink、Sidecar、AirPlay 和虚拟显示器的 gamma 支持因设备而异，两种方式都失败时会明确报告。
- 亮度控制使用私有系统接口，可能受 macOS 更新影响，因此不适用于 Mac App Store 分发。

<br>

<div align="center">
  <sub>SMALL TOOL. NO NOISE.</sub><br><br>
  <a href="LICENSE">MIT License</a> ·
  <a href="https://github.com/12bitsD/KeepAwake/releases">Releases</a> ·
  <a href="https://github.com/12bitsD/KeepAwake">GitHub</a>
</div>
