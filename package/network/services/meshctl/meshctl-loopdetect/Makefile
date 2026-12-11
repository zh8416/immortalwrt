include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl-loopdetect
PKG_VERSION:=0.1
PKG_RELEASE:=1

PKG_MAINTAINER:=zh8416
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/meshctl-loopdetect
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl loop detection (抄 wire_loop_detect)
  DEPENDS:=+meshctl-common
endef

define Build/Compile
endef

define Package/meshctl-loopdetect/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/loopdetect $(1)/usr/sbin/meshctl-loopdetect
endef

$(eval $(call BuildPackage,meshctl-loopdetect))