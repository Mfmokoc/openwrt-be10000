# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=be10000-ubi-verify
PKG_VERSION:=1.0
PKG_RELEASE:=3

PKG_LICENSE:=GPL-2.0-only LGPL-2.1-only MIT
PKG_LICENSE_FILES:=licenses/GPL-2.0 licenses/LGPL-2.1 licenses/json-c-MIT

PKG_BUILD_DEPENDS:=libjson-c

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk

define Package/be10000-ubi-verify
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Xiaomi BE10000 firmware image verifier
  DEPENDS:=@aarch64
endef

define Package/be10000-ubi-verify/description
  Read-only verifier for Xiaomi BE10000 factory UBI images
  sysupgrade TAR images and pre-attach NAND readback files.
  Checks UBI metadata, volume tables, capacity policy,
  FIT component hashes, DTB compatibility and SquashFS
  superblock boundaries, TAR structure and image metadata.
endef

define Build/Prepare
	$(INSTALL_DIR) $(PKG_BUILD_DIR)
	(cd ./; sha256sum -c DEPENDENCIES.sha256)
	$(CP) ./src/. $(PKG_BUILD_DIR)/
	$(CP) ./licenses $(PKG_BUILD_DIR)/
endef

define Build/Configure
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CPPFLAGS) $(TARGET_CFLAGS) \
		-std=gnu11 \
		-I$(PKG_BUILD_DIR)/vendor/libfdt \
		-I$(PKG_BUILD_DIR)/vendor/sha1 \
		$(PKG_BUILD_DIR)/be10000-ubi-verify.c \
		$(PKG_BUILD_DIR)/vendor/libfdt/fdt.c \
		$(PKG_BUILD_DIR)/vendor/libfdt/fdt_ro.c \
		$(PKG_BUILD_DIR)/vendor/sha1/sha1.c \
		$(TARGET_LDFLAGS) -static \
		$(STAGING_DIR)/usr/lib/libjson-c.a -lm \
		-o $(PKG_BUILD_DIR)/be10000-ubi-verify
endef

define Package/be10000-ubi-verify/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_DIR) $(1)/usr/share/licenses/be10000-ubi-verify
	$(INSTALL_DATA) ./licenses/json-c-MIT $(1)/usr/share/licenses/be10000-ubi-verify/
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/be10000-ubi-verify \
		$(1)/usr/sbin/be10000-ubi-verify
endef

$(eval $(call BuildPackage,be10000-ubi-verify))
