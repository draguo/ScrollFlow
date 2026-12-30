<p align="center">
  <img src="docs/logo.png" width="112" alt="ScrollFlow">
</p>
<h1 align="center">ScrollFlow</h1>
<p align="center">鼠标滚轮向下滚，页面往下读。触控板依然跟手。</p>
<p align="center">
  <a href="https://github.com/draguo/ScrollFlow/releases/latest">下载 Apple 芯片版</a> ·
  macOS 13+ · <a href="LICENSE">MIT</a>
</p>

ScrollFlow 是一个 macOS 菜单栏工具。你可以分别选择是否反转鼠标和触控板的滚动方向，无需更改系统的「自然滚动」设置。

## 快速开始

1. 在 [Releases](https://github.com/draguo/ScrollFlow/releases/latest) 下载文件名以 `-macOS-arm64.zip` 结尾的应用包，解压并将 ScrollFlow 拖入「应用程序」。
2. 打开应用，点「授权…」，在「系统设置 → 隐私与安全性 → 辅助功能」中允许 ScrollFlow。它需要这项权限来调整滚轮事件。
3. 如果你习惯触控板的自然滚动，保持 macOS「自然滚动」开启。ScrollFlow 默认只反转鼠标，打开网页试试滚轮即可。

发布包使用本地临时签名，未经 Apple 公证。macOS 可能会阻止首次打开。你也可以按下文从源码构建。更新或重新编译后，系统可能要求再次授权。

<p align="center">
  <img src="docs/settings.png" width="426" alt="离线演示中的设置窗口，已选鼠标滚轮、垂直和水平反转，每格滚动两行">
</p>

## 按习惯调整

| 想要的效果 | 设置方法 |
| --- | --- |
| 只反转鼠标上下滚动 | 设备只选「鼠标滚轮」，方向只选「垂直」 |
| 每格滚动固定行数 | 打开「固定滚轮步长」，可选 1–20 行，默认 2 行 |
| 保留系统加速度 | 关闭「固定滚轮步长」 |
| 临时暂停 | 点菜单栏双箭头，取消「启用滚动反转」 |
| 隐藏菜单栏图标 | 开启「低内存模式」并关闭设置窗口。要再调整，重新打开应用 |

方向选项对所有勾选的设备生效。固定步长只作用于已反转的普通滚轮方向。需要开机后自动运行时，打开「登录时自动启动」。

## 为什么有些鼠标需要勾选「触控板」？

ScrollFlow 根据连续滚动标记、手势阶段和惯性阶段识别输入。妙控鼠标、部分高精度滚轮和第三方驱动会发出类似触控板的连续事件。这类事件共用触控板规则，无法按硬件单独区分。

## 构建与测试

在 macOS 13 或更高版本上安装 Xcode 命令行工具和稳定版 Rust。项目没有第三方 Cargo 依赖。

```sh
git clone https://github.com/draguo/ScrollFlow.git
cd ScrollFlow
cargo test --locked --offline --release
./build.sh
```

构建产物为 `dist/ScrollFlow.app`。以下两个离线测试分别检查菜单和设置窗口、低内存后台。测试只处理模拟事件，不接管桌面滚动，也不写入用户偏好。

```sh
./dist/ScrollFlow.app/Contents/MacOS/ScrollFlow --benchmark
./dist/ScrollFlow.app/Contents/MacOS/ScrollFlow --eco-benchmark
```

Rust 通过 CoreGraphics 处理滚动事件，AppKit 设置窗口按需启动，关闭后释放。低内存模式通过文件锁交接监听。图标由 [Icons.m](assets/Icons.m) 在构建时绘制，滑轨残影是静态图形。

应用不记录输入内容，不依赖网络服务。偏好设置保存在本机的 `local.scrollflow.ScrollFlow` 域中。

## 许可证

按 [MIT 许可证](LICENSE) 开源。使用、修改或分发时请保留版权和许可声明。
