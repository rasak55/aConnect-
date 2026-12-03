#include "mtp_bridge.h"
#include <libmtp.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

struct MTPHandle {
    LIBMTP_mtpdevice_t *device;
};

static char *dup_cstr(const char *s) {
    if (!s) return NULL;
    size_t len = strlen(s);
    char *copy = (char *)malloc(len + 1);
    if (copy) {
        memcpy(copy, s, len + 1);
    }
    return copy;
}

static char *extract_error_stack(LIBMTP_mtpdevice_t *device, const char *fallback) {
    if (!device) {
        return dup_cstr(fallback);
    }
    LIBMTP_error_t *err = LIBMTP_Get_Errorstack(device);
    if (!err) {
        return dup_cstr(fallback);
    }
    // Concatenate last error message
    LIBMTP_error_t *cur = err;
    const char *last_msg = fallback;
    while (cur) {
        if (cur->error_text && cur->error_text[0] != '\0') {
            last_msg = cur->error_text;
        }
        cur = cur->next;
    }
    char *result = dup_cstr(last_msg);
    LIBMTP_Clear_Errorstack(device);
    return result;
}

void mtp_bridge_init(void) {
    static bool initialized = false;
    if (!initialized) {
        LIBMTP_Init();
        initialized = true;
    }
}

void mtp_free_string(char *str) {
    if (str) free(str);
}

int mtp_detect_raw_devices(MTPRawDeviceInfo **out_devices, int *out_count) {
    *out_devices = NULL;
    *out_count = 0;

    LIBMTP_raw_device_t *raw_devices = NULL;
    int num_raw = 0;
    LIBMTP_error_number_t err = LIBMTP_Detect_Raw_Devices(&raw_devices, &num_raw);

    if (err == LIBMTP_ERROR_NO_DEVICE_ATTACHED) {
        return 0;
    }
    if (err != LIBMTP_ERROR_NONE) {
        if (raw_devices) free(raw_devices);
        return -1;
    }
    if (num_raw <= 0 || !raw_devices) {
        if (raw_devices) free(raw_devices);
        return 0;
    }

    MTPRawDeviceInfo *list = (MTPRawDeviceInfo *)calloc((size_t)num_raw, sizeof(MTPRawDeviceInfo));
    if (!list) {
        free(raw_devices);
        return -1;
    }

    for (int i = 0; i < num_raw; i++) {
        list[i].index = i;
        list[i].bus_location = raw_devices[i].bus_location;
        list[i].devnum = raw_devices[i].devnum;
        list[i].vendor_id = raw_devices[i].device_entry.vendor_id;
        list[i].product_id = raw_devices[i].device_entry.product_id;
        list[i].vendor = dup_cstr(raw_devices[i].device_entry.vendor ? raw_devices[i].device_entry.vendor : "Android");
        list[i].product = dup_cstr(raw_devices[i].device_entry.product ? raw_devices[i].device_entry.product : "MTP Device");
    }

    free(raw_devices);
    *out_devices = list;
    *out_count = num_raw;
    return 0;
}

void mtp_free_raw_devices(MTPRawDeviceInfo *devices, int count) {
    if (!devices) return;
    for (int i = 0; i < count; i++) {
        free(devices[i].vendor);
        free(devices[i].product);
    }
    free(devices);
}

