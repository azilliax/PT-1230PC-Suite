/*
 * printer_usb.h
 * PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
 *
 * A minimal C interface to a USB printer's bulk endpoints, built on IOKit's
 * IOUSBLib user-client API (part of macOS; no libusb needed). Swift imports this
 * header as the `CPrinterUSB` module.
 *
 * Functions are blocking and not thread-safe; the app calls them from one serial queue.
 */

#ifndef PRINTER_USB_H
#define PRINTER_USB_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Opaque handle to an opened printer interface.
typedef struct PTUSBDevice PTUSBDevice;

/// Returns 1 if a USB device with this vendor/product ID is attached, else 0.
int pt_present(uint16_t vendor_id, uint16_t product_id);

/// Opens interface 0 of the device and finds its bulk IN/OUT pipes.
/// On failure returns NULL and writes a readable message into `err`.
PTUSBDevice *pt_open(uint16_t vendor_id, uint16_t product_id, char *err, size_t err_len);

/// Bulk write. Returns 0 on success, otherwise an IOReturn code.
int32_t pt_write(PTUSBDevice *dev, const uint8_t *data, uint32_t len, uint32_t timeout_ms);

/// Bulk read. `*len` is the buffer size on input and bytes read on output.
/// Returns 0 on success (including 0 bytes read on timeout), otherwise an IOReturn code.
int32_t pt_read(PTUSBDevice *dev, uint8_t *buf, uint32_t *len, uint32_t timeout_ms);

/// Closes the interface and frees the handle.
void pt_close(PTUSBDevice *dev);

#ifdef __cplusplus
}
#endif

#endif
