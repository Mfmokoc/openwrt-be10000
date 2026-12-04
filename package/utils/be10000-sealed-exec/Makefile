# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=be10000-sealed-exec
PKG_VERSION:=1.0
PKG_RELEASE:=1

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)
PKG_LICENSE:=GPL-2.0-only
PKG_LICENSE_FILES:=licenses/GPL-2.0

include $(INCLUDE_DIR)/package.mk

define Package/be10000-sealed-exec
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Xiaomi BE10000 sealed image execution helper
  DEPENDS:=@TARGET_qualcommbe_ipq95xx
endef

define Package/be10000-sealed-exec/description
  Creates an immutable sealed memory file for guarded firmware
  transactions and validates inherited sealed image descriptors.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./src/* $(PKG_BUILD_DIR)/
	$(CP) ./licenses $(PKG_BUILD_DIR)/
endef

define Build/Configure
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CPPFLAGS) $(TARGET_CFLAGS) \
		-std=gnu11 -Wall -Wextra -Werror \
		-o $(PKG_BUILD_DIR)/be10000-sealed-exec \
		$(PKG_BUILD_DIR)/be10000-sealed-exec.c \
		$(TARGET_LDFLAGS) -static
endef

define Package/be10000-sealed-exec/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/be10000-sealed-exec \
		$(1)/usr/sbin/be10000-sealed-exec
endef

$(eval $(call BuildPackage,be10000-sealed-exec))
