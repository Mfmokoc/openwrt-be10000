include $(TOPDIR)/rules.mk

PKG_NAME:=be10000-tar-transform
PKG_VERSION:=1.0
PKG_RELEASE:=2

PKG_LICENSE:=GPL-2.0-only
PKG_LICENSE_FILES:=licenses/GPL-2.0

include $(INCLUDE_DIR)/package.mk

define Package/be10000-tar-transform
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Xiaomi BE10000 configuration archive transformer
endef

define Package/be10000-tar-transform/description
  Prepare configuration archives for internal-root sysupgrade
  while preserving unrelated TAR records and original fstab.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)/licenses
	$(CP) ./src/* $(PKG_BUILD_DIR)/
	$(CP) ./licenses/* $(PKG_BUILD_DIR)/licenses/
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CFLAGS) \
		-std=gnu11 -Wall -Wextra -Werror \
		-o $(PKG_BUILD_DIR)/be10000-tar-transform \
		$(PKG_BUILD_DIR)/be10000-tar-transform.c \
		$(TARGET_LDFLAGS) -static
endef

define Package/be10000-tar-transform/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/be10000-tar-transform \
		$(1)/usr/sbin/
endef

$(eval $(call BuildPackage,be10000-tar-transform))
