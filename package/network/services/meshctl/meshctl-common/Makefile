include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl-common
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

define Build/Compile
endef

define Package/meshctl-common/install
	$(INSTALL_DIR) $(1)/usr/share/meshctl
	$(INSTALL_DATA) ./files/meshctl-common.sh $(1)/usr/share/meshctl/meshctl-common.sh
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_DATA) ./files/meshctl.config $(1)/etc/config/meshctl
endef

$(eval $(call BuildPackage,meshctl-common))