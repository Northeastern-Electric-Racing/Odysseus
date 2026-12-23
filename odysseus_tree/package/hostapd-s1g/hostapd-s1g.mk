################################################################################
#
# hostapd-s1g
#
################################################################################

# NER: Morse Micro fork of hostap, keep in step with wpa_supplicant-s1g and
# mm6108-driver/firmware/morse-cli
HOSTAPD_S1G_VERSION = mm6108-2.3.0
HOSTAPD_S1G_SITE = https://github.com/MorseMicro/hostap
HOSTAPD_S1G_SITE_METHOD = git
HOSTAPD_S1G_SUBDIR = hostapd
HOSTAPD_S1G_CONFIG = $(HOSTAPD_S1G_DIR)/$(HOSTAPD_S1G_SUBDIR)/.config
HOSTAPD_S1G_DEPENDENCIES = host-pkgconf
HOSTAPD_S1G_CFLAGS = $(TARGET_CFLAGS)
HOSTAPD_S1G_LICENSE = BSD-3-Clause
HOSTAPD_S1G_LICENSE_FILES = README

HOSTAPD_S1G_CPE_ID_VENDOR = w1.fi
HOSTAPD_S1G_SELINUX_MODULES = hostapd

HOSTAPD_S1G_CONFIG_ENABLE = \
	CONFIG_INTERNAL_LIBTOMMATH \
	CONFIG_DEBUG_FILE \
	CONFIG_DEBUG_SYSLOG

# NER: the Morse defconfig ships with test-only code enabled, upstream does not
HOSTAPD_S1G_CONFIG_DISABLE = CONFIG_TESTING_OPTIONS

# Try to use openssl if it's already available
ifeq ($(BR2_PACKAGE_LIBOPENSSL),y)
HOSTAPD_S1G_DEPENDENCIES += libopenssl
HOSTAPD_S1G_LIBS += `$(PKG_CONFIG_HOST_BINARY) --libs openssl`
HOSTAPD_S1G_CONFIG_EDITS += 's/\#\(CONFIG_TLS=openssl\)/\1/'
else
HOSTAPD_S1G_CONFIG_DISABLE += CONFIG_EAP_PWD CONFIG_EAP_TEAP
# NER: the Morse defconfig has CONFIG_TLS=openssl uncommented, so match both forms
HOSTAPD_S1G_CONFIG_EDITS += 's/^\#\?\(CONFIG_TLS=\).*/\1internal/'
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_DRIVER_NL80211),)
HOSTAPD_S1G_CONFIG_DISABLE += CONFIG_DRIVER_NL80211
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_DRIVER_WIRED),y)
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_DRIVER_WIRED
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_DRIVER_NONE),y)
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_DRIVER_NONE
endif

# Add options for wireless drivers
# NER: upstream also forces CONFIG_IEEE80211AX/BE, the Morse defconfig leaves
# them off for S1G so we do too. CONFIG_IEEE80211AH comes from the defconfig.
ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_HAS_WIFI_DRIVERS),y)
HOSTAPD_S1G_CONFIG_ENABLE += \
	CONFIG_HS20 \
	CONFIG_IEEE80211AC \
	CONFIG_IEEE80211N \
	CONFIG_IEEE80211R \
	CONFIG_INTERWORKING
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_ACS),y)
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_ACS
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_EAP),y)
HOSTAPD_S1G_CONFIG_ENABLE += \
	CONFIG_EAP \
	CONFIG_RADIUS_SERVER

# Enable both TLS v1.1 (CONFIG_TLSV11) and v1.2 (CONFIG_TLSV12)
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_TLSV1
else
HOSTAPD_S1G_CONFIG_DISABLE += CONFIG_EAP
HOSTAPD_S1G_CONFIG_ENABLE += \
	CONFIG_NO_ACCOUNTING \
	CONFIG_NO_RADIUS
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_WPS),y)
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_WPS
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_WPA3),y)
HOSTAPD_S1G_CONFIG_ENABLE += \
	CONFIG_DPP \
	CONFIG_SAE \
	CONFIG_SAE_PK \
	CONFIG_OWE