MTPHandle *mtp_open_device(uint32_t bus_location, uint8_t devnum, char **out_error) {
    if (out_error) *out_error = NULL;

    LIBMTP_raw_device_t *raw_devices = NULL;
    int num_raw = 0;
    LIBMTP_error_number_t err = LIBMTP_Detect_Raw_Devices(&raw_devices, &num_raw);
    if (err != LIBMTP_ERROR_NONE || num_raw <= 0 || !raw_devices) {
        if (raw_devices) free(raw_devices);
        if (out_error) *out_error = dup_cstr("ไม่พบอุปกรณ์ Android ที่เชื่อมต่อผ่าน USB MTP");
        return NULL;
    }

    int target_index = -1;
    for (int i = 0; i < num_raw; i++) {
        if (raw_devices[i].bus_location == bus_location && raw_devices[i].devnum == devnum) {
            target_index = i;
            break;
        }
    }
    if (target_index < 0) {
        target_index = 0;
    }

    LIBMTP_mtpdevice_t *dev = LIBMTP_Open_Raw_Device_Uncached(&raw_devices[target_index]);
    free(raw_devices);

    if (!dev) {
        if (out_error) {
            *out_error = dup_cstr("ไม่สามารถเปิดการเชื่อมต่อ USB MTP ได้ กรุณาปลดล็อกหน้าจอมือถือ เลือกโหมด 'File Transfer (MTP)' และปิดแอปอื่นที่ใช้งาน USB (เช่น Image Capture / Android File Transfer)");
        }
        return NULL;
    }

    MTPHandle *handle = (MTPHandle *)malloc(sizeof(MTPHandle));
    if (!handle) {
        LIBMTP_Release_Device(dev);
        if (out_error) *out_error = dup_cstr("Memory allocation failed");
        return NULL;
    }
    handle->device = dev;
    return handle;
}

void mtp_close_device(MTPHandle *handle) {
    if (!handle) return;
    if (handle->device) {
        LIBMTP_Release_Device(handle->device);
        handle->device = NULL;
    }
    free(handle);
}

int mtp_get_device_details(MTPHandle *handle, MTPDeviceDetails *out_details) {
    if (!handle || !handle->device || !out_details) return -1;
    memset(out_details, 0, sizeof(MTPDeviceDetails));

    char *friendly = LIBMTP_Get_Friendlyname(handle->device);
    char *model = LIBMTP_Get_Modelname(handle->device);
    char *manufacturer = LIBMTP_Get_Manufacturername(handle->device);

    out_details->friendly_name = friendly ? dup_cstr(friendly) : NULL;
    out_details->model_name = model ? dup_cstr(model) : NULL;
    out_details->manufacturer_name = manufacturer ? dup_cstr(manufacturer) : NULL;

    if (friendly) free(friendly);
    if (model) free(model);
    if (manufacturer) free(manufacturer);

    uint8_t max_batt = 0;
    uint8_t cur_batt = 0;
    if (LIBMTP_Get_Batterylevel(handle->device, &max_batt, &cur_batt) == 0 && max_batt > 0) {
        out_details->battery_level = (int)((cur_batt * 100) / max_batt);
    } else {
        out_details->battery_level = -1;
    }
    LIBMTP_Clear_Errorstack(handle->device);
    return 0;
}

void mtp_free_device_details(MTPDeviceDetails *details) {
    if (!details) return;
    free(details->friendly_name);
    free(details->model_name);
    free(details->manufacturer_name);
    memset(details, 0, sizeof(MTPDeviceDetails));
}

int mtp_get_storages(MTPHandle *handle, MTPStorageInfo **out_storages, int *out_count) {
    *out_storages = NULL;
    *out_count = 0;
    if (!handle || !handle->device) return -1;

    if (LIBMTP_Get_Storage(handle->device, LIBMTP_STORAGE_SORTBY_NOTSORTED) != 0) {
        LIBMTP_Clear_Errorstack(handle->device);
        return -1;
    }

    int count = 0;
    for (LIBMTP_devicestorage_t *s = handle->device->storage; s != NULL; s = s->next) {
        count++;
    }
    if (count == 0) return 0;

    MTPStorageInfo *list = (MTPStorageInfo *)calloc((size_t)count, sizeof(MTPStorageInfo));
    if (!list) return -1;

    int i = 0;
    for (LIBMTP_devicestorage_t *s = handle->device->storage; s != NULL; s = s->next, i++) {
        list[i].id = s->id;
        list[i].description = dup_cstr(s->StorageDescription ? s->StorageDescription : "Internal Storage");
        list[i].max_capacity = s->MaxCapacity;
        list[i].free_space = s->FreeSpaceInBytes;
    }

    *out_storages = list;
    *out_count = count;
    return 0;
}

