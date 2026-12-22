idf_component_register(
    SRCS "main.c"
    INCLUDE_DIRS "."
    PRIV_REQUIRES esp_common esp_driver_gpio esp_hw_support esp_system esp_timer freertos log spi_flash
    REQUIRED_IDF_TARGETS esp32s3
)
