#include <inttypes.h>
#include <stddef.h>
#include <stdint.h>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#include "esp_chip_info.h"
#include "esp_err.h"
#include "esp_flash.h"
#include "esp_idf_version.h"
#include "esp_log.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "sdkconfig.h"

static const char *const TAG = "WakeOS";
enum { HEARTBEAT_MS = 5000 };

static void log_hardware(void)
{
    esp_chip_info_t chip;
    esp_chip_info(&chip);

    ESP_LOGI(TAG, "target=%s rev=%u.%u cores=%u IDF=%s", CONFIG_IDF_TARGET,
             (unsigned)chip.revision / 100U, (unsigned)chip.revision % 100U,
             (unsigned)chip.cores, esp_get_idf_version());

    uint32_t bytes = 0;
    esp_err_t err = esp_flash_get_physical_size(NULL, &bytes);
    if (err == ESP_OK) {
        ESP_LOGI(TAG, "physical flash=%" PRIu32 " bytes", bytes);
    } else {
        ESP_LOGW(TAG, "Flash size unavailable (%s)", esp_err_to_name(err));
    }
}

void app_main(void)
{
    log_hardware();

    // repeat so a monitor attached after boot can still confirm liveness
    for (;;) {
        int64_t uptime_s = esp_timer_get_time() / 1000000;
        ESP_LOGI(TAG, "uptime=%" PRId64 "s free_heap=%" PRIu32 " bytes", uptime_s,
                 esp_get_free_heap_size());
        vTaskDelay(pdMS_TO_TICKS(HEARTBEAT_MS));
    }
}