void mtp_free_storages(MTPStorageInfo *storages, int count) {
    if (!storages) return;
    for (int i = 0; i < count; i++) {
        free(storages[i].description);
    }
    free(storages);
}

int mtp_list_files(MTPHandle *handle, uint32_t storage_id, uint32_t parent_id, MTPFileEntry **out_entries, int *out_count) {
    *out_entries = NULL;
    *out_count = 0;
    if (!handle || !handle->device) return -1;

    LIBMTP_file_t *files = LIBMTP_Get_Files_And_Folders(handle->device, storage_id, parent_id);
    if (!files) {
        // Empty folder also returns NULL in libmtp; check error stack
        LIBMTP_Clear_Errorstack(handle->device);
        return 0;
    }

    int count = 0;
    for (LIBMTP_file_t *f = files; f != NULL; f = f->next) {
        count++;
    }

    MTPFileEntry *list = (MTPFileEntry *)calloc((size_t)count, sizeof(MTPFileEntry));
    if (!list) {
        LIBMTP_file_t *f = files;
        while (f) {
            LIBMTP_file_t *next = f->next;
            LIBMTP_destroy_file_t(f);
            f = next;
        }
        return -1;
    }

    int i = 0;
    LIBMTP_file_t *f = files;
    while (f) {
        LIBMTP_file_t *next = f->next;
        list[i].item_id = f->item_id;
        list[i].parent_id = f->parent_id;
        list[i].storage_id = f->storage_id;
        list[i].filename = dup_cstr(f->filename ? f->filename : "");
        list[i].filesize = f->filesize;
        list[i].modification_date = (int64_t)f->modificationdate;
        list[i].is_folder = (f->filetype == LIBMTP_FILETYPE_FOLDER);
        LIBMTP_destroy_file_t(f);
        f = next;
        i++;
    }

    *out_entries = list;
    *out_count = count;
    return 0;
}

void mtp_free_files(MTPFileEntry *entries, int count) {
    if (!entries) return;
    for (int i = 0; i < count; i++) {
        free(entries[i].filename);
    }
    free(entries);
}

typedef struct {
    MTPProgressCallback cb;
    void *ctx;
} ProgressBridge;

static int internal_progress_cb(uint64_t const sent, uint64_t const total, void const * const data) {
    if (!data) return 0;
    const ProgressBridge *bridge = (const ProgressBridge *)data;
    if (bridge->cb) {
        return bridge->cb(sent, total, bridge->ctx);
    }
    return 0;
}

int mtp_download_file(MTPHandle *handle, uint32_t object_id, const char *local_path, MTPProgressCallback progress_cb, void *context, char **out_error) {
    if (out_error) *out_error = NULL;
    if (!handle || !handle->device || !local_path) {
        if (out_error) *out_error = dup_cstr("Invalid arguments");
        return -1;
    }

    ProgressBridge bridge = { progress_cb, context };
    int ret = LIBMTP_Get_File_To_File(
        handle->device,
        object_id,
        local_path,
        progress_cb ? internal_progress_cb : NULL,
        progress_cb ? &bridge : NULL
    );

    if (ret != 0) {
        if (out_error) *out_error = extract_error_stack(handle->device, "ไม่สามารถดาวน์โหลดไฟล์จาก Android ได้");
        return ret;
    }
    return 0;
}