else
HOSTAPD_S1G_CONFIG_DISABLE += \
	CONFIG_DPP \
	CONFIG_SAE \
	CONFIG_SAE_PK \
	CONFIG_OWE
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_VLAN),)
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_NO_VLAN
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_VLAN_DYNAMIC),y)
HOSTAPD_S1G_CONFIG_ENABLE += \
	CONFIG_FULL_DYNAMIC_VLAN \
	NEED_LINUX_IOCTL
endif

ifeq ($(BR2_PACKAGE_HOSTAPD_S1G_VLAN_NETLINK),y)
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_VLAN_NETLINK
endif

# Options for building with libnl
ifeq ($(BR2_PACKAGE_LIBNL),y)
HOSTAPD_S1G_DEPENDENCIES += libnl
HOSTAPD_S1G_CFLAGS += -I$(STAGING_DIR)/usr/include/libnl3/
HOSTAPD_S1G_CONFIG_ENABLE += CONFIG_LIBNL32
# libnl-3 needs -lm (for rint) and -lpthread if linking statically
# And library order matters hence stick -lnl-3 first since it's appended
# in the hostapd Makefiles as in LIBS+=-lnl-3 ... thus failing
ifeq ($(BR2_STATIC_LIBS),y)
HOSTAPD_S1G_LIBS += -lnl-3 -lm -lpthread
endif
endif

define HOSTAPD_S1G_CONFIGURE_CMDS
	cp $(@D)/hostapd/defconfig $(HOSTAPD_S1G_CONFIG)
	sed -i $(patsubst %,-e 's/^#\(%\)/\1/',$(HOSTAPD_S1G_CONFIG_ENABLE)) \
		$(patsubst %,-e 's/^\(%\)/#\1/',$(HOSTAPD_S1G_CONFIG_DISABLE)) \
		$(patsubst %,-e %,$(HOSTAPD_S1G_CONFIG_EDITS)) \
		$(HOSTAPD_S1G_CONFIG)
	# set requested configuration options not listed in hostapd defconfig
	for s in $(HOSTAPD_S1G_CONFIG_ENABLE) ; do \
		if ! grep -q "^$${s}" $(HOSTAPD_S1G_CONFIG); then \
			echo "$${s}=y" >> $(HOSTAPD_S1G_CONFIG) ; \
		fi \
	done
endef

# NER: the fork adds -Wextra -Werror via EXTRA_CFLAGS, which breaks on newer
# gcc/glibc (const strchr, unused vars), so override it from the command line
define HOSTAPD_S1G_BUILD_CMDS
	$(TARGET_MAKE_ENV) CFLAGS="$(HOSTAPD_S1G_CFLAGS)" \
		LDFLAGS="$(TARGET_LDFLAGS)" LIBS="$(HOSTAPD_S1G_LIBS)" \
		$(MAKE) CC="$(TARGET_CC)" EXTRA_CFLAGS= -C $(@D)/$(HOSTAPD_S1G_SUBDIR)
endef

# NER: the fork builds _s1g binaries and ships hostapd_s1g.conf instead of hostapd.conf
define HOSTAPD_S1G_INSTALL_TARGET_CMDS
	$(INSTALL) -m 0755 -D $(@D)/$(HOSTAPD_S1G_SUBDIR)/hostapd_s1g \
		$(TARGET_DIR)/usr/sbin/hostapd_s1g
	$(INSTALL) -m 0755 -D $(@D)/$(HOSTAPD_S1G_SUBDIR)/hostapd_cli_s1g \
		$(TARGET_DIR)/usr/bin/hostapd_cli_s1g
	$(INSTALL) -m 0644 -D $(@D)/$(HOSTAPD_S1G_SUBDIR)/hostapd_s1g.conf \
		$(TARGET_DIR)/etc/hostapd_s1g.conf
endef

$(eval $(generic-package))
