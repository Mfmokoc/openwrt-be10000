# Xiaomi BE10000 — RC04

[English](README.md) | [Русский](README_RUS.md) | [简体中文](README_CN.md)

## OpenWrt 25.12 SNAPSHOT — Linux 6.18.64

[![Release](https://img.shields.io/badge/release-v0.1.0--rc4-blue)](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc4)
![Linux](https://img.shields.io/badge/Linux-6.18.64-blue)
![Hardware](https://img.shields.io/badge/hardware-RC01-orange)
![Wireless](https://img.shields.io/badge/backports-7.2--r77-blue)

> [!WARNING]
> 仅支持小米 BE10000 路由器的 RC01 硬件版本。
>
> RC04 表示固件发布版本，而不是硬件版本。
>
> 请勿在其他硬件版本上安装此固件。
> 这是候选发布版本，而非稳定版本。

## 项目简介

基于 OpenWrt 25.12 分支，为小米 BE10000 路由器
适配的非官方 OpenWrt 固件。

本项目将现代 OpenWrt 和 Linux 适配至小米 BE10000
硬件平台，同时保留原有的双槽位启动架构。

| 属性 | 值 |
|---|---|
| 硬件版本 | RC01 |
| 固件发布版本 | RC04 |
| 发布标签 | v0.1.0-rc4 |
| 固件修订版本 | r0-fd8ca842 |
| 发布日期 | 2026-12-20 |
| 系统版本 | 25.12-SNAPSHOT |
| Linux | 6.18.64 |
| Wireless Backports | 7.2-r83 |
| 内核 ABI | 6.18.64~1e3eb7b198e0fe3e87449c5f6e661db6-r1 |
| SoC | Qualcomm IPQ9574 |
| 无线芯片 | Qualcomm QCN9274 |
| 目标平台 | qualcommbe/ipq95xx |
| 架构 | aarch64_cortex-a53 |
| 软件包管理器 | APK |
| LuCI 默认语言 | 英语 |

固件修订版本用于标识经过测试的固件构建，
并不等同于公开 Git 提交的哈希值。

公开源代码的准确标识信息见发布附件中的
SOURCE_COMMIT 和 SOURCE_TREE 文件。

## 下载

**当前公开发布版本：[v0.1.0-rc4](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc4)**

| 文件 | 用途 |
|---|---|
| [安装程序归档文件](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/BE10000-r0-fd8ca842-installer.tar) | 非活动槽位固件安装 |
| [Sysupgrade 镜像](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-sysupgrade.bin) | 升级现有的兼容 OpenWrt 系统 |
| [Factory UBI 镜像](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-factory.ubi) | Factory 安装程序使用的固件镜像 |
| [Initramfs 镜像](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/openwrt-qualcommbe-ipq95xx-xiaomi_be10000-initramfs-uImage.itb) | 开发与恢复 |
| [INSTALL.md](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/INSTALL.md) | 对应发布版本的安装说明 |
| [SHA256SUMS](https://github.com/Mfmokoc/openwrt-be10000/releases/download/v0.1.0-rc4/SHA256SUMS) | 发布文件完整性校验 |

- [所有固件发布版本](https://github.com/Mfmokoc/openwrt-be10000/releases)
- [上一发布版本：RC02.1](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc2.1)

安装前务必校验 SHA256 校验和。

## 主要功能


### 系统与安装

- 非活动槽位固件安装程序。
- NAND 回读及完整性校验。
- 启动健康检查后自动确认 A/B 启动状态。
- 原生 OpenWrt NAND sysupgrade。
- 在受支持的升级过程中自动迁移 Extroot。
- 自动恢复额外安装的软件包。
- 软件包成功恢复后，在需要时自动重启。
- 保留外部存储设备中的现有数据。
- LuCI 挂载点管理及 Diskman。
- 支持额外的文件系统。

### 网络与无线

- 原生 Qualcomm PPE 和 EDMA 集成。
- 三个无线射频模块：一个 2.4 GHz 和两个 5 GHz 模块。
- RC04 使用 Wireless Backports 7.2-r83。
- 更新的 ath12k、mac80211 和 cfg80211。
- 原生 PPE Direct Switch 集成。
- 兼容的 TPROXY 和 TUN 软件包。
- RC04 更新了 PPE、EDMA 和 Direct Switch 集成。
- 改进有线和无线设备的 flowtable 协调机制。
- 额外的可选网络内核模块。

### 硬件管理

- EMC2305 风扇自动控制。
- 温度监测、PWM 控制及风扇转速监测。
- 以太网指示灯和装饰性 RGB 灯光控制。
- 基于参考项目实现的 NFC 管理。

### 软件包仓库

- 已签名的固件专用 APK 仓库。
- 已签名的架构专用通用 APK 仓库。
- 自动配置软件包仓库。
- 与 ABI 兼容的内核模块。
- 通过项目仓库和兼容的 OpenWrt 仓库提供额外软件。
- RC04 可选支持 Docker Engine、Docker Compose
  及 LuCI 容器管理。
- RC04 可选支持 AmneziaWG 3.1 和 WireGuard。

全新安装时，无线接口默认禁用。
LuCI 默认语言为英语。

## RC04 的新变化

RC04 重点改进原生 Qualcomm 网络协议栈、无线子系统，
并扩展可选软件支持。

PPE 和 EDMA 集成包括更新的 RX 队列映射、
背压处理、Direct Switch 队列清理以及额外的 TX 同步修复。

有线和无线接口的 flowtable 协调机制也已更新。

RC04 集成了 OpenWrt 上游的 flowtable 清理修复
以及感知硬件架构的数据包处理分配机制。

无线子系统采用 Wireless Backports 7.2-r83，
包含更新的 ath12k、mac80211 和 cfg80211。

本项目保留原生 Qualcomm PPE/EDMA 架构，
而不是使用厂商 QSDK 实现替换整个网络协议栈。

可选软件支持扩展至 Docker、Docker Compose、
AmneziaWG 3.1、WireGuard 和其他网络内核模块。

内核加密软件包定义已与 OpenWrt 上游
Linux 6.18 实现保持一致。

现有安装架构、自动启动确认、硬件管理
及外部存储支持均予以保留。

新增可选软件包的依赖解析已经验证，
但尚未完成全面的运行验证。

## 安装架构

本项目将小米双槽位启动架构适配至 OpenWrt。

RC01 引入了本项目专用的 A/B 安装程序
及受管理的 sysupgrade 实现。

RC02 保留了经过验证的 A/B Factory 安装程序，
并恢复了原生 OpenWrt NAND sysupgrade 框架，
同时针对 BE10000 进行了设备专用适配。

RC03 保留此架构，并通过自动迁移 Extroot
和软件包扩展了升级流程。

两种安装方式有所不同：

| 操作 | 目标槽位 |
|---|---|
| 使用本项目安装程序进行 Factory 安装 | 非活动槽位 |
| 原生 OpenWrt sysupgrade | 当前运行槽位 |

Factory 安装程序校验 NAND 回读数据，
并保留当前运行的固件槽位。

Factory 安装程序不会自动重启路由器。

启动确认在启动后期的健康检查完成后自动执行。
正常安装或升级过程中通常无需手动确认启动。

Factory UBI 镜像是安装程序使用的固件镜像，
并非标准 sysupgrade 镜像。请勿混用这些文件。

> [!IMPORTANT]
> 原生 sysupgrade 会替换当前运行槽位中的固件。
> 另一个槽位可能包含不同版本的固件，
> 不一定是本次升级前系统的副本。
>
> A/B 支持并不保证能够从所有可能的
> 硬件或软件故障中恢复。

有关对应发布版本的安装及槽位切换说明，
请参阅 [INSTALL.md](INSTALL.md)。

## Sysupgrade 与 Extroot

RC03 支持通过正常的 OpenWrt sysupgrade 流程
自动迁移兼容的 Extroot 安装，
包括通过 LuCI 发起的升级。

迁移流程旨在执行以下操作：

1. 保留现有系统配置及额外安装的软件包清单。
2. 在活动槽位中执行原生 NAND sysupgrade。
3. 使用内部 overlay 启动更新后的固件。
4. 迁移兼容的外部 overlay。
5. 通过兼容且已签名的 APK 仓库恢复所需的额外软件包。
6. 在需要时自动重启，以完成软件包及服务的初始化。

在成功完成受支持的升级时，
通常无需手动执行 Extroot 迁移命令。

迁移机制保留之前的外部 overlay 以供恢复使用，
而不是自动格式化外部存储设备。

Extroot 迁移流程并非用于修改外部数据分区。

> [!IMPORTANT]
> 升级前请备份重要配置和外部存储数据。
>
> 迁移能否成功取决于存储设备的健康状态、
> 软件包的可用性及仓库的兼容性。
>
> 不保证任意第三方软件包、本地修改的文件
> 以及所有可能的外部存储配置均能成功迁移。

请勿中断升级过程或自动重启过程。

## APK 软件包仓库

项目软件包可通过专用的
[BE10000 APK 仓库](https://github.com/Mfmokoc/openwrt-be10000-packages)
获取。

仓库架构将固件专用软件包与
架构专用的通用软件包分开管理。

| 仓库 | 适用范围 |
|---|---|
| 固件专用仓库 | 内核模块及依赖 ABI 的软件包 |
| 通用仓库 | 与目标架构兼容的额外软件 |
| OpenWrt 官方仓库 | 兼容的上游软件包 |

RC04 固件专用仓库：

https://github.com/Mfmokoc/openwrt-be10000-packages/tree/main/releases/r0-fd8ca842

通用仓库：

https://github.com/Mfmokoc/openwrt-be10000-packages/tree/main/common/25.12/aarch64_cortex-a53

项目提供的额外软件包括：

- Diskman。
- 兼容的 LuCI 集成软件包。

内核模块必须与固件的内核 ABI 完全匹配。

请勿混用不同固件修订版本的内核模块，
也不要禁用 APK 签名验证。

## 验证状态

RC04 固件修订版本 r0-fd8ca842 已在
小米 BE10000 RC01 上成功完成原生 OpenWrt sysupgrade。

最终运行验证确认：

- 成功启动并自动确认启动状态。
- 用户配置得到保留。
- 全部 268 个已安装软件包得到保留，
  其中 base-files 按预期更新版本。
- Extroot 和 swap 正常启用。
- HTTPS 访问及签名 APK 软件包仓库访问成功。
- network、firewall、v2rayA 和 Yggdrasil 服务正在运行。

RC04 Factory 安装程序已通过静态完整性检查。
全部五个安装程序组件与此前经过测试的
RC03 安装程序组件逐字节一致。

最终 RC04 镜像的 Factory 安装未重新进行硬件测试。

这些结果仅适用于已经测试的硬件和升级场景，
并不涵盖所有可能的安装或恢复路径。

## 已知限制

- 仅支持小米 BE10000 的 RC01 硬件版本。
- RC04 仍为候选发布版本。
- 不保证以太网达到最大线速性能。
- EDMA 清理机制的扩展验证尚未完成。
- 从原厂固件直接安装尚未得到全面验证。
- 不保证所有故障场景下均可自动回滚。
- 外部存储故障恢复尚未得到全面验证。
- Docker、AmneziaWG 和 WireGuard 软件包可用，
  但尚未完成全面的运行验证。
- 不保证从任意旧固件及任意软件包配置成功迁移。

## 文档

### 当前发布版本

- [RC04 安装说明](INSTALL.md)
- [RC04 发布概述](RC04.md)
- [上一版本 RC03 发布概述](RC03.md)
- [RC04 发布附件](https://github.com/Mfmokoc/openwrt-be10000/releases/tag/v0.1.0-rc4)
- [APK 软件包仓库](https://github.com/Mfmokoc/openwrt-be10000-packages)

### 其他文档

以下文档包含此前发布周期的相关资料。
如果说明存在差异，请以 RC04 专用安装说明为准。

- [通过 SSH 从 OpenWrt 进行 Factory 安装](docs/INSTALL-OPENWRT.md)
- [从原厂固件安装](docs/INSTALL-STOCK.md)
- [Sysupgrade](docs/SYSUPGRADE.md)
- [恢复](docs/RECOVERY.md)
- [已知问题](docs/KNOWN-ISSUES.md)
- [硬件](docs/HARDWARE.md)
- [软件包仓库](docs/PACKAGES.md)
- [从源代码构建](docs/BUILD.md)
- [源代码来源](docs/SOURCE-PROVENANCE.md)
- [公开源代码标识](docs/PUBLIC-SOURCE-IDENTITY.md)
- [历史发布说明](docs/RELEASE-NOTES.md)
- [致谢](docs/CREDITS.md)
- [更新日志](CHANGELOG.md)

## 免责声明

本项目为独立的社区项目，与小米、Qualcomm
或 OpenWrt 官方项目不存在隶属关系。

安装第三方固件可能导致功能丢失、数据丢失
或设备无法启动。

使用风险由用户自行承担。
