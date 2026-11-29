Package/ath12k-firmware-wcn7850 = $(call Package/firmware-default,WCN7850 ath12k firmware)
define Package/ath12k-firmware-wcn7850/install
	$(INSTALL_DIR) $(1)/lib/firmware/ath12k/WCN7850/hw2.0
	$(INSTALL_DATA) \
		$(PKG_BUILD_DIR)/ath12k/WCN7850/hw2.0/*.bin $(1)/lib/firmware/ath12k/WCN7850/hw2.0/
	$(INSTALL_DATA) \
		$(PKG_BUILD_DIR)/ath12k/WCN7850/hw2.0/*.txt $(1)/lib/firmware/ath12k/WCN7850/hw2.0/
endef
$(eval $(call BuildPackage,ath12k-firmware-wcn7850))

define Package/ath12k-firmware-qcn9274
  $(call Package/firmware-default,QCN9274 ath12k firmware)
  VERSION:=$(PKG_VERSION)-r2
endef
define Package/ath12k-firmware-qcn9274/install
	$(INSTALL_DIR) $(1)/lib/firmware/ath12k/QCN9274/hw2.0
	$(INSTALL_DATA) \
		$(PKG_BUILD_DIR)/ath12k/QCN9274/hw2.0/* $(1)/lib/firmware/ath12k/QCN9274/hw2.0/
	$(PYTHON) $(CURDIR)/extract-ath12k-regdb.py \
		$(PKG_BUILD_DIR)/ath12k/QCN9274/hw2.0/board-2.bin \
		$(1)/lib/firmware/ath12k/QCN9274/hw2.0/regdb.bin \
		3b064e269c22861ca80b2c2052df28b0d414344ba810b47b302eecbfb0310eb9
endef
$(eval $(call BuildPackage,ath12k-firmware-qcn9274))
