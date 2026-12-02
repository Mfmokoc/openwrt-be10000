# Normalize shared system directory permissions independently
# of the source checkout modes and the build user's umask.
define Package/base-files/install-target
	chmod 0755 $(1)/bin
	chmod 0755 $(1)/sbin
	chmod 0755 $(1)/usr
	chmod 0755 $(1)/usr/sbin
	chmod 0755 $(1)/usr/lib
	chmod 0755 $(1)/lib/functions
	chmod 0700 $(1)/usr/sbin/be10000-bootconfirm
endef
