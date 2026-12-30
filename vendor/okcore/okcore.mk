# Loaded by LineageOS through vendor/extra/product.mk, which rom-build.sh creates.
# config.mk and apps/ are also created by rom-build.sh.
$(call inherit-product-if-exists, vendor/okcore/config.mk)
$(call inherit-product-if-exists, vendor/okcore/apps/apps.mk)

PRODUCT_PRODUCT_PROPERTIES += \
    ro.okcore.version=limitless8

# okcore-emulator begin
$(call inherit-product-if-exists, vendor/okcore/emulator/emulator.mk)
# okcore-emulator end
