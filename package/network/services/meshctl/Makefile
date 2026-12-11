# meshctl - 小米 mesh 套件（四机型通用：BE7000/BE10000/AX3600/AX1800）
# 通用设计：运行时自适应，按 board_name/驱动类型分支

include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl
PKG_VERSION:=0.1
PKG_RELEASE:=1

PKG_MAINTAINER:=zh8416
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/meshctl-common
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl common library (BE7000/BE10000/AX3600/AX1800)
  DEPENDS:=+ubus +ubusd +libopenssl
endef

define Package/meshctl-server
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl CAP server (config分发+拓扑汇总)
  DEPENDS:=meshctl-common +mosquitto-ssl +libjson-c
endef

define Package/meshctl-agent
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl RE agent (配置同步+选路+漫游)
  DEPENDS:=meshctl-common +mosquitto-client-ssl +libjson-c
endef

define Package/meshctl-roam
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl roam engine (双阈值+滞回)
  DEPENDS:=meshctl-common +dawn +hostapd-common
endef

define Package/meshctl-topomon
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl path selection (抄 topomon 逻辑)
  DEPENDS:=meshctl-common
endef

define Package/meshctl-loopdetect
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl loop detection (抄 wire_loop_detect)
  DEPENDS:=meshctl-common
endef

define Build/Compile
endef

define Package/meshctl-common/install
	$(INSTALL_DIR) $(1)/usr/share/meshctl
	$(INSTALL_DATA) ./files/meshctl-common.sh $(1)/usr/share/meshctl/meshctl-common.sh
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_DATA) ./files/meshctl.config $(1)/etc/config/meshctl
endef

define Package/meshctl-server/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/meshctl-server $(1)/usr/sbin/meshctl-server
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/meshctl-server.init $(1)/etc/init.d/meshctl-server
endef

define Package/meshctl-agent/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/meshctl-agent $(1)/usr/sbin/meshctl-agent
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/meshctl-agent.init $(1)/etc/init.d/meshctl-agent
endef

define Package/meshctl-roam/install
	$(INSTALL_DIR) $(1)/usr/share/meshctl
	$(INSTALL_DATA) ./files/roam.conf $(1)/usr/share/meshctl/roam.conf
endef

define Package/meshctl-topomon/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/topomon $(1)/usr/sbin/meshctl-topomon
endef

define Package/meshctl-loopdetect/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/loopdetect $(1)/usr/sbin/meshctl-loopdetect
endef

$(eval $(call BuildPackage,meshctl-common))
$(eval $(call BuildPackage,meshctl-server))
$(eval $(call BuildPackage,meshctl-agent))
$(eval $(call BuildPackage,meshctl-roam))
$(eval $(call BuildPackage,meshctl-topomon))
$(eval $(call BuildPackage,meshctl-loopdetect))