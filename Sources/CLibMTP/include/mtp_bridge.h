#ifndef MTP_BRIDGE_H
#define MTP_BRIDGE_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct MTPHandle MTPHandle;

typedef struct {
    int index;
    uint32_t bus_location;
    uint8_t devnum;
    uint16_t vendor_id;
    uint16_t product_id;
    char *vendor;
    char *product;
} MTPRawDeviceInfo;

typedef struct {
    uint32_t id;
    char *description;
    uint64_t max_capacity;
    uint64_t free_space;
} MTPStorageInfo;

typedef struct {
    uint32_t item_id;
    uint32_t parent_id;
    uint32_t storage_id;
    char *filename;
    uint64_t filesize;
    int64_t modification_date;
    bool is_folder;
} MTPFileEntry;

typedef struct {
    char *friendly_name;
    char *model_name;
    char *manufacturer_name;
    int battery_level; // 0-100, or -1 if unavailable
} MTPDeviceDetails;

// Progress callback: return 0 to continue, non-zero to cancel
typedef int (*MTPProgressCallback)(uint64_t sent, uint64_t total, void *context);

void mtp_bridge_init(void);

// Raw device detection
int mtp_detect_raw_devices(MTPRawDeviceInfo **out_devices, int *out_count);
void mtp_free_raw_devices(MTPRawDeviceInfo *devices, int count);

// Open/Close device by raw device index (bus_location + devnum)
MTPHandle *mtp_open_device(uint32_t bus_location, uint8_t devnum, char **out_error);
void mtp_close_device(MTPHandle *handle);

// Device metadata & storages
int mtp_get_device_details(MTPHandle *handle, MTPDeviceDetails *out_details);
void mtp_free_device_details(MTPDeviceDetails *details);

int mtp_get_storages(MTPHandle *handle, MTPStorageInfo **out_storages, int *out_count);
void mtp_free_storages(MTPStorageInfo *storages, int count);

// File listing (direct children of parent_id; pass 0xFFFFFFFF for root)
int mtp_list_files(MTPHandle *handle, uint32_t storage_id, uint32_t parent_id, MTPFileEntry **out_entries, int *out_count);
void mtp_free_files(MTPFileEntry *entries, int count);

// Transfers
int mtp_download_file(MTPHandle *handle, uint32_t object_id, const char *local_path, MTPProgressCallback progress_cb, void *context, char **out_error);
int mtp_upload_file(MTPHandle *handle, uint32_t storage_id, uint32_t parent_id, const char *local_path, const char *filename, uint64_t filesize, MTPProgressCallback progress_cb, void *context, uint32_t *out_new_id, char **out_error);

// File management
uint32_t mtp_create_folder(MTPHandle *handle, uint32_t storage_id, uint32_t parent_id, const char *name, char **out_error);
int mtp_delete_object(MTPHandle *handle, uint32_t object_id, char **out_error);
int mtp_rename_object(MTPHandle *handle, uint32_t object_id, const char *new_name, char **out_error);
int mtp_move_object(MTPHandle *handle, uint32_t object_id, uint32_t storage_id, uint32_t new_parent_id, char **out_error);

void mtp_free_string(char *str);

#ifdef __cplusplus
}
#endif

#endif // MTP_BRIDGE_H
