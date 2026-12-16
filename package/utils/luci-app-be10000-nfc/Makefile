# SPDX-License-Identifier: GPL-2.0-or-later
# Adapted from VIKINGYFY/immortalwrt luci-app-xiaomi-control.

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-be10000-nfc
PKG_VERSION:=20261211
PKG_RELEASE:=2
PKG_LICENSE:=GPL-2.0-or-later AND Apache-2.0
PKG_MAINTAINER:=ViKing <viking.yfy@qq.com>

LUCI_TITLE:=LuCI Xiaomi BE10000 NFC control
LUCI_DEPENDS:=@TARGET_qualcommbe_ipq95xx +luci-base \
	+rpcd-mod-file +ucode +ucode-mod-fs +ucode-mod-uci \
	+i2c-tools +kmod-i2c-core
LUCI_PKGARCH:=all

define Package/$(PKG_NAME)/conffiles
/etc/config/nfc
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