int mtp_upload_file(MTPHandle *handle, uint32_t storage_id, uint32_t parent_id, const char *local_path, const char *filename, uint64_t filesize, MTPProgressCallback progress_cb, void *context, uint32_t *out_new_id, char **out_error) {
    if (out_error) *out_error = NULL;
    if (out_new_id) *out_new_id = 0;
    if (!handle || !handle->device || !local_path || !filename) {
        if (out_error) *out_error = dup_cstr("Invalid arguments");
        return -1;
    }

    LIBMTP_file_t *file = LIBMTP_new_file_t();
    if (!file) {
        if (out_error) *out_error = dup_cstr("Memory allocation failed");
        return -1;
    }

    file->filename = dup_cstr(filename);
    file->filesize = filesize;
    file->parent_id = parent_id;
    file->storage_id = storage_id;
    file->filetype = LIBMTP_FILETYPE_UNKNOWN;

    ProgressBridge bridge = { progress_cb, context };
    int ret = LIBMTP_Send_File_From_File(
        handle->device,
        local_path,
        file,
        progress_cb ? internal_progress_cb : NULL,
        progress_cb ? &bridge : NULL
    );

    if (ret == 0 && out_new_id) {
        *out_new_id = file->item_id;
    } else if (ret != 0 && out_error) {
        *out_error = extract_error_stack(handle->device, "ไม่สามารถอัปโหลดไฟล์ไปยัง Android ได้");
    }

    LIBMTP_destroy_file_t(file);
    return ret;
}

uint32_t mtp_create_folder(MTPHandle *handle, uint32_t storage_id, uint32_t parent_id, const char *name, char **out_error) {
    if (out_error) *out_error = NULL;
    if (!handle || !handle->device || !name) {
        if (out_error) *out_error = dup_cstr("Invalid arguments");
        return 0;
    }

    char *mutable_name = dup_cstr(name);
    uint32_t folder_id = LIBMTP_Create_Folder(handle->device, mutable_name, parent_id, storage_id);
    free(mutable_name);

    if (folder_id == 0 && out_error) {
        *out_error = extract_error_stack(handle->device, "ไม่สามารถสร้างโฟลเดอร์บน Android ได้");
    }
    return folder_id;
}

int mtp_delete_object(MTPHandle *handle, uint32_t object_id, char **out_error) {
    if (out_error) *out_error = NULL;
    if (!handle || !handle->device) {
        if (out_error) *out_error = dup_cstr("Device not connected");
        return -1;
    }

    int ret = LIBMTP_Delete_Object(handle->device, object_id);
    if (ret != 0 && out_error) {
        *out_error = extract_error_stack(handle->device, "ไม่สามารถลบไฟล์/โฟลเดอร์บน Android ได้");
    }
    return ret;
}

int mtp_rename_object(MTPHandle *handle, uint32_t object_id, const char *new_name, char **out_error) {
    if (out_error) *out_error = NULL;
    if (!handle || !handle->device || !new_name) {
        if (out_error) *out_error = dup_cstr("Invalid arguments");
        return -1;
    }

    char *mutable_name = dup_cstr(new_name);
    int ret = LIBMTP_Set_Object_Filename(handle->device, object_id, mutable_name);
    free(mutable_name);

    if (ret != 0 && out_error) {
        *out_error = extract_error_stack(handle->device, "ไม่สามารถเปลี่ยนชื่อบน Android ได้");
    }
    return ret;
}

int mtp_move_object(MTPHandle *handle, uint32_t object_id, uint32_t storage_id, uint32_t new_parent_id, char **out_error) {
    if (out_error) *out_error = NULL;
    if (!handle || !handle->device) {
        if (out_error) *out_error = dup_cstr("Device not connected");
        return -1;
    }

    int ret = LIBMTP_Move_Object(handle->device, object_id, storage_id, new_parent_id);
    if (ret != 0 && out_error) {
        *out_error = extract_error_stack(handle->device, "ไม่สามารถย้ายไฟล์บน Android ได้ (อุปกรณ์บางรุ่นอาจไม่รองรับคำสั่งย้ายข้ามโฟลเดอร์โดยตรง)");
    }
    return ret;
}
